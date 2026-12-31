import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'analog_clock.dart';

class ClockStyleSpec {
  const ClockStyleSpec(this.id, this.label);
  final String id;
  final String label;
}

const List<ClockStyleSpec> kClockStyles = [
  ClockStyleSpec('digital', 'Classic'),
  ClockStyleSpec('analog', 'Analog'),
  ClockStyleSpec('stacked_aurora', 'Aurora'),
  ClockStyleSpec('neon_glass', 'Neon Glass'),
  ClockStyleSpec('cyber_chrono', 'Chrono Arc'),
  ClockStyleSpec('split_flip', 'Split Flip'),
];

String nextClockStyle(String currentId) {
  final idx = kClockStyles.indexWhere((s) => s.id == currentId);
  if (idx < 0) return kClockStyles.first.id;
  return kClockStyles[(idx + 1) % kClockStyles.length].id;
}

String labelForClockStyle(String id) {
  for (final s in kClockStyles) {
    if (s.id == id) return s.label;
  }
  return 'Classic';
}

/// Renders the selected clock theme using pure GPU-light typography,
/// gradients, strokes, and CustomPainters (zero live BackdropFilter cost).
class ThemedClockFace extends StatelessWidget {
  const ThemedClockFace({
    super.key,
    required this.styleId,
    required this.time,
    required this.primary,
    required this.secondary,
  });

  final String styleId;
  final DateTime time;
  final Color primary;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    final hh = DateFormat('HH').format(time);
    final mm = DateFormat('mm').format(time);
    final ss = DateFormat('ss').format(time);
    final secProgress = (time.second % 60) / 60.0;

    return switch (styleId) {
      'analog' => Padding(
        // Visually balance the circular dial cleanly inside the clock slot.
        padding: const EdgeInsets.only(left: 34, bottom: 2),
        child: AnalogClock(
          time: time,
          size: 132,
          primary: primary,
          secondary: secondary,
        ),
      ),
      'stacked_aurora' => _AuroraWaveClock(
        hh: hh,
        mm: mm,
        ss: ss,
        secProgress: secProgress,
      ),
      'neon_glass' => _NeonGlassClock(
        hh: hh,
        mm: mm,
        secProgress: secProgress,
        primary: primary,
        secondary: secondary,
      ),
      'cyber_chrono' => _ChronoArcClock(
        hh: hh,
        mm: mm,
        ss: ss,
        secProgress: secProgress,
        primary: primary,
        secondary: secondary,
      ),
      'split_flip' => _SplitFlipClock(
        hh: hh,
        mm: mm,
        evenSecond: time.second.isEven,
        primary: primary,
        secondary: secondary,
      ),
      _ => _buildDigital(hh, mm, weight: FontWeight.w700),
    };
  }

  Widget _buildDigital(String hh, String mm, {required FontWeight weight}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          hh,
          style: TextStyle(
            fontSize: 94,
            fontWeight: weight,
            color: const Color(0xFFE53935),
            height: 0.96,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          ':$mm',
          style: TextStyle(
            fontSize: 94,
            fontWeight: weight,
            color: Colors.white,
            height: 0.96,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// Cinematic Electric Aurora clock: full-spectrum rose-violet-cyan gradient
/// typography with ambient glow halo, glass seconds badge, and glowing horizon bar.
class _AuroraWaveClock extends StatelessWidget {
  const _AuroraWaveClock({
    required this.hh,
    required this.mm,
    required this.ss,
    required this.secProgress,
  });

  final String hh;
  final String mm;
  final String ss;
  final double secProgress;

  static const _auroraStops = <Color>[
    Color(0xFFFF6EC7), // electric rose
    Color(0xFFA855F7), // neon violet
    Color(0xFF38BDF8), // arctic cyan
    Color(0xFF34D399), // northern emerald
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Stack(
              children: [
                // Subtle soft glow behind gradient digits
                Text(
                  '$hh:$mm',
                  style: TextStyle(
                    fontSize: 84,
                    fontWeight: FontWeight.w800,
                    height: 0.94,
                    letterSpacing: -3.2,
                    color: Colors.transparent,
                    shadows: [
                      Shadow(
                        color: const Color(0xFFFF6EC7).withValues(alpha: 0.34),
                        blurRadius: 26,
                      ),
                      Shadow(
                        color: const Color(0xFF38BDF8).withValues(alpha: 0.30),
                        blurRadius: 34,
                        offset: const Offset(18, 4),
                      ),
                    ],
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: _auroraStops,
                    stops: [0.0, 0.36, 0.72, 1.0],
                  ).createShader(bounds),
                  child: Text(
                    '$hh:$mm',
                    style: const TextStyle(
                      fontSize: 84,
                      fontWeight: FontWeight.w800,
                      height: 0.94,
                      letterSpacing: -3.2,
                      color: Colors.white,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFFFF6EC7).withValues(alpha: 0.22),
                      const Color(0xFF38BDF8).withValues(alpha: 0.22),
                    ],
                  ),
                  border: Border.all(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  ss,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFCCFBF1),
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: 224,
          height: 2.8,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: Stack(
              children: [
                Container(color: Colors.white.withValues(alpha: 0.10)),
                FractionallySizedBox(
                  widthFactor: secProgress.clamp(0.03, 1.0),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: _auroraStops),
                    ),
                    child: SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Hollow neon-outlined hours paired with radiant solid minutes and a seconds micro-bar.
class _NeonGlassClock extends StatelessWidget {
  const _NeonGlassClock({
    required this.hh,
    required this.mm,
    required this.secProgress,
    required this.primary,
    required this.secondary,
  });

  final String hh;
  final String mm;
  final double secProgress;
  final Color primary;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = primary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              hh,
              style: TextStyle(
                fontSize: 88,
                fontWeight: FontWeight.w800,
                height: 0.96,
                letterSpacing: -2,
                foreground: strokePaint,
                shadows: [
                  Shadow(
                    color: primary.withValues(alpha: 0.65),
                    blurRadius: 18,
                  ),
                ],
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(
                ':',
                style: TextStyle(
                  fontSize: 72,
                  fontWeight: FontWeight.w300,
                  color: secondary.withValues(alpha: 0.8),
                  height: 0.9,
                ),
              ),
            ),
            Text(
              mm,
              style: TextStyle(
                fontSize: 88,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 0.96,
                letterSpacing: -2,
                shadows: [
                  Shadow(
                    color: secondary.withValues(alpha: 0.5),
                    blurRadius: 20,
                  ),
                ],
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: 196,
          height: 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: Stack(
              children: [
                Container(color: Colors.white.withValues(alpha: 0.12)),
                FractionallySizedBox(
                  widthFactor: secProgress.clamp(0.02, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [primary, secondary]),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Futuristic tabular clock anchored by a sweeping live seconds arc ring.
class _ChronoArcClock extends StatelessWidget {
  const _ChronoArcClock({
    required this.hh,
    required this.mm,
    required this.ss,
    required this.secProgress,
    required this.primary,
    required this.secondary,
  });

  final String hh;
  final String mm;
  final String ss;
  final double secProgress;
  final Color primary;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 106,
          height: 106,
          child: CustomPaint(
            painter: _ChronoRingPainter(
              progress: secProgress,
              primary: primary,
              secondary: secondary,
            ),
            child: Center(
              child: Text(
                ss,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: secondary,
                  letterSpacing: 1,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              hh,
              style: const TextStyle(
                fontSize: 54,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 0.92,
                letterSpacing: 2,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              mm,
              style: TextStyle(
                fontSize: 54,
                fontWeight: FontWeight.w300,
                color: primary,
                height: 0.92,
                letterSpacing: 2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ChronoRingPainter extends CustomPainter {
  _ChronoRingPainter({
    required this.progress,
    required this.primary,
    required this.secondary,
  });

  final double progress;
  final Color primary;
  final Color secondary;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 6;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );

    final tickPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      final a = (i * 30 - 90) * math.pi / 180;
      canvas.drawLine(
        Offset(
          center.dx + (radius - 10) * math.cos(a),
          center.dy + (radius - 10) * math.sin(a),
        ),
        Offset(
          center.dx + (radius - 14) * math.cos(a),
          center.dy + (radius - 14) * math.sin(a),
        ),
        tickPaint,
      );
    }

    final rect = Rect.fromCircle(center: center, radius: radius);
    final sweep = math.max(0.08, progress * 2 * math.pi);
    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 1.5 * math.pi,
        colors: [primary, secondary, primary],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5.5;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _ChronoRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary;
}

/// Twin tilted-sheen glass plaques inspired by retro-modern split-flap clocks.
class _SplitFlipClock extends StatelessWidget {
  const _SplitFlipClock({
    required this.hh,
    required this.mm,
    required this.evenSecond,
    required this.primary,
    required this.secondary,
  });

  final String hh;
  final String mm;
  final bool evenSecond;
  final Color primary;
  final Color secondary;

  Widget _tile(String text, Color rimColor) {
    return Container(
      width: 96,
      height: 102,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            rimColor.withValues(alpha: 0.22),
            const Color(0xCC12121A),
            const Color(0xE60C0C12),
          ],
        ),
        border: Border.all(color: rimColor.withValues(alpha: 0.35), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: rimColor.withValues(alpha: 0.14),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            text,
            style: const TextStyle(
              fontSize: 56,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -1.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            child: Container(
              height: 1.6,
              color: Colors.black.withValues(alpha: 0.55),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _tile(hh, primary),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 220),
            opacity: evenSecond ? 1.0 : 0.25,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: secondary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
          ),
        ),
        _tile(mm, secondary),
      ],
    );
  }
}
