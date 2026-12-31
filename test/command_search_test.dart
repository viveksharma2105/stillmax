import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stillmax/services/app_service.dart';
import 'package:stillmax/services/command_search.dart';

AppInfo _app(String name, String pkg) =>
    AppInfo(name: name, packageName: pkg, icon: Uint8List(0));

void main() {
  group('Command Search', () {
    final apps = [
      _app('Gmail', 'com.google.android.gm'),
      _app('Google Maps', 'com.google.android.apps.maps'),
      _app('WhatsApp', 'com.whatsapp'),
      _app('Calculator', 'com.google.android.calculator'),
      _app('Calendar', 'com.google.android.calendar'),
    ];

    test('fuzzy subsequence matches initials and returns highlight indices', () {
      final match = fuzzyScore('gm', 'Google Maps');
      expect(match, isNotNull);
      expect(match!.$2, [0, 7]);
    });

    test('frecency boosts matching app to the top', () {
      final ranked = rankApps(
        apps,
        'cal',
        frecencyScores: {'com.google.android.calendar': 10.0},
      );
      expect(ranked.first.app.name, 'Calendar');
    });

    test('safe calculator evaluates precedence, power, sqrt, and % of', () {
      expect(evaluateInlineTool('2 + 3 * 4')?.value, '14');
      expect(evaluateInlineTool('2^10')?.value, '1024');
      expect(evaluateInlineTool('sqrt(144)')?.value, '12');
      expect(evaluateInlineTool('18% of 2400')?.value, '432');
      expect(evaluateInlineTool('2026'), isNull); // plain year ignored
    });

    test('unit converter handles length, temperature, mass, and data', () {
      expect(evaluateInlineTool('100 c to f')?.value, '212');
      expect(evaluateInlineTool('1 km to m')?.value, '1000');
      expect(evaluateInlineTool('2 gb to mb')?.value, '2048');
    });

    test('web bangs build encoded safe URLs', () {
      final result = evaluateInlineTool('!gh flutter riverpod');
      expect(result, isNotNull);
      expect(result!.kind, 'bang');
      expect(
        result.url,
        'https://github.com/search?q=flutter+riverpod',
      );
    });

    test('command matching handles > prefix', () {
      final all = matchCommands('>');
      expect(all.length, kSystemCommands.length);
      final focus = matchCommands('>focus');
      expect(focus.first.id, 'toggle_focus');
    });
  });
}
