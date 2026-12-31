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
  ClockStyleSpec('digital_thin', 'Hairline'),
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
      'analog' => AnalogClock(time: time, size: 126),
      'digital_thin' => _buildDigital(hh, mm, weight: FontWeight.w200),
      'stacked_aurora' => _StackedAuroraClock(
        hh: hh,
        mm: mm,
        ss: ss,
        primary: primary,
        secondary: secondary,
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

/// Editorial stacked lockscreen clock with gradient-masked hours and ticking seconds pill.
class _StackedAuroraClock extends StatelessWidget {
  const _StackedAuroraClock({
    required this.hh,
    required this.mm,
    required this.ss,
    required this.primary,
    required this.secondary,
  });

  final String hh;
  final String mm;
  final String ss;
  final Color primary;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [primary, secondary],
              ).createShader(bounds),
              child: Text(
                hh,
                style: const TextStyle(
                  fontSize: 68,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 0.86,
                  letterSpacing: -3,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Text(
              mm,
              style: TextStyle(
                fontSize: 68,
                fontWeight: FontWeight.w800,
                color: Colors.white.withValues(alpha: 0.96),
                height: 0.86,
                letterSpacing: -3,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: secondary.withValues(alpha: 0.16),
              border: Border.all(
                color: secondary.withValues(alpha: 0.45),
                width: 1,
              ),
            ),
            child: Text(
              ss,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: secondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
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
              style: TextStyle(
                fontSize: 54,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 0.92,
                letterSpacing: 2,
                fontFeatures: const [FontFeature.tabularFigures()],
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

    // Track ring
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );

    // Subtle 12-tick bezel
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

    // Active sweeping arc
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
          // Center split-flap crease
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
