import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Multi-layer Liquid Glass card with specular rim lighting, optional
/// reduced-blur mode for low-power devices, and Nocturnal OS tokens.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius,
    this.blurIntensity = 20.0,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = 1.0,
    this.accentTint,
    this.enableSpecularRim = true,
    this.reducedBlur = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final double blurIntensity;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderWidth;
  final Color? accentTint;
  final bool enableSpecularRim;
  final bool reducedBlur;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final effectiveBorderRadius =
        borderRadius ?? BorderRadius.circular(AppRadius.lg);
    final effectiveBackgroundColor =
        backgroundColor ?? AppColors.glassDark; // rgba(19,19,24,0.7)
    final effectiveBorderColor =
        borderColor ?? Colors.white.withValues(alpha: 0.14);
    final sigma = reducedBlur ? 0.0 : blurIntensity;

    final tint = accentTint;
    final boxDecoration = BoxDecoration(
      borderRadius: effectiveBorderRadius,
      border: Border.all(color: effectiveBorderColor, width: borderWidth),
      gradient: enableSpecularRim
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(
                  (tint ?? Colors.white).withValues(alpha: 0.09),
                  effectiveBackgroundColor,
                ),
                effectiveBackgroundColor,
                Color.alphaBlend(
                  Colors.white.withValues(alpha: 0.02),
                  effectiveBackgroundColor,
                ),
              ],
              stops: const [0.0, 0.48, 1.0],
            )
          : null,
      color: enableSpecularRim ? null : effectiveBackgroundColor,
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.28),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ],
    );

    Widget surface = Container(
      padding: padding,
      decoration: boxDecoration,
      child: child,
    );

    if (sigma > 0.1) {
      surface = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: surface,
      );
    }

    Widget content = ClipRRect(
      borderRadius: effectiveBorderRadius,
      child: surface,
    );

    if (onTap != null) {
      content = Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: effectiveBorderRadius,
          splashColor: (tint ?? AppColors.primary).withValues(alpha: 0.14),
          highlightColor: (tint ?? AppColors.primary).withValues(alpha: 0.08),
          child: content,
        ),
      );
    }

    return content;
  }
}

/// Lighter liquid-glass variant for pills, chips, and floating controls.
class GlassCardLight extends StatelessWidget {
  const GlassCardLight({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius,
    this.accentTint,
    this.reducedBlur = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final Color? accentTint;
  final bool reducedBlur;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: padding,
      borderRadius: borderRadius ?? BorderRadius.circular(AppRadius.md),
      blurIntensity: 12.0,
      backgroundColor: AppColors.glassLight,
      accentTint: accentTint,
      reducedBlur: reducedBlur,
      borderColor: (accentTint ?? Colors.white).withValues(alpha: 0.12),
      onTap: onTap,
      child: child,
    );
  }
}

/// Animated glass card with tactile press scale & dynamic frost depth.
class AnimatedGlassCard extends StatefulWidget {
  const AnimatedGlassCard({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius,
    this.accentTint,
    this.reducedBlur = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final Color? accentTint;
  final bool reducedBlur;
  final VoidCallback? onTap;

  @override
  State<AnimatedGlassCard> createState() => _AnimatedGlassCardState();
}

class _AnimatedGlassCardState extends State<AnimatedGlassCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _blurAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.975,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _blurAnimation = Tween<double>(
      begin: 18.0,
      end: 24.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) {
        _controller.reverse();
        widget.onTap?.call();
      },
      onTapCancel: () => _controller.reverse(),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Transform.scale(
            scale: _scaleAnimation.value,
            child: GlassCard(
              padding: widget.padding,
              borderRadius: widget.borderRadius,
              blurIntensity: _blurAnimation.value,
              accentTint: widget.accentTint,
              reducedBlur: widget.reducedBlur,
              child: widget.child,
            ),
          );
        },
      ),
    );
  }
}

/// GPU-light ambient aurora backdrop for OLED elegance when no custom
/// wallpaper is set (or layered softly beneath transparent glass surfaces).
/// Automatically pauses ticks when the app leaves the foreground.
class LiquidAuroraBackground extends StatefulWidget {
  const LiquidAuroraBackground({
    super.key,
    required this.primary,
    required this.secondary,
    this.opacity = 1.0,
  });

  final Color primary;
  final Color secondary;
  final double opacity;

  @override
  State<LiquidAuroraBackground> createState() => _LiquidAuroraBackgroundState();
}

class _LiquidAuroraBackgroundState extends State<LiquidAuroraBackground>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return CustomPaint(
              painter: _AuroraPainter(
                phase: _controller.value * 2 * math.pi,
                primary: widget.primary,
                secondary: widget.secondary,
                opacity: widget.opacity,
              ),
              size: Size.infinite,
            );
          },
        ),
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter({
    required this.phase,
    required this.primary,
    required this.secondary,
    required this.opacity,
  });

  final double phase;
  final Color primary;
  final Color secondary;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final baseRect = Offset.zero & size;
    if (opacity >= 0.99) {
      canvas.drawRect(
        baseRect,
        Paint()..color = AppColors.surfaceContainerLowest,
      );
    }

    final orb1Center = Offset(
      size.width * (0.22 + 0.14 * math.sin(phase)),
      size.height * (0.18 + 0.08 * math.cos(phase * 0.8)),
    );
    final orb2Center = Offset(
      size.width * (0.82 - 0.16 * math.cos(phase * 0.9)),
      size.height * (0.58 + 0.10 * math.sin(phase * 1.1)),
    );
    final orb3Center = Offset(
      size.width * (0.45 + 0.18 * math.sin(phase * 0.6 + 1.8)),
      size.height * (0.88 - 0.06 * math.cos(phase)),
    );

    void drawOrb(Offset center, double radius, Color color, double alpha) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha * opacity),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    final longest = math.max(size.width, size.height);
    drawOrb(orb1Center, longest * 0.48, primary, 0.24);
    drawOrb(orb2Center, longest * 0.44, secondary, 0.17);
    drawOrb(orb3Center, longest * 0.36, primary, 0.12);
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.opacity != opacity;
}
