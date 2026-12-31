import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillmax/services/app_service.dart';
import 'package:stillmax/state/app_list_provider.dart';
import 'package:stillmax/widgets/glass_card.dart';
import 'package:stillmax/widgets/music_player_card.dart';

class _RecordingAppService extends AppService {
  final List<(String, int?)> actions = [];

  @override
  Future<void> sendMediaAction(String action, {int? positionMs}) async {
    actions.add((action, positionMs));
  }
}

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

  testWidgets('MusicPlayerCard renders wavy timeline, visualizer & seeks on tap', (
    tester,
  ) async {
    final fakeService = _RecordingAppService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appServiceProvider.overrideWithValue(fakeService),
          mediaSessionProvider.overrideWith(
            (ref) => Stream.value({
              'trackName': 'Starlight',
              'artistName': 'Muse',
              'isPlaying': false,
              'durationMs': 240000,
              'positionMs': 60000,
              'dominantColor': 0xFF1E293B,
              'accentColor': 0xFF38BDF8,
            }),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 140,
              child: MusicPlayerCard(onCardTap: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Starlight'), findsOneWidget);

    final waveFinder = find
        .descendant(
          of: find.byType(MusicPlayerCard),
          matching: find.byType(GestureDetector),
        )
        .at(1);
    final box = tester.getRect(waveFinder);
    await tester.tapAt(box.center);
    await tester.pump();
    expect(fakeService.actions.length, 1);
    expect(fakeService.actions.first.$1, 'seek');
    expect(fakeService.actions.first.$2, closeTo(120000, 10000));
  });
}
