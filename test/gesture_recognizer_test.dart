import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:stillmax/services/gesture_recognizer.dart';

void main() {
  group('DollarOneRecognizer', () {
    final presets = DollarOneRecognizer.defaultBindings();

    List<GesturePoint> makeV({double scale = 1.0, double dx = 0, double dy = 0}) {
      return [
        GesturePoint(dx + 30 * scale, dy + 30 * scale),
        GesturePoint(dx + 65 * scale, dy + 100 * scale),
        GesturePoint(dx + 100 * scale, dy + 175 * scale),
        GesturePoint(dx + 135 * scale, dy + 100 * scale),
        GesturePoint(dx + 170 * scale, dy + 30 * scale),
      ];
    }

    List<GesturePoint> makeArc(double startDeg, double endDeg, int steps) {
      return List<GesturePoint>.generate(steps, (i) {
        final t = i / (steps - 1);
        final rad = (startDeg + (endDeg - startDeg) * t) * math.pi / 180.0;
        return GesturePoint(150 + 120 * math.cos(rad), 150 + 120 * math.sin(rad));
      });
    }

    test('recognizes scaled and translated V stroke as vault preset', () {
      final candidate = makeV(scale: 1.8, dx: 40, dy: 90);
      final match = DollarOneRecognizer.recognize(candidate, presets);
      expect(match, isNotNull);
      expect(match!.binding.targetId, 'open_vault');
      expect(match.score, greaterThan(0.85));
    });

    test('recognizes C curve regardless of larger scale', () {
      final candidate = makeArc(-40, -320, 28);
      final match = DollarOneRecognizer.recognize(candidate, presets);
      expect(match, isNotNull);
      expect(match!.binding.targetId, 'open_studio');
      expect(match.score, greaterThan(0.85));
    });

    test('recognizes diagonal slash as Command Palette', () {
      final slash = List<GesturePoint>.generate(
        16,
        (i) => GesturePoint(10 + i * 18.0, 260 - i * 20.0),
      );
      final match = DollarOneRecognizer.recognize(slash, presets);
      expect(match, isNotNull);
      expect(match!.binding.targetId, 'open_search');
    });

    test('detects high-similarity conflict against existing gesture', () {
      final conflicts = DollarOneRecognizer.findConflicts(
        makeV(scale: 1.2, dx: 15, dy: 10),
        presets,
      );
      expect(conflicts, isNotEmpty);
      expect(conflicts.first.existing.id, 'preset_vault');
      expect(conflicts.first.similarity, greaterThan(0.82));
    });

    test('rejects tiny strokes under 4 points', () {
      final match = DollarOneRecognizer.recognize(
        const [GesturePoint(0, 0), GesturePoint(10, 10)],
        presets,
      );
      expect(match, isNull);
    });
  });
}
