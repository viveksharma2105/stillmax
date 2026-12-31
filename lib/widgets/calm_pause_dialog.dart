import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'glass_card.dart';

/// Adaptive Impulse Friction overlay: a calm 3-second breathing pause when
/// the user opens a flagged app repeatedly inside a short burst window.
Future<bool> showCalmPauseDialog(
  BuildContext context, {
  required String appName,
  required int opensInWindow,
  required int windowMinutes,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    builder: (_) => _CalmPauseDialog(
      appName: appName,
      opensInWindow: opensInWindow,
      windowMinutes: windowMinutes,
    ),
  );
  return result == true;
}

class _CalmPauseDialog extends StatefulWidget {
  const _CalmPauseDialog({
    required this.appName,
    required this.opensInWindow,
    required this.windowMinutes,
  });

  final String appName;
  final int opensInWindow;
  final int windowMinutes;

  @override
  State<_CalmPauseDialog> createState() => _CalmPauseDialogState();
}

class _CalmPauseDialogState extends State<_CalmPauseDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _tickTimer;
  int _secondsLeft = 3;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..forward();

    _tickTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _secondsLeft = (_secondsLeft - 1).clamp(0, 3);
      });
      if (_secondsLeft == 0) {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _secondsLeft == 0;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Material(
          color: Colors.transparent,
          child: GlassCard(
            padding: const EdgeInsets.all(24),
            borderRadius: BorderRadius.circular(AppRadius.xl),
            accentTint: AppColors.secondary,
            backgroundColor: AppColors.surfaceContainerLowest.withValues(
              alpha: 0.9,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final size = 78.0 + 18.0 * _controller.value;
                    return Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            AppColors.secondary.withValues(alpha: 0.35),
                            AppColors.primary.withValues(alpha: 0.10),
                          ],
                        ),
                        border: Border.all(
                          color: AppColors.secondary.withValues(alpha: 0.5),
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        ready ? '✓' : '$_secondsLeft',
                        style: AppTypography.headlineLarge.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 18),
                Text(
                  'Take a breath',
                  style: AppTypography.headlineSmall.copyWith(
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${widget.appName} · open #${widget.opensInWindow} in ${widget.windowMinutes} min',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: ready
                            ? () => Navigator.of(context).pop(true)
                            : null,
                        child: Text(ready ? 'Open anyway' : 'Wait…'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Stay focused'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
