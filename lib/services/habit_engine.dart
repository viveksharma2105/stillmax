import 'dart:math' as math;

import 'app_service.dart';

enum FocusMode { all, deepWork, night }

extension FocusModeX on FocusMode {
  String get label => switch (this) {
    FocusMode.all => 'All',
    FocusMode.deepWork => 'Deep Work',
    FocusMode.night => 'Night',
  };

  FocusMode get next => switch (this) {
    FocusMode.all => FocusMode.deepWork,
    FocusMode.deepWork => FocusMode.night,
    FocusMode.night => FocusMode.all,
  };
}

class LaunchEventRecord {
  const LaunchEventRecord({
    required this.packageName,
    required this.timestampMs,
  });

  final String packageName;
  final int timestampMs;

  Map<String, dynamic> toJson() => {
    'p': packageName,
    't': timestampMs,
  };

  factory LaunchEventRecord.fromJson(Map<String, dynamic> json) {
    return LaunchEventRecord(
      packageName: json['p']?.toString() ?? '',
      timestampMs: (json['t'] as num?)?.toInt() ?? 0,
    );
  }
}

class SessionCapsule {
  const SessionCapsule({
    required this.id,
    required this.title,
    required this.packageNames,
    required this.lastActiveMs,
    required this.occurrences,
  });

  final String id;
  final String title;
  final List<String> packageNames;
  final int lastActiveMs;
  final int occurrences;
}

class ImpulseCheck {
  const ImpulseCheck({
    required this.shouldPause,
    required this.opensInWindow,
    required this.windowMinutes,
  });

  final bool shouldPause;
  final int opensInWindow;
  final int windowMinutes;
}

/// On-device habit analytics: frecency ranking, temporal session clustering
/// (Session Capsules), and adaptive burst friction detection.
class HabitEngine {
  static const int sessionGapMs = 10 * 60 * 1000; // 10 minutes
  static const double frecencyHalfLifeHours = 72.0;

  static Map<String, double> computeFrecency(
    List<LaunchEventRecord> events, {
    int? nowMs,
  }) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final nowHour = DateTime.fromMillisecondsSinceEpoch(now).hour;
    final scores = <String, double>{};

    for (final e in events) {
      if (e.packageName.isEmpty) continue;
      final ageHours = math.max(0.0, (now - e.timestampMs) / 3600000.0);
      final decay = math.pow(0.5, ageHours / frecencyHalfLifeHours).toDouble();
      final eventHour = DateTime.fromMillisecondsSinceEpoch(e.timestampMs).hour;
      final hourDiff = (nowHour - eventHour).abs();
      final wrappedDiff = math.min(hourDiff, 24 - hourDiff);
      final timeBoost = wrappedDiff <= 2 ? 1.35 : 1.0;
      scores[e.packageName] = (scores[e.packageName] ?? 0.0) + decay * timeBoost;
    }
    return scores;
  }

  /// Clusters launch events into multi-app Session Capsules using a 10-minute
  /// inactivity boundary and ranks recurring clusters highest.
  static List<SessionCapsule> buildSessionCapsules(
    List<LaunchEventRecord> rawEvents, {
    int maxCapsules = 4,
  }) {
    if (rawEvents.isEmpty) return const <SessionCapsule>[];
    final events = [...rawEvents]
      ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));

    final sessions = <List<LaunchEventRecord>>[];
    var current = <LaunchEventRecord>[events.first];

    for (var i = 1; i < events.length; i++) {
      final prev = events[i - 1];
      final next = events[i];
      if (next.timestampMs - prev.timestampMs > sessionGapMs) {
        sessions.add(current);
        current = <LaunchEventRecord>[next];
      } else {
        current.add(next);
      }
    }
    sessions.add(current);

    final clusters = <String, _ClusterAgg>{};
    for (final session in sessions) {
      final uniquePkgs = <String>[];
      final seen = <String>{};
      for (final e in session) {
        if (seen.add(e.packageName)) {
          uniquePkgs.add(e.packageName);
        }
      }
      if (uniquePkgs.length < 2) continue;
      final trimmed = uniquePkgs.take(3).toList(growable: false);
      final key = ([...trimmed]..sort()).join('|');
      final lastTs = session.last.timestampMs;
      final hour = DateTime.fromMillisecondsSinceEpoch(lastTs).hour;

      final existing = clusters[key];
      if (existing == null) {
        clusters[key] = _ClusterAgg(
          id: key,
          packageNames: trimmed,
          lastActiveMs: lastTs,
          occurrences: 1,
          hourSum: hour,
        );
      } else {
        existing.occurrences++;
        if (lastTs > existing.lastActiveMs) existing.lastActiveMs = lastTs;
        existing.hourSum += hour;
      }
    }

    final ranked = clusters.values.toList()
      ..sort((a, b) {
        final scoreA = a.occurrences * 10 + (a.lastActiveMs / 1e12);
        final scoreB = b.occurrences * 10 + (b.lastActiveMs / 1e12);
        return scoreB.compareTo(scoreA);
      });

    return ranked.take(maxCapsules).map((agg) {
      final avgHour = (agg.hourSum / agg.occurrences).round();
      return SessionCapsule(
        id: agg.id,
        title: _sessionTitleForHour(avgHour),
        packageNames: agg.packageNames,
        lastActiveMs: agg.lastActiveMs,
        occurrences: agg.occurrences,
      );
    }).toList(growable: false);
  }

  static String _sessionTitleForHour(int hour) {
    if (hour >= 5 && hour < 11) return 'Morning Flow';
    if (hour >= 11 && hour < 17) return 'Work Burst';
    if (hour >= 17 && hour < 21) return 'Evening Mix';
    return 'Late Session';
  }

  static ImpulseCheck evaluateImpulse({
    required String packageName,
    required List<LaunchEventRecord> events,
    required Set<String> frictionPackages,
    int thresholdOpens = 3,
    int windowMinutes = 30,
    int? nowMs,
  }) {
    if (!frictionPackages.contains(packageName)) {
      return ImpulseCheck(
        shouldPause: false,
        opensInWindow: 0,
        windowMinutes: windowMinutes,
      );
    }
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final cutoff = now - windowMinutes * 60 * 1000;
    var count = 0;
    for (final e in events) {
      if (e.packageName == packageName && e.timestampMs >= cutoff) {
        count++;
      }
    }
    return ImpulseCheck(
      shouldPause: count + 1 >= thresholdOpens,
      opensInWindow: count + 1,
      windowMinutes: windowMinutes,
    );
  }

  static List<AppInfo> applyFocusFilter(
    List<AppInfo> apps,
    FocusMode mode,
    Set<String> distractionPackages,
  ) {
    if (mode == FocusMode.all || distractionPackages.isEmpty) return apps;
    return apps
        .where((app) => !distractionPackages.contains(app.packageName))
        .toList(growable: false);
  }
}

class _ClusterAgg {
  _ClusterAgg({
    required this.id,
    required this.packageNames,
    required this.lastActiveMs,
    required this.occurrences,
    required this.hourSum,
  });

  final String id;
  final List<String> packageNames;
  int lastActiveMs;
  int occurrences;
  int hourSum;
}
