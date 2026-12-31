import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stillmax/services/app_service.dart';
import 'package:stillmax/services/habit_engine.dart';

AppInfo _app(String name, String pkg) =>
    AppInfo(name: name, packageName: pkg, icon: Uint8List(0));

void main() {
  group('HabitEngine', () {
    test('clusters recurring co-used apps into Session Capsules', () {
      final base = DateTime(2026, 12, 31, 8, 30).millisecondsSinceEpoch;
      final events = [
        LaunchEventRecord(packageName: 'com.spotify', timestampMs: base),
        LaunchEventRecord(packageName: 'com.maps', timestampMs: base + 60000),
        // Next day morning repeat
        LaunchEventRecord(
          packageName: 'com.spotify',
          timestampMs: base + 86400000,
        ),
        LaunchEventRecord(
          packageName: 'com.maps',
          timestampMs: base + 86400000 + 120000,
        ),
        // Separate evening single app
        LaunchEventRecord(
          packageName: 'com.kindle',
          timestampMs: base + 36000000,
        ),
      ];

      final capsules = HabitEngine.buildSessionCapsules(events);
      expect(capsules.length, 1);
      expect(capsules.first.title, 'Morning Flow');
      expect(capsules.first.occurrences, 2);
      expect(capsules.first.packageNames, containsAll(['com.spotify', 'com.maps']));
    });

    test('triggers impulse pause when burst threshold is met', () {
      const now = 2000000;
      final events = [
        const LaunchEventRecord(packageName: 'com.ig', timestampMs: now - 60000),
        const LaunchEventRecord(packageName: 'com.ig', timestampMs: now - 120000),
      ];

      final paused = HabitEngine.evaluateImpulse(
        packageName: 'com.ig',
        events: events,
        frictionPackages: {'com.ig'},
        thresholdOpens: 3,
        nowMs: now,
      );
      expect(paused.shouldPause, isTrue);
      expect(paused.opensInWindow, 3);

      final unflagged = HabitEngine.evaluateImpulse(
        packageName: 'com.notes',
        events: events,
        frictionPackages: {'com.ig'},
        nowMs: now,
      );
      expect(unflagged.shouldPause, isFalse);
    });

    test('focus filter removes distraction apps only outside All mode', () {
      final apps = [_app('Notes', 'com.notes'), _app('Reels', 'com.ig')];
      expect(
        HabitEngine.applyFocusFilter(apps, FocusMode.all, {'com.ig'}).length,
        2,
      );
      final filtered = HabitEngine.applyFocusFilter(
        apps,
        FocusMode.deepWork,
        {'com.ig'},
      );
      expect(filtered.map((a) => a.name).toList(), ['Notes']);
    });

    test('frecency decays older launches', () {
      final now = DateTime(2026, 12, 31, 12, 0).millisecondsSinceEpoch;
      final scores = HabitEngine.computeFrecency(
        [
          LaunchEventRecord(packageName: 'recent', timestampMs: now - 60000),
          LaunchEventRecord(
            packageName: 'old',
            timestampMs: now - 10 * 24 * 3600000,
          ),
        ],
        nowMs: now,
      );
      expect(scores['recent']!, greaterThan(scores['old']! * 5));
    });
  });
}
