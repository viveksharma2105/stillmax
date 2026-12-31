import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Luxury nocturnal analog chronograph dial with 60 precision ticks,
/// tapered baton hands, live sweeping second hand with counterweight,
/// and subtle wallpaper-adaptive accents.
class AnalogClock extends StatelessWidget {
  const AnalogClock({
    super.key,
    required this.time,
    this.size = 142,
    this.primary = const Color(0xFFD2BBFF),
    this.secondary = const Color(0xFF5DE6FF),
  });

  final DateTime time;
  final double size;
  final Color primary;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AnalogClockPainter(
          time: time,
          primary: primary,
          secondary: secondary,
        ),
      ),
    );
  }
}

class _AnalogClockPainter extends CustomPainter {
  _AnalogClockPainter({
    required this.time,
    required this.primary,
    required this.secondary,
  });

  final DateTime time;
  final Color primary;
  final Color secondary;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 4;
    final dialRect = Rect.fromCircle(center: center, radius: radius);

    // Outer ambient glow halo
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = primary.withValues(alpha: 0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );

    // Deep sapphire glass dial fill with subtle top-left sheen
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.15,
          colors: [
            const Color(0xFF282538),
            const Color(0xFF14131D),
            const Color(0xFF0A0A10),
          ],
          stops: const [0.0, 0.58, 1.0],
        ).createShader(dialRect),
    );

    // Gradient metallic bezel ring
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = SweepGradient(
          colors: [
            primary.withValues(alpha: 0.72),
            Colors.white.withValues(alpha: 0.14),
            secondary.withValues(alpha: 0.65),
            Colors.white.withValues(alpha: 0.14),
            primary.withValues(alpha: 0.72),
          ],
        ).createShader(dialRect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Subtle inner chapter ring
    canvas.drawCircle(
      center,
      radius - 13,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    // 60 minute / hour baton indices
    for (var i = 0; i < 60; i++) {
      final isQuarter = i % 15 == 0;
      final isHour = i % 5 == 0;
      final angle = (i * 6 - 90) * math.pi / 180;
      final outer = radius - 6;
      final inner = isQuarter
          ? radius - 16
          : (isHour ? radius - 12.5 : radius - 9);

      final paint = Paint()
        ..color = isQuarter
            ? primary
            : (isHour
                  ? Colors.white.withValues(alpha: 0.82)
                  : Colors.white.withValues(alpha: 0.22))
        ..strokeWidth = isQuarter ? 2.6 : (isHour ? 1.7 : 0.9)
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(
          center.dx + outer * math.cos(angle),
          center.dy + outer * math.sin(angle),
        ),
        Offset(
          center.dx + inner * math.cos(angle),
          center.dy + inner * math.sin(angle),
        ),
        paint,
      );
    }

    final sec = time.second + time.millisecond / 1000.0;
    final min = time.minute + sec / 60.0;
    final hr = (time.hour % 12) + min / 60.0;

    final hourAngle = (hr * 30 - 90) * math.pi / 180;
    final minuteAngle = (min * 6 - 90) * math.pi / 180;
    final secondAngle = (sec * 6 - 90) * math.pi / 180;

    // Hour hand (tapered baton + subtle shadow)
    _drawBatonHand(
      canvas,
      center,
      hourAngle,
      length: radius * 0.50,
      tail: radius * 0.12,
      baseWidth: 5.0,
      tipWidth: 2.2,
      color: Colors.white,
    );

    // Minute hand
    _drawBatonHand(
      canvas,
      center,
      minuteAngle,
      length: radius * 0.74,
      tail: radius * 0.15,
      baseWidth: 3.8,
      tipWidth: 1.5,
      color: Colors.white.withValues(alpha: 0.95),
    );

    // Live sweeping second hand with counterweight tail
    final secEnd = Offset(
      center.dx + radius * 0.80 * math.cos(secondAngle),
      center.dy + radius * 0.80 * math.sin(secondAngle),
    );
    final secTail = Offset(
      center.dx - radius * 0.22 * math.cos(secondAngle),
      center.dy - radius * 0.22 * math.sin(secondAngle),
    );
    canvas.drawLine(
      secTail,
      secEnd,
      Paint()
        ..color = secondary
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
    // Tiny glowing counterweight pip
    canvas.drawCircle(
      secTail,
      2.6,
      Paint()..color = secondary.withValues(alpha: 0.9),
    );

    // Multi-layer center pinion cap
    canvas.drawCircle(center, 5.5, Paint()..color = const Color(0xFF0E0E14));
    canvas.drawCircle(center, 4.0, Paint()..color = secondary);
    canvas.drawCircle(center, 1.6, Paint()..color = Colors.white);
  }

  void _drawBatonHand(
    Canvas canvas,
    Offset center,
    double angle, {
    required double length,
    required double tail,
    required double baseWidth,
    required double tipWidth,
    required Color color,
  }) {
    final dx = math.cos(angle);
    final dy = math.sin(angle);
    final px = -dy;
    final py = dx;

    final path = Path()
      ..moveTo(
        center.dx - dx * tail + px * (baseWidth * 0.45),
        center.dy - dy * tail + py * (baseWidth * 0.45),
      )
      ..lineTo(
        center.dx + dx * length + px * (tipWidth * 0.5),
        center.dy + dy * length + py * (tipWidth * 0.5),
      )
      ..lineTo(
        center.dx + dx * length - px * (tipWidth * 0.5),
        center.dy + dy * length - py * (tipWidth * 0.5),
      )
      ..lineTo(
        center.dx - dx * tail - px * (baseWidth * 0.45),
        center.dy - dy * tail - py * (baseWidth * 0.45),
      )
      ..close();

    // Soft shadow for depth
    canvas.drawPath(
      path.shift(const Offset(0, 1.5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
    );
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _AnalogClockPainter oldDelegate) {
    return oldDelegate.time != time ||
        oldDelegate.primary != primary ||
        oldDelegate.secondary != secondary;
  }
}
