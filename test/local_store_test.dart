import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stillmax/services/local_store.dart';

void main() {
  test('LocalStore persists, reloads, and notifies sections atomically', () async {
    final tmpDir = await Directory.systemTemp.createTemp('stillmax_local_test');
    addTearDown(() => tmpDir.delete(recursive: true));
    final file = File('${tmpDir.path}/db.json');

    final store = LocalStore(fileResolver: () async => file);
    final events = <String>[];
    final sub = store.changes.listen(events.add);
    addTearDown(sub.cancel);

    await store.update('settings', (db) {
      db.settings.clockStyle = 'analog';
      db.settings.fontScaleFactor = 1.15;
    });
    await store.update('starredApps', (db) {
      db.starredApps.add(
        StarredAppDb()
          ..packageName = 'com.example.app'
          ..position = 0,
      );
    });
    await store.update('onboarding', (db) {
      db.onboarding = OnboardingDb()..hasOnboarded = true;
    });
    await store.update('hiddenApps', (db) {
      db.hiddenApps.add(
        HiddenAppDb()
          ..packageName = 'com.secret.app'
          ..appName = 'Secret'
          ..icon = [1, 2, 3, 4],
      );
    });

    expect(events, ['settings', 'starredApps', 'onboarding', 'hiddenApps']);

    // Reload from disk in a fresh instance.
    final reloaded = await LocalStore(fileResolver: () async => file).load();
    expect(reloaded.settings.clockStyle, 'analog');
    expect(reloaded.settings.fontScaleFactor, 1.15);
    expect(reloaded.starredApps.single.packageName, 'com.example.app');
    expect(reloaded.onboarding?.hasOnboarded, isTrue);
    expect(reloaded.hiddenApps.single.icon, [1, 2, 3, 4]);
    store.dispose();
  });

  test('LocalStore recovers gracefully from corrupt JSON', () async {
    final tmpDir = await Directory.systemTemp.createTemp('stillmax_corrupt');
    addTearDown(() => tmpDir.delete(recursive: true));
    final file = File('${tmpDir.path}/db.json');
    await file.writeAsString('{broken-json');

    final db = await LocalStore(fileResolver: () async => file).load();
    expect(db.settings.clockStyle, 'digital');
    expect(db.starredApps, isEmpty);
  });
}
