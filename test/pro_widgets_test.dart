import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillmax/widgets/glass_card.dart';

void main() {
  testWidgets('GlassCard renders child cleanly with specular rim & reducedBlur', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GlassCard(
            reducedBlur: true,
            accentTint: Colors.cyanAccent,
            child: Text('Liquid Glass Ready'),
          ),
        ),
      ),
    );
    expect(find.text('Liquid Glass Ready'), findsOneWidget);
  });
}
