import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:stillmax/services/habit_engine.dart';
import 'package:stillmax/services/pro_store.dart';
import 'package:stillmax/services/vault_security.dart';

void main() {
  group('ProConfig backup & validation', () {
    test('backup excludes vault secrets and restores preferences cleanly', () {
      final original = ProConfig.defaults().copyWith(
        focusMode: FocusMode.deepWork,
        distractionPackages: {'com.social.app'},
        frictionPackages: {'com.video.app'},
        frictionThreshold: 4,
        reducedBlurMode: true,
        themeMode: 'amoled',
        primaryPinSlot: const PinSlot(
          saltBase64: 'c2FsdA==',
          hashBase64: 'aGFzaA==',
          iterations: 60000,
        ),
      );

      final backupMap = original.toBackupJson();
      expect(backupMap.containsKey('primaryPinSlot'), isFalse);
      expect(backupMap.containsKey('decoyPinSlot'), isFalse);
      expect(backupMap.containsKey('auditLog'), isFalse);

      final target = ProConfig.defaults().copyWith(
        primaryPinSlot: const PinSlot(
          saltBase64: 'a2VlcA==',
          hashBase64: 'a2VlcA==',
          iterations: 60000,
        ),
      );
      final restored = target.mergeBackupJsonString(jsonEncode(backupMap));

      expect(restored.focusMode, FocusMode.deepWork);
      expect(restored.distractionPackages, {'com.social.app'});
      expect(restored.frictionPackages, {'com.video.app'});
      expect(restored.frictionThreshold, 4);
      expect(restored.reducedBlurMode, isTrue);
      expect(restored.themeMode, 'amoled');
      expect(ProConfig.fromJson({'themeMode': 'invalid'}).themeMode, 'dark');
      expect(ProConfig.fromJson({'themeMode': 'light'}).themeMode, 'light');
      // Vault slot remains preserved.
      expect(restored.primaryPinSlot!.saltBase64, 'a2VlcA==');
    });

    test('rejects unsupported schemaVersion', () {
      expect(
        () => ProConfig.fromJson({'schemaVersion': 99}),
        throwsFormatException,
      );
    });
  });
}
