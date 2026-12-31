import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillmax/services/vault_security.dart';

void main() {
  group('VaultSecurity', () {
    test('creates and verifies PBKDF2-HMAC-SHA256 primary & decoy personas', () async {
      final primary = await VaultSecurity.createSlot(
        '123456',
        iterations: 2000,
        useIsolate: false,
      );
      final decoy = await VaultSecurity.createSlot(
        '654321',
        iterations: 2000,
        useIsolate: false,
      );

      expect(
        await VaultSecurity.verifyDualPersona(
          '123456',
          primary: primary,
          decoy: decoy,
          useIsolate: false,
        ),
        VaultPersona.primary,
      );
      expect(
        await VaultSecurity.verifyDualPersona(
          '654321',
          primary: primary,
          decoy: decoy,
          useIsolate: false,
        ),
        VaultPersona.decoy,
      );
      expect(
        await VaultSecurity.verifyDualPersona(
          '000000',
          primary: primary,
          decoy: decoy,
          useIsolate: false,
        ),
        VaultPersona.none,
      );
      // Same PIN produces distinct salts/hashes.
      final primary2 = await VaultSecurity.createSlot(
        '123456',
        iterations: 2000,
        useIsolate: false,
      );
      expect(primary2.saltBase64, isNot(primary.saltBase64));
      expect(primary2.hashBase64, isNot(primary.hashBase64));
    });

    test('verifies legacy SHA-256 digest for one-time migration', () {
      final legacyHex = sha256.convert(utf8.encode('482910')).toString();
      expect(VaultSecurity.verifyLegacySha256('482910', legacyHex), isTrue);
      expect(VaultSecurity.verifyLegacySha256('000000', legacyHex), isFalse);
    });

    test('constantTimeEquals handles matches and length mismatches', () {
      expect(VaultSecurity.constantTimeEquals([1, 2, 3], [1, 2, 3]), isTrue);
      expect(VaultSecurity.constantTimeEquals([1, 2, 3], [1, 2, 4]), isFalse);
      expect(VaultSecurity.constantTimeEquals([1, 2], [1, 2, 3]), isFalse);
    });

    test('exponential lockout triggers at 5 failures and escalates', () {
      var lock = const VaultLockoutState();
      const t0 = 1000000;
      for (var i = 0; i < 4; i++) {
        lock = lock.recordFailure(t0);
        expect(lock.isLocked(t0), isFalse);
      }
      lock = lock.recordFailure(t0); // 5th failure -> 30s
      expect(lock.isLocked(t0), isTrue);
      expect(lock.remaining(t0).inSeconds, 30);

      lock = lock.recordFailure(t0); // 6th failure -> 60s
      expect(lock.remaining(t0).inSeconds, 60);

      final reset = lock.reset();
      expect(reset.failedAttempts, 0);
      expect(reset.isLocked(t0), isFalse);
    });
  });
}
