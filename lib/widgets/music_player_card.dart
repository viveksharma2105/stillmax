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
  String _lastTrackId = '';
  double _progress = 0.0;
  int _durationMs = 0;
  int _positionMs = 0;
  DateTime _positionCapturedAt = DateTime.now();
  DateTime? _seekHoldUntil;
  bool _isScrubbing = false;
  bool _effectiveIsPlaying = false;

  @override
  void dispose() {
    _optimisticResetTimer?.cancel();
    _progressTimer?.cancel();
    super.dispose();
  }

  void _syncProgressTimer(bool playing, int durationMs) {
    _progressTimer?.cancel();
    if (!playing || durationMs <= 0 || _isScrubbing) return;
    _progressTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _isScrubbing) return;
      final elapsed = DateTime.now()
          .difference(_positionCapturedAt)
          .inMilliseconds;
      final next = ((_positionMs + elapsed) / durationMs).clamp(0.0, 1.0);
      if ((next - _progress).abs() >= 0.004) {
        setState(() => _progress = next);
      }
    });
  }

  void _onScrubStart(double fraction) {
    _progressTimer?.cancel();
    setState(() {
      _isScrubbing = true;
      _progress = fraction.clamp(0.0, 1.0);
    });
  }

  void _onScrubUpdate(double fraction) {
    setState(() {
      _progress = fraction.clamp(0.0, 1.0);
    });
  }

  void _onScrubCancel() {
    setState(() => _isScrubbing = false);
    _syncProgressTimer(_effectiveIsPlaying, _durationMs);
  }

  void _onSeekCommit(double fraction) {
    final clamped = fraction.clamp(0.0, 1.0);
    final targetMs = (_durationMs * clamped).round();
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _isScrubbing = false;
      _progress = clamped;
      _positionMs = targetMs;
      _positionCapturedAt = DateTime.now();
      _seekHoldUntil = DateTime.now().add(const Duration(milliseconds: 700));
    });
    _syncProgressTimer(_effectiveIsPlaying, _durationMs);
    unawaited(
      ref.read(appServiceProvider).sendMediaAction('seek', positionMs: targetMs),
    );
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

    final trackId = '$title|$artist|$durationMs';
    final trackKey = '$trackId|$positionMs|$nativeIsPlaying';
    if (trackKey != _lastTrackKey) {
      final isNewTrack = trackId != _lastTrackId;
      _lastTrackKey = trackKey;
      _lastTrackId = trackId;
      if (isNewTrack) {
        _seekHoldUntil = null;
      }
      if (_optimisticPlaying != null && _optimisticPlaying == nativeIsPlaying) {
        _optimisticPlaying = null;
        _optimisticResetTimer?.cancel();
      }
      _effectiveIsPlaying = _optimisticPlaying ?? nativeIsPlaying;
      _durationMs = durationMs;
      final holdActive =
          _seekHoldUntil != null && DateTime.now().isBefore(_seekHoldUntil!);
      if (!_isScrubbing && !holdActive) {
        _positionMs = positionMs;
        _positionCapturedAt = DateTime.now();
        _progress = durationMs > 0
            ? (positionMs / durationMs).clamp(0.0, 1.0)
            : 0.0;
      }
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
                    const SizedBox(height: 1),
                    if (_durationMs > 0)
                      _WavyProgressBar(
                        progress: _progress,
                        durationMs: _durationMs,
                        accent: accent,
                        isPlaying: isPlaying,
                        onScrubStart: _onScrubStart,
                        onScrubUpdate: _onScrubUpdate,
                        onScrubCancel: _onScrubCancel,
                        onSeekCommit: _onSeekCommit,
                      )
                    else
                      const SizedBox(height: 20),
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        _TransportButton(
                          icon: Icons.skip_previous_rounded,
                          size: 24,
                          color: Colors.white.withValues(alpha: 0.9),
                          onTap: () => _sendInstantAction('previous'),
                        ),
                        const SizedBox(width: 10),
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
                        const SizedBox(width: 10),
                        _TransportButton(
                          icon: Icons.skip_next_rounded,
                          size: 24,
                          color: Colors.white.withValues(alpha: 0.9),
                          onTap: () => _sendInstantAction('next'),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: _AudioVisualizer(
                              accent: accent,
                              isPlaying: isPlaying,
                            ),
                          ),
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
    required this.durationMs,
    required this.accent,
    required this.isPlaying,
    required this.onScrubStart,
    required this.onScrubUpdate,
    required this.onScrubCancel,
    required this.onSeekCommit,
  });

  final double progress;
  final int durationMs;
  final Color accent;
  final bool isPlaying;
  final ValueChanged<double> onScrubStart;
  final ValueChanged<double> onScrubUpdate;
  final VoidCallback onScrubCancel;
  final ValueChanged<double> onSeekCommit;

  @override
  State<_WavyProgressBar> createState() => _WavyProgressBarState();
}

class _WavyProgressBarState extends State<_WavyProgressBar>
    with TickerProviderStateMixin {
  late final AnimationController _waveController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final AnimationController _zoomController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
  );
  late final Animation<double> _zoomAnim = CurvedAnimation(
    parent: _zoomController,
    curve: Curves.easeOutBack,
    reverseCurve: Curves.easeInCubic,
  );
  late final Listenable _repaintListenable = Listenable.merge([
    _waveController,
    _zoomAnim,
  ]);
  bool _scrubbing = false;
  double _dragFraction = 0.0;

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
    _zoomController.dispose();
    super.dispose();
  }

  double _fractionFor(double dx, double width) {
    if (width <= 0) return 0.0;
    return (dx / width).clamp(0.0, 1.0).toDouble();
  }

  String _formatMs(int ms) {
    final totalSec = math.max(0, ms ~/ 1000);
    final mins = totalSec ~/ 60;
    final secs = totalSec % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  void _beginScrub(double fraction) {
    _dragFraction = fraction;
    if (!_scrubbing) {
      setState(() => _scrubbing = true);
    }
    _zoomController.forward();
    widget.onScrubStart(fraction);
  }

  void _updateScrub(double fraction) {
    _dragFraction = fraction;
    widget.onScrubUpdate(fraction);
  }

  void _commitScrub(double fraction) {
    _dragFraction = fraction;
    setState(() => _scrubbing = false);
    _zoomController.reverse();
    widget.onSeekCommit(fraction);
  }

  void _cancelScrub() {
    if (_scrubbing) {
      setState(() => _scrubbing = false);
    }
    _zoomController.reverse();
    widget.onScrubCancel();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final activeFraction = _scrubbing ? _dragFraction : widget.progress;
        final previewMs = (widget.durationMs * activeFraction).round();
        final pillLeft = (width * activeFraction - 22.0)
            .clamp(0.0, math.max(0.0, width - 44.0))
            .toDouble();

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _beginScrub(_fractionFor(d.localPosition.dx, width)),
          onTapUp: (d) => _commitScrub(_fractionFor(d.localPosition.dx, width)),
          onTapCancel: _cancelScrub,
          onHorizontalDragStart: (d) =>
              _beginScrub(_fractionFor(d.localPosition.dx, width)),
          onHorizontalDragUpdate: (d) =>
              _updateScrub(_fractionFor(d.localPosition.dx, width)),
          onHorizontalDragEnd: (_) => _commitScrub(_dragFraction),
          onHorizontalDragCancel: _cancelScrub,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _zoomAnim,
                  builder: (context, child) {
                    final z = _zoomAnim.value;
                    return Transform.scale(
                      scale: 1.0 + 0.035 * z,
                      child: child,
                    );
                  },
                  child: SizedBox(
                    height: 20,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _WavyProgressPainter(
                        progress: widget.progress,
                        accent: widget.accent,
                        phase: _waveController,
                        zoom: _zoomAnim,
                        repaint: _repaintListenable,
                      ),
                    ),
                  ),
                ),
              ),
              if (_scrubbing)
                Positioned(
                  top: -22,
                  left: pillLeft,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xE6101018),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: widget.accent.withValues(alpha: 0.65),
                          width: 0.9,
                        ),
                      ),
                      child: Text(
                        _formatMs(previewMs),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: widget.accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _WavyProgressPainter extends CustomPainter {
  _WavyProgressPainter({
    required this.progress,
    required this.accent,
    required this.phase,
    required this.zoom,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final double progress;
  final Color accent;
  final Animation<double> phase;
  final Animation<double> zoom;

  static const double _wavelength = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    final z = zoom.value;
    final safeZ = z.clamp(0.0, 1.25).toDouble();
    final midY = size.height / 2;
    final thumbRadius = 3.8 + 2.8 * safeZ;
    final amplitude = 2.8 + 1.8 * safeZ;
    final splitX = (size.width * progress.clamp(0.0, 1.0))
        .clamp(thumbRadius, math.max(thumbRadius, size.width - thumbRadius))
        .toDouble();

    // Subtle straight track for the unplayed portion.
    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.18 + 0.12 * z.clamp(0.0, 1.0))
      ..strokeWidth = 2.2 + 0.8 * safeZ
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
      ..strokeWidth = 2.6 + 0.9 * safeZ
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    const step = 1.5;
    final phaseShift = phase.value * 2 * math.pi;
    for (double x = 0; x <= splitX; x += step) {
      final taper = ((splitX - x) / 6.0).clamp(0.0, 1.0).toDouble();
      final y = midY +
          math.sin((x / _wavelength) * 2 * math.pi - phaseShift) *
              amplitude *
              taper;
      if (x == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.lineTo(splitX, midY);
    canvas.drawPath(path, wavePaint);

    // Pop halo while touching/scrubbing.
    if (z > 0.01) {
      canvas.drawCircle(
        Offset(splitX, midY),
        thumbRadius + 6.0 * safeZ,
        Paint()..color = accent.withValues(alpha: 0.28 * z.clamp(0.0, 1.0)),
      );
    }

    // Crisp thumb marker at the current playback position.
    canvas.drawCircle(
      Offset(splitX, midY),
      thumbRadius,
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(covariant _WavyProgressPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.accent != accent ||
      oldDelegate.phase != phase ||
      oldDelegate.zoom != zoom;
}

/// GPU-light rhythmic visualizer bars synced to playback state (no RECORD_AUDIO
/// permission needed; works cleanly with DRM players like Spotify / YouTube Music).
class _AudioVisualizer extends StatefulWidget {
  const _AudioVisualizer({
    required this.accent,
    required this.isPlaying,
  });

  final Color accent;
  final bool isPlaying;

  @override
  State<_AudioVisualizer> createState() => _AudioVisualizerState();
}

class _AudioVisualizerState extends State<_AudioVisualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.isPlaying) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _AudioVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying != oldWidget.isPlaying) {
      if (widget.isPlaying) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: 48,
        height: 24,
        child: CustomPaint(
          painter: _VisualizerPainter(
            accent: widget.accent,
            isPlaying: widget.isPlaying,
            animation: _controller,
          ),
        ),
      ),
    );
  }
}

class _VisualizerPainter extends CustomPainter {
  _VisualizerPainter({
    required this.accent,
    required this.isPlaying,
    required this.animation,
  }) : super(repaint: animation);

  final Color accent;
  final bool isPlaying;
  final Animation<double> animation;

  static const int _barCount = 7;
  static const List<double> _freqs = [2.0, 3.0, 5.0, 4.0, 6.0, 3.0, 2.0];
  static const List<double> _phases = [0.0, 1.1, 2.3, 0.7, 3.1, 1.8, 2.7];
  static const List<double> _restHeights = [0.24, 0.36, 0.48, 0.32, 0.44, 0.30, 0.22];

  @override
  void paint(Canvas canvas, Size size) {
    final totalGap = (_barCount - 1) * 3.0;
    final barWidth = ((size.width - totalGap) / _barCount).clamp(2.5, 5.0);
    final startX = (size.width - (_barCount * barWidth + totalGap)) / 2;
    final t = animation.value * 2 * math.pi;

    for (var i = 0; i < _barCount; i++) {
      final double level;
      if (isPlaying) {
        final waveA = 0.5 + 0.5 * math.sin(t * _freqs[i] + _phases[i]);
        final waveB = 0.5 + 0.5 * math.cos(t * (_freqs[i] * 0.5 + 1.0) - _phases[i]);
        final envelope = 0.72 + 0.28 * math.sin(i / (_barCount - 1) * math.pi);
        level = (0.20 + 0.80 * (waveA * 0.65 + waveB * 0.35) * envelope)
            .clamp(0.18, 1.0)
            .toDouble();
      } else {
        level = _restHeights[i];
      }

      final barHeight = math.max(3.5, size.height * level);
      final left = startX + i * (barWidth + 3.0);
      final top = (size.height - barHeight) / 2;
      final paint = Paint()
        ..color = accent.withValues(alpha: isPlaying ? (0.58 + 0.42 * level) : 0.38);

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, barWidth, barHeight),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VisualizerPainter oldDelegate) =>
      oldDelegate.accent != accent ||
      oldDelegate.isPlaying != isPlaying ||
      oldDelegate.animation != animation;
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
