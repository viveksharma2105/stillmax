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
    final isLight = Theme.of(context).brightness == Brightness.light;
    final effectiveBorderRadius =
        borderRadius ?? BorderRadius.circular(AppRadius.lg);
    final effectiveBackgroundColor =
        backgroundColor ??
        (isLight
            ? Colors.white.withValues(alpha: 0.72)
            : AppColors.glassDark);
    final effectiveBorderColor =
        borderColor ??
        (isLight
            ? Colors.black.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.14));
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
                  (tint ?? (isLight ? Colors.white : Colors.white)).withValues(
                    alpha: isLight ? 0.12 : 0.09,
                  ),
                  effectiveBackgroundColor,
                ),
                effectiveBackgroundColor,
                Color.alphaBlend(
                  (isLight ? Colors.black : Colors.white).withValues(
                    alpha: isLight ? 0.02 : 0.02,
                  ),
                  effectiveBackgroundColor,
                ),
              ],
              stops: const [0.0, 0.48, 1.0],
            )
          : null,
      color: enableSpecularRim ? null : effectiveBackgroundColor,
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isLight ? 0.08 : 0.28),
          blurRadius: isLight ? 20 : 24,
          offset: Offset(0, isLight ? 6 : 10),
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
/// wallpaper is set. Renders 3 soft radial orbs once inside a RepaintBoundary
/// and drifts them on the compositor via Transform.translate — zero per-frame
/// shader/canvas repaints and automatically pauses when backgrounded.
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
      duration: const Duration(seconds: 26),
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
    final baseBg = Theme.of(context).scaffoldBackgroundColor;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final effectiveOpacity = widget.opacity * (isLight ? 0.55 : 1.0);
    if (effectiveOpacity <= 0.01) {
      return ColoredBox(color: baseBg);
    }

    return RepaintBoundary(
      child: IgnorePointer(
        child: ColoredBox(
          color: widget.opacity >= 0.99 ? baseBg : Colors.transparent,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final phase = _controller.value * 2 * math.pi;
              return Transform.translate(
                offset: Offset(
                  26.0 * math.sin(phase),
                  18.0 * math.cos(phase * 0.8),
                ),
                child: child,
              );
            },
            // Static cached layer — painted ONCE, transformed purely on GPU!
            child: RepaintBoundary(
              child: Transform.scale(
                scale: 1.18,
                child: CustomPaint(
                  painter: _AuroraPainter(
                    primary: widget.primary,
                    secondary: widget.secondary,
                    opacity: effectiveOpacity,
                  ),
                  size: Size.infinite,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter({
    required this.primary,
    required this.secondary,
    required this.opacity,
  });

  final Color primary;
  final Color secondary;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final longest = math.max(size.width, size.height);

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

    drawOrb(
      Offset(size.width * 0.24, size.height * 0.20),
      longest * 0.48,
      primary,
      0.24,
    );
    drawOrb(
      Offset(size.width * 0.82, size.height * 0.56),
      longest * 0.44,
      secondary,
      0.17,
    );
    drawOrb(
      Offset(size.width * 0.42, size.height * 0.88),
      longest * 0.36,
      primary,
      0.12,
    );
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.opacity != opacity;
}
