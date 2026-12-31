import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillmax/widgets/clock_themes.dart';

void main() {
  test('nextClockStyle cycles cleanly through all 6 themes and wraps', () {
    var current = kClockStyles.first.id;
    final visited = <String>{current};
    for (var i = 0; i < kClockStyles.length - 1; i++) {
      current = nextClockStyle(current);
      visited.add(current);
    }
    expect(visited.length, kClockStyles.length);
    expect(nextClockStyle(current), kClockStyles.first.id);
    expect(nextClockStyle('unknown_legacy'), kClockStyles.first.id);
  });

  testWidgets('all clock themes render cleanly without exceptions', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 31, 18, 24, 42);
    for (final style in kClockStyles) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ThemedClockFace(
                styleId: style.id,
                time: now,
                primary: const Color(0xFFD2BBFF),
                secondary: const Color(0xFF5DE6FF),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: 'Failed on ${style.id}');
    }
  });
}
