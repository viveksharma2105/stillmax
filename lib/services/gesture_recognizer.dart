import 'dart:math' as math;

class GesturePoint {
  const GesturePoint(this.x, this.y);

  final double x;
  final double y;

  Map<String, double> toJson() => {'x': x, 'y': y};

  factory GesturePoint.fromJson(Map<String, dynamic> json) {
    return GesturePoint(
      (json['x'] as num).toDouble(),
      (json['y'] as num).toDouble(),
    );
  }
}

enum GestureTargetKind { app, action }

class GestureBinding {
  const GestureBinding({
    required this.id,
    required this.name,
    required this.targetKind,
    required this.targetId,
    required this.label,
    required this.points,
    this.isPreset = false,
  });

  final String id;
  final String name;
  final GestureTargetKind targetKind;
  /// Package identity key for [GestureTargetKind.app], or action id for [GestureTargetKind.action].
  final String targetId;
  final String label;
  final List<GesturePoint> points;
  final bool isPreset;

  GestureBinding copyWith({
    String? id,
    String? name,
    GestureTargetKind? targetKind,
    String? targetId,
    String? label,
    List<GesturePoint>? points,
    bool? isPreset,
  }) {
    return GestureBinding(
      id: id ?? this.id,
      name: name ?? this.name,
      targetKind: targetKind ?? this.targetKind,
      targetId: targetId ?? this.targetId,
      label: label ?? this.label,
      points: points ?? this.points,
      isPreset: isPreset ?? this.isPreset,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'targetKind': targetKind.name,
    'targetId': targetId,
    'label': label,
    'points': points.map((p) => p.toJson()).toList(growable: false),
    'isPreset': isPreset,
  };

  factory GestureBinding.fromJson(Map<String, dynamic> json) {
    final kindRaw = json['targetKind']?.toString() ?? 'action';
    final kind = kindRaw == 'app'
        ? GestureTargetKind.app
        : GestureTargetKind.action;
    final rawPoints = (json['points'] as List<dynamic>? ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map((m) => GesturePoint.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
    return GestureBinding(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Gesture',
      targetKind: kind,
      targetId: json['targetId']?.toString() ?? '',
      label: json['label']?.toString() ?? 'Action',
      points: rawPoints,
      isPreset: json['isPreset'] == true,
    );
  }
}

class GestureMatch {
  const GestureMatch({
    required this.binding,
    required this.score,
  });

  final GestureBinding binding;
  /// Similarity score in [0.0, 1.0]. Higher is better.
  final double score;
}

class GestureConflict {
  const GestureConflict({
    required this.existing,
    required this.similarity,
  });

  final GestureBinding existing;
  final double similarity;
}

/// Pure-Dart implementation of the $1 Unistroke Recognizer (Wobbrock et al.).
/// Resamples to 64 points, normalizes rotation/scale/translation, and uses
/// Golden Section Search to align candidate strokes in < 0.5 ms.
class DollarOneRecognizer {
  static const int numPoints = 64;
  static const double squareSize = 250.0;
  static const double _halfDiagonal = 0.5 * 353.5533905932738; // sqrt(2 * 250^2)
  static const double _angleRange = math.pi / 4.0; // ±45°
  static const double _anglePrecision = math.pi / 90.0; // 2°
  static final double _phi = 0.5 * (-1.0 + math.sqrt(5.0)); // Golden ratio

  static List<GesturePoint> normalize(List<GesturePoint> rawPoints) {
    if (rawPoints.length < 2) return const <GesturePoint>[];
    var pts = resample(rawPoints, numPoints);
    final radians = indicativeAngle(pts);
    pts = rotateBy(pts, -radians);
    pts = scaleTo(pts, squareSize);
    pts = translateToOrigin(pts);
    return pts;
  }

  static GestureMatch? recognize(
    List<GesturePoint> candidateRaw,
    List<GestureBinding> templates, {
    double minScore = 0.68,
  }) {
    if (candidateRaw.length < 4 || templates.isEmpty) return null;
    final candidate = normalize(candidateRaw);
    if (candidate.isEmpty) return null;

    var bestDistance = double.infinity;
    GestureBinding? best;

    for (final template in templates) {
      if (template.points.length < 2) continue;
      final normalizedTemplate = normalize(template.points);
      if (normalizedTemplate.isEmpty) continue;
      final dist = _distanceAtBestAngle(
        candidate,
        normalizedTemplate,
        -_angleRange,
        _angleRange,
        _anglePrecision,
      );
      if (dist < bestDistance) {
        bestDistance = dist;
        best = template;
      }
    }

    if (best == null) return null;
    final score = (1.0 - (bestDistance / _halfDiagonal)).clamp(0.0, 1.0);
    if (score < minScore) return null;
    return GestureMatch(binding: best, score: score);
  }

  static double similarityBetween(
    List<GesturePoint> firstRaw,
    List<GesturePoint> secondRaw,
  ) {
    if (firstRaw.length < 2 || secondRaw.length < 2) return 0.0;
    final a = normalize(firstRaw);
    final b = normalize(secondRaw);
    if (a.isEmpty || b.isEmpty) return 0.0;
    final dist = _distanceAtBestAngle(
      a,
      b,
      -_angleRange,
      _angleRange,
      _anglePrecision,
    );
    return (1.0 - (dist / _halfDiagonal)).clamp(0.0, 1.0);
  }

  static List<GestureConflict> findConflicts(
    List<GesturePoint> candidateRaw,
    List<GestureBinding> existing, {
    String? ignoreId,
    double threshold = 0.82,
  }) {
    final conflicts = <GestureConflict>[];
    for (final binding in existing) {
      if (ignoreId != null && binding.id == ignoreId) continue;
      final sim = similarityBetween(candidateRaw, binding.points);
      if (sim >= threshold) {
        conflicts.add(GestureConflict(existing: binding, similarity: sim));
      }
    }
    conflicts.sort((a, b) => b.similarity.compareTo(a.similarity));
    return conflicts;
  }

  static List<GesturePoint> resample(List<GesturePoint> raw, int n) {
    final points = List<GesturePoint>.from(raw);
    final total = pathLength(points);
    if (total <= 1e-6) {
      return List<GesturePoint>.filled(n, points.first, growable: false);
    }
    final interval = total / (n - 1);
    var acc = 0.0;
    final out = <GesturePoint>[points.first];

    var i = 1;
    while (i < points.length) {
      final d = _distance(points[i - 1], points[i]);
      if ((acc + d) >= interval && d > 1e-9) {
        final t = (interval - acc) / d;
        final q = GesturePoint(
          points[i - 1].x + t * (points[i].x - points[i - 1].x),
          points[i - 1].y + t * (points[i].y - points[i - 1].y),
        );
        out.add(q);
        points.insert(i, q);
        acc = 0.0;
        i++;
      } else {
        acc += d;
        i++;
      }
    }

    while (out.length < n) {
      out.add(points.last);
    }
    if (out.length > n) {
      return out.sublist(0, n);
    }
    return out;
  }

  static double indicativeAngle(List<GesturePoint> points) {
    final c = centroid(points);
    return math.atan2(c.y - points.first.y, c.x - points.first.x);
  }

  static List<GesturePoint> rotateBy(List<GesturePoint> points, double radians) {
    final c = centroid(points);
    final cos = math.cos(radians);
    final sin = math.sin(radians);
    return [
      for (final p in points)
        GesturePoint(
          (p.x - c.x) * cos - (p.y - c.y) * sin + c.x,
          (p.x - c.x) * sin + (p.y - c.y) * cos + c.y,
        ),
    ];
  }

  static List<GesturePoint> scaleTo(List<GesturePoint> points, double size) {
    var minX = double.infinity;
    var maxX = -double.infinity;
    var minY = double.infinity;
    var maxY = -double.infinity;
    for (final p in points) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    final width = maxX - minX;
    final height = maxY - minY;
    // Preserve aspect ratio slightly so straight lines (like "/") don't blow up noise.
    final span = math.max(width, height);
    if (span <= 1e-6) return points;
    final sx = width < span * 0.22 ? span : width;
    final sy = height < span * 0.22 ? span : height;
    return [
      for (final p in points)
        GesturePoint(
          (p.x - minX) * (size / sx),
          (p.y - minY) * (size / sy),
        ),
    ];
  }

  static List<GesturePoint> translateToOrigin(List<GesturePoint> points) {
    final c = centroid(points);
    return [for (final p in points) GesturePoint(p.x - c.x, p.y - c.y)];
  }

  static GesturePoint centroid(List<GesturePoint> points) {
    var x = 0.0;
    var y = 0.0;
    for (final p in points) {
      x += p.x;
      y += p.y;
    }
    return GesturePoint(x / points.length, y / points.length);
  }

  static double pathLength(List<GesturePoint> points) {
    var d = 0.0;
    for (var i = 1; i < points.length; i++) {
      d += _distance(points[i - 1], points[i]);
    }
    return d;
  }

  static double _distanceAtBestAngle(
    List<GesturePoint> points,
    List<GesturePoint> template,
    double a,
    double b,
    double threshold,
  ) {
    var x1 = _phi * a + (1.0 - _phi) * b;
    var f1 = _distanceAtAngle(points, template, x1);
    var x2 = (1.0 - _phi) * a + _phi * b;
    var f2 = _distanceAtAngle(points, template, x2);

    while ((b - a).abs() > threshold) {
      if (f1 < f2) {
        b = x2;
        x2 = x1;
        f2 = f1;
        x1 = _phi * a + (1.0 - _phi) * b;
        f1 = _distanceAtAngle(points, template, x1);
      } else {
        a = x1;
        x1 = x2;
        f1 = f2;
        x2 = (1.0 - _phi) * a + _phi * b;
        f2 = _distanceAtAngle(points, template, x2);
      }
    }
    return math.min(f1, f2);
  }

  static double _distanceAtAngle(
    List<GesturePoint> points,
    List<GesturePoint> template,
    double radians,
  ) {
    final rotated = rotateBy(points, radians);
    return _pathDistance(rotated, template);
  }

  static double _pathDistance(List<GesturePoint> a, List<GesturePoint> b) {
    var sum = 0.0;
    final n = math.min(a.length, b.length);
    for (var i = 0; i < n; i++) {
      sum += _distance(a[i], b[i]);
    }
    return sum / n;
  }

  static double _distance(GesturePoint a, GesturePoint b) {
    final dx = a.x - b.x;
    final dy = a.y - b.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Built-in starter strokes so Spatial Gesture Launcher works out of the box.
  static List<GestureBinding> defaultBindings() {
    List<GesturePoint> arc(double startDeg, double endDeg, int steps) {
      return List<GesturePoint>.generate(steps, (i) {
        final t = i / (steps - 1);
        final rad = (startDeg + (endDeg - startDeg) * t) * math.pi / 180.0;
        return GesturePoint(100 + 80 * math.cos(rad), 100 + 80 * math.sin(rad));
      });
    }

    final check = <GesturePoint>[
      const GesturePoint(20, 110),
      const GesturePoint(45, 135),
      const GesturePoint(75, 165),
      const GesturePoint(110, 125),
      const GesturePoint(145, 80),
      const GesturePoint(185, 30),
    ];

    final slash = List<GesturePoint>.generate(
      12,
      (i) => GesturePoint(40 + i * 12.0, 180 - i * 14.0),
    );

    final vStroke = <GesturePoint>[
      const GesturePoint(30, 30),
      const GesturePoint(65, 100),
      const GesturePoint(100, 175),
      const GesturePoint(135, 100),
      const GesturePoint(170, 30),
    ];

    return [
      GestureBinding(
        id: 'preset_search',
        name: 'Slash (/)',
        targetKind: GestureTargetKind.action,
        targetId: 'open_search',
        label: 'Command Palette',
        points: normalize(slash),
        isPreset: true,
      ),
      GestureBinding(
        id: 'preset_focus',
        name: 'Checkmark (✓)',
        targetKind: GestureTargetKind.action,
        targetId: 'toggle_focus',
        label: 'Toggle Focus Mode',
        points: normalize(check),
        isPreset: true,
      ),
      GestureBinding(
        id: 'preset_vault',
        name: 'V Shape (V)',
        targetKind: GestureTargetKind.action,
        targetId: 'open_vault',
        label: 'Black Box Vault',
        points: normalize(vStroke),
        isPreset: true,
      ),
      GestureBinding(
        id: 'preset_studio',
        name: 'C Curve (C)',
        targetKind: GestureTargetKind.action,
        targetId: 'open_studio',
        label: 'Pro Studio',
        points: normalize(arc(-40, -320, 24)),
        isPreset: true,
      ),
    ];
  }
}
