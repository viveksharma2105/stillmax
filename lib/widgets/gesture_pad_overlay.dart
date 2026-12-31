import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/gesture_recognizer.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';

/// Translucent fullscreen Spatial Gesture Pad powered by the $1 Unistroke
/// Recognizer with neon ribbon ink rendering and haptic confirmation.
class GesturePadOverlay extends StatefulWidget {
  const GesturePadOverlay({
    super.key,
    required this.bindings,
    required this.accentColor,
    required this.onMatched,
    required this.onClose,
  });

  final List<GestureBinding> bindings;
  final Color accentColor;
  final ValueChanged<GestureMatch> onMatched;
  final VoidCallback onClose;

  @override
  State<GesturePadOverlay> createState() => _GesturePadOverlayState();
}

class _GesturePadOverlayState extends State<GesturePadOverlay> {
  List<Offset> _points = <Offset>[];
  String _status = 'Draw a gesture stroke';
  double? _lastConfidence;

  void _onPanStart(DragStartDetails details) {
    HapticFeedback.selectionClick();
    setState(() {
      _points = [details.localPosition];
      _status = 'Keep drawing…';
      _lastConfidence = null;
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    setState(() {
      _points = [..._points, details.localPosition];
    });
  }

  void _onPanEnd(DragEndDetails details) {
    if (_points.length < 4) {
      setState(() {
        _points = <Offset>[];
        _status = 'Stroke too short — try again';
      });
      return;
    }

    final raw = [for (final p in _points) GesturePoint(p.dx, p.dy)];
    final match = DollarOneRecognizer.recognize(raw, widget.bindings);
    if (match != null) {
      HapticFeedback.mediumImpact();
      setState(() {
        _status = match.binding.label;
        _lastConfidence = match.score;
      });
      Future<void>.delayed(const Duration(milliseconds: 140), () {
        if (mounted) widget.onMatched(match);
      });
    } else {
      HapticFeedback.heavyImpact();
      setState(() {
        _status = 'No match — try again';
        _lastConfidence = null;
        _points = <Offset>[];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(color: const Color(0xBA0C0C12)),
            ),
          ),
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: _onPanStart,
              onPanUpdate: _onPanUpdate,
              onPanEnd: _onPanEnd,
              child: CustomPaint(
                painter: _InkTrailPainter(
                  points: _points,
                  color: widget.accentColor,
                ),
                size: Size.infinite,
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.gesture_rounded,
                        color: widget.accentColor,
                        size: 24,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Spatial Gesture Pad',
                        style: AppTypography.headlineSmall.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: widget.onClose,
                        icon: const Icon(Icons.close_rounded, color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _lastConfidence != null
                        ? '$_status  ·  ${(_lastConfidence! * 100).round()}% match'
                        : _status,
                    style: AppTypography.bodyMedium.copyWith(
                      color: _lastConfidence != null
                          ? widget.accentColor
                          : Colors.white.withValues(alpha: 0.7),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (widget.bindings.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final b in widget.bindings.take(6))
                          GlassCard(
                            borderRadius: BorderRadius.circular(AppRadius.full),
                            blurIntensity: 10,
                            accentTint: widget.accentColor,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Text(
                              '${b.name} → ${b.label}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.white.withValues(alpha: 0.82),
                              ),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  Text(
                    'Draw anywhere above · Customize & detect conflicts in Pro Studio',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InkTrailPainter extends CustomPainter {
  _InkTrailPainter({required this.points, required this.color});

  final List<Offset> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length - 1; i++) {
      final mid = Offset(
        (points[i].dx + points[i + 1].dx) / 2,
        (points[i].dy + points[i + 1].dy) / 2,
      );
      path.quadraticBezierTo(points[i].dx, points[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(points.last.dx, points.last.dy);

    final glow = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);

    final core = Paint()
      ..color = Colors.white
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    canvas.drawPath(path, glow);
    canvas.drawPath(path, core);

    canvas.drawCircle(
      points.last,
      7,
      Paint()..color = color.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(covariant _InkTrailPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}
