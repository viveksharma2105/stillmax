import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

enum VaultPersona { none, primary, decoy }

class PinSlot {
  const PinSlot({
    required this.saltBase64,
    required this.hashBase64,
    required this.iterations,
  });

  final String saltBase64;
  final String hashBase64;
  final int iterations;

  Map<String, dynamic> toJson() => {
    'salt': saltBase64,
    'hash': hashBase64,
    'iterations': iterations,
  };

  factory PinSlot.fromJson(Map<String, dynamic> json) {
    return PinSlot(
      saltBase64: json['salt']?.toString() ?? '',
      hashBase64: json['hash']?.toString() ?? '',
      iterations: (json['iterations'] as num?)?.toInt() ??
          VaultSecurity.defaultIterations,
    );
  }
}

class VaultLockoutState {
  const VaultLockoutState({
    this.failedAttempts = 0,
    this.lockedUntilMs = 0,
  });

  final int failedAttempts;
  final int lockedUntilMs;

  bool isLocked(int nowMs) => nowMs < lockedUntilMs;

  Duration remaining(int nowMs) {
    final diff = lockedUntilMs - nowMs;
    return diff > 0 ? Duration(milliseconds: diff) : Duration.zero;
  }

  VaultLockoutState recordFailure(int nowMs) {
    final nextAttempts = failedAttempts + 1;
    var lockMs = 0;
    if (nextAttempts >= 5) {
      // Exponential backoff: 30s, 60s, 120s, 240s, capped at 300s.
      final step = (nextAttempts - 5).clamp(0, 4);
      final seconds = min(300, 30 * (1 << step));
      lockMs = nowMs + seconds * 1000;
    }
    return VaultLockoutState(
      failedAttempts: nextAttempts,
      lockedUntilMs: max(lockedUntilMs, lockMs),
    );
  }

  VaultLockoutState reset() => const VaultLockoutState();

  Map<String, dynamic> toJson() => {
    'failedAttempts': failedAttempts,
    'lockedUntilMs': lockedUntilMs,
  };

  factory VaultLockoutState.fromJson(Map<String, dynamic> json) {
    return VaultLockoutState(
      failedAttempts: (json['failedAttempts'] as num?)?.toInt() ?? 0,
      lockedUntilMs: (json['lockedUntilMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class VaultAuditEntry {
  const VaultAuditEntry({
    required this.timestampMs,
    required this.event,
    required this.attemptCount,
  });

  final int timestampMs;
  final String event; // 'failed_pin', 'lockout', 'unlocked_biometric'
  final int attemptCount;

  Map<String, dynamic> toJson() => {
    'timestampMs': timestampMs,
    'event': event,
    'attemptCount': attemptCount,
  };

  factory VaultAuditEntry.fromJson(Map<String, dynamic> json) {
    return VaultAuditEntry(
      timestampMs: (json['timestampMs'] as num?)?.toInt() ?? 0,
      event: json['event']?.toString() ?? 'failed_pin',
      attemptCount: (json['attemptCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Hardened cryptographic PIN engine using PBKDF2-HMAC-SHA256 + CSPRNG salt
/// + constant-time dual-persona comparison (primary + decoy evaluated equally
/// so response timing cannot reveal whether a decoy slot is configured).
class VaultSecurity {
  static const int defaultIterations = 60000;
  static const int saltLength = 16;
  static const int keyLength = 32;

  static Uint8List generateSalt([int length = saltLength]) {
    final rng = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => rng.nextInt(256), growable: false),
    );
  }

  static Future<PinSlot> createSlot(
    String pin, {
    int iterations = defaultIterations,
    bool useIsolate = true,
  }) async {
    final salt = generateSalt();
    final derived = useIsolate
        ? await Isolate.run(() => pbkdf2HmacSha256(pin, salt, iterations))
        : pbkdf2HmacSha256(pin, salt, iterations);
    return PinSlot(
      saltBase64: base64Encode(salt),
      hashBase64: base64Encode(derived),
      iterations: iterations,
    );
  }

  static Future<bool> verifySlot(
    String pin,
    PinSlot slot, {
    bool useIsolate = true,
  }) async {
    final salt = base64Decode(slot.saltBase64);
    final expected = base64Decode(slot.hashBase64);
    final derived = useIsolate
        ? await Isolate.run(() => pbkdf2HmacSha256(pin, salt, slot.iterations))
        : pbkdf2HmacSha256(pin, salt, slot.iterations);
    return constantTimeEquals(derived, expected);
  }

  /// Evaluates BOTH primary and decoy slots (running a dummy derivation when
  /// decoy is absent) so execution time never leaks persona existence.
  static Future<VaultPersona> verifyDualPersona(
    String pin, {
    required PinSlot? primary,
    required PinSlot? decoy,
    bool useIsolate = true,
  }) async {
    final dummySalt = Uint8List(saltLength);
    final iterations = primary?.iterations ?? decoy?.iterations ?? defaultIterations;

    final primaryMatch = primary != null
        ? await verifySlot(pin, primary, useIsolate: useIsolate)
        : await _dummyVerify(pin, dummySalt, iterations, useIsolate);
    final decoyMatch = decoy != null
        ? await verifySlot(pin, decoy, useIsolate: useIsolate)
        : await _dummyVerify(pin, dummySalt, iterations, useIsolate);

    if (primaryMatch) return VaultPersona.primary;
    if (decoyMatch) return VaultPersona.decoy;
    return VaultPersona.none;
  }

  static Future<bool> _dummyVerify(
    String pin,
    Uint8List salt,
    int iterations,
    bool useIsolate,
  ) async {
    if (useIsolate) {
      await Isolate.run(() => pbkdf2HmacSha256(pin, salt, iterations));
    } else {
      pbkdf2HmacSha256(pin, salt, iterations);
    }
    return false;
  }

  /// Legacy compatibility helper for migrating pre-pro-features SHA-256 hashes.
  static bool verifyLegacySha256(String pin, String hexDigest) {
    final actual = utf8.encode(sha256.convert(utf8.encode(pin)).toString());
    final expected = utf8.encode(hexDigest.trim().toLowerCase());
    return constantTimeEquals(actual, expected);
  }

  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// RFC 2898 / RFC 8018 PBKDF2-HMAC-SHA256.
  static Uint8List pbkdf2HmacSha256(
    String password,
    Uint8List salt,
    int iterations, {
    int derivedLength = keyLength,
  }) {
    final passwordBytes = utf8.encode(password);
    final hmac = Hmac(sha256, passwordBytes);
    final hashLen = 32;
    final blocks = (derivedLength + hashLen - 1) ~/ hashLen;
    final out = BytesBuilder(copy: false);

    for (var blockIndex = 1; blockIndex <= blocks; blockIndex++) {
      final blockSalt = Uint8List(salt.length + 4);
      blockSalt.setAll(0, salt);
      blockSalt[salt.length] = (blockIndex >> 24) & 0xff;
      blockSalt[salt.length + 1] = (blockIndex >> 16) & 0xff;
      blockSalt[salt.length + 2] = (blockIndex >> 8) & 0xff;
      blockSalt[salt.length + 3] = blockIndex & 0xff;

      var u = hmac.convert(blockSalt).bytes;
      final t = Uint8List.fromList(u);

      for (var iter = 1; iter < iterations; iter++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < hashLen; j++) {
          t[j] ^= u[j];
        }
      }
      out.add(t);
    }

    final bytes = out.takeBytes();
    return Uint8List.sublistView(bytes, 0, derivedLength);
  }
}
