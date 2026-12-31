import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/app_list_provider.dart';

/// Zero-lag adaptive music player card that smoothly shifts its gradient,
/// rim border, glow, and play button to match the active track's album art.
/// Isolated from TimeHeader's 1-second clock tick for ultra-smooth UX.
class MusicPlayerCard extends ConsumerStatefulWidget {
  const MusicPlayerCard({
    super.key,
    required this.onCardTap,
  });

  final VoidCallback onCardTap;

  @override
  ConsumerState<MusicPlayerCard> createState() => _MusicPlayerCardState();
}

class _MusicPlayerCardState extends ConsumerState<MusicPlayerCard> {
  bool? _optimisticPlaying;
  Timer? _optimisticResetTimer;
  Timer? _progressTimer;
  String _lastTrackKey = '';
  double _progress = 0.0;
  int _durationMs = 0;
  int _positionMs = 0;
  DateTime _positionCapturedAt = DateTime.now();
  bool _effectiveIsPlaying = false;

  @override
  void dispose() {
    _optimisticResetTimer?.cancel();
    _progressTimer?.cancel();
    super.dispose();
  }

  void _syncProgressTimer(bool playing, int durationMs) {
    _progressTimer?.cancel();
    if (!playing || durationMs <= 0) return;
    _progressTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final elapsed = DateTime.now()
          .difference(_positionCapturedAt)
          .inMilliseconds;
      final next = ((_positionMs + elapsed) / durationMs).clamp(0.0, 1.0);
      if ((next - _progress).abs() >= 0.004) {
        setState(() => _progress = next);
      }
    });
  }

  void _sendInstantAction(String action, {bool? optimisticPlaying}) {
    unawaited(HapticFeedback.lightImpact());
    if (action == 'next' || action == 'previous') {
      // Snap timeline immediately on track skip before metadata arrives.
      setState(() {
        _progress = 0.0;
        _positionMs = 0;
        _positionCapturedAt = DateTime.now();
      });
    }
    if (optimisticPlaying != null) {
      _optimisticResetTimer?.cancel();
      setState(() {
        _optimisticPlaying = optimisticPlaying;
        _effectiveIsPlaying = optimisticPlaying;
      });
      _syncProgressTimer(optimisticPlaying, _durationMs);
      _optimisticResetTimer = Timer(const Duration(milliseconds: 1400), () {
        if (mounted) setState(() => _optimisticPlaying = null);
      });
    }
    unawaited(ref.read(appServiceProvider).sendMediaAction(action));
  }

  @override
  Widget build(BuildContext context) {
    final mediaInfo = ref.watch(mediaSessionProvider).valueOrNull;

    if (mediaInfo == null || mediaInfo.isEmpty) {
      _progressTimer?.cancel();
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onCardTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1F1B2E), Color(0xFF111118)],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.10),
            ),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.graphic_eq_rounded,
                size: 38,
                color: Colors.white.withValues(alpha: 0.32),
              ),
              const SizedBox(height: 8),
              Text(
                'No media playing',
                style: TextStyle(
                  fontSize: 13.5,
                  color: Colors.white.withValues(alpha: 0.45),
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final title = mediaInfo['trackName'] as String? ?? 'Unknown';
    final artist = mediaInfo['artistName'] as String? ?? 'Unknown Artist';
    final nativeIsPlaying = mediaInfo['isPlaying'] as bool? ?? false;
    final albumArtBytes = mediaInfo['albumArt'] as Uint8List?;
    final dominant = Color(
      (mediaInfo['dominantColor'] as num?)?.toInt() ?? 0xFF4C1D95,
    );
    final accent = Color(
      (mediaInfo['accentColor'] as num?)?.toInt() ?? 0xFF5DE6FF,
    );
    final durationMs = (mediaInfo['durationMs'] as num?)?.toInt() ?? 0;
    final positionMs = (mediaInfo['positionMs'] as num?)?.toInt() ?? 0;

    final trackKey = '$title|$artist|$durationMs|$positionMs|$nativeIsPlaying';
    if (trackKey != _lastTrackKey) {
      _lastTrackKey = trackKey;
      if (_optimisticPlaying != null && _optimisticPlaying == nativeIsPlaying) {
        _optimisticPlaying = null;
        _optimisticResetTimer?.cancel();
      }
      _effectiveIsPlaying = _optimisticPlaying ?? nativeIsPlaying;
      _durationMs = durationMs;
      _positionMs = positionMs;
      _positionCapturedAt = DateTime.now();
      _progress = durationMs > 0
          ? (positionMs / durationMs).clamp(0.0, 1.0)
          : 0.0;
      _syncProgressTimer(_effectiveIsPlaying, durationMs);
    }

    final isPlaying = _optimisticPlaying ?? nativeIsPlaying;
    final artCachePx = (84 * MediaQuery.devicePixelRatioOf(context)).round();

    // Rich dark-tinted gradient derived dynamically from the album cover
    final cardTopLeft = Color.lerp(dominant, const Color(0xFF14141C), 0.25)!;
    final cardBottomRight = Color.lerp(
      dominant,
      const Color(0xFF0A0A10),
      0.78,
    )!;

    return RepaintBoundary(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onCardTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [cardTopLeft, cardBottomRight],
            ),
            border: Border.all(
              color: accent.withValues(alpha: 0.34),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: dominant.withValues(alpha: 0.28),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              // Album art with soft glow matching cover theme
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 120),
                    child: albumArtBytes != null && albumArtBytes.isNotEmpty
                        ? Image.memory(
                            albumArtBytes,
                            key: ValueKey<String>('$title|$artist'),
                            width: 84,
                            height: 84,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            cacheWidth: artCachePx,
                            cacheHeight: artCachePx,
                          )
                        : Container(
                            width: 84,
                            height: 84,
                            color: Colors.white.withValues(alpha: 0.08),
                            child: Icon(
                              Icons.music_note_rounded,
                              size: 36,
                              color: accent,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              // Track info + progress bar + instant transport buttons
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (_durationMs > 0) ...[
                      _WavyProgressBar(
                        progress: _progress,
                        accent: accent,
                        isPlaying: isPlaying,
                      ),
                      const SizedBox(height: 6),
                    ],
                    Row(
                      children: [
                        _TransportButton(
                          icon: Icons.skip_previous_rounded,
                          size: 24,
                          color: Colors.white.withValues(alpha: 0.9),
                          onTap: () => _sendInstantAction('previous'),
                        ),
                        const SizedBox(width: 12),
                        _TransportButton(
                          icon: isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 26,
                          color: const Color(0xFF0B0B10),
                          backgroundColor: accent,
                          diameter: 42,
                          onTap: () => _sendInstantAction(
                            isPlaying ? 'pause' : 'play',
                            optimisticPlaying: !isPlaying,
                          ),
                        ),
                        const SizedBox(width: 12),
                        _TransportButton(
                          icon: Icons.skip_next_rounded,
                          size: 24,
                          color: Colors.white.withValues(alpha: 0.9),
                          onTap: () => _sendInstantAction('next'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WavyProgressBar extends StatefulWidget {
  const _WavyProgressBar({
    required this.progress,
    required this.accent,
    required this.isPlaying,
  });

  final double progress;
  final Color accent;
  final bool isPlaying;

  @override
  State<_WavyProgressBar> createState() => _WavyProgressBarState();
}

class _WavyProgressBarState extends State<_WavyProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.isPlaying) {
      _waveController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _WavyProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying != oldWidget.isPlaying) {
      if (widget.isPlaying) {
        _waveController.repeat();
      } else {
        _waveController.stop();
      }
    }
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        height: 10,
        width: double.infinity,
        child: CustomPaint(
          painter: _WavyProgressPainter(
            progress: widget.progress,
            accent: widget.accent,
            phase: _waveController,
          ),
        ),
      ),
    );
  }
}

class _WavyProgressPainter extends CustomPainter {
  _WavyProgressPainter({
    required this.progress,
    required this.accent,
    required this.phase,
  }) : super(repaint: phase);

  final double progress;
  final Color accent;
  final Animation<double> phase;

  static const double _amplitude = 2.8;
  static const double _wavelength = 22.0;
  static const double _thumbRadius = 3.8;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    final midY = size.height / 2;
    final splitX = (size.width * progress.clamp(0.0, 1.0))
        .clamp(_thumbRadius, math.max(_thumbRadius, size.width - _thumbRadius))
        .toDouble();

    // Subtle straight track for the unplayed portion.
    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    if (splitX < size.width - 1) {
      canvas.drawLine(
        Offset(splitX, midY),
        Offset(size.width - 1, midY),
        trackPaint,
      );
    }

    // Animated sine wave for the played portion, tapering cleanly into the thumb.
    final wavePaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    const step = 1.5;
    final phaseShift = phase.value * 2 * math.pi;
    for (double x = 0; x <= splitX; x += step) {
      final taper = ((splitX - x) / 6.0).clamp(0.0, 1.0).toDouble();
      final y = midY +
          math.sin((x / _wavelength) * 2 * math.pi - phaseShift) *
              _amplitude *
              taper;
      if (x == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.lineTo(splitX, midY);
    canvas.drawPath(path, wavePaint);

    // Crisp thumb marker at the current playback position.
    canvas.drawCircle(
      Offset(splitX, midY),
      _thumbRadius,
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(covariant _WavyProgressPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.accent != accent ||
      oldDelegate.phase != phase;
}

class _TransportButton extends StatefulWidget {
  const _TransportButton({
    required this.icon,
    required this.size,
    required this.color,
    required this.onTap,
    this.backgroundColor,
    this.diameter = 36,
  });

  final IconData icon;
  final double size;
  final Color color;
  final Color? backgroundColor;
  final double diameter;
  final VoidCallback onTap;

  @override
  State<_TransportButton> createState() => _TransportButtonState();
}

class _TransportButtonState extends State<_TransportButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) {
        setState(() => _down = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.86 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOutCubic,
        child: Container(
          width: widget.diameter,
          height: widget.diameter,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color:
                widget.backgroundColor ?? Colors.white.withValues(alpha: 0.12),
          ),
          alignment: Alignment.center,
          child: Icon(widget.icon, size: widget.size, color: widget.color),
        ),
      ),
    );
  }
}
