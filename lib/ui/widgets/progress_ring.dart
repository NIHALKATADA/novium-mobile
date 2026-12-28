import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/novium_theme.dart';

class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    this.size = 104,
    this.strokeWidth = 9,
    this.child,
    this.colors,
    this.trackColor,
    this.animate = true,
  });

  final double value;
  final double size;
  final double strokeWidth;
  final Widget? child;
  final List<Color>? colors;
  final Color? trackColor;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final clamped = value.clamp(0.0, 1.0);
    final ringColors = colors ?? [palette.accent, palette.accent2];
    final track = trackColor ?? Colors.white.withValues(alpha: 0.08);

    Widget builder(double animatedValue) {
      return SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _ProgressRingPainter(
            value: animatedValue,
            strokeWidth: strokeWidth,
            trackColor: track,
            colors: ringColors,
          ),
          child: Center(child: child),
        ),
      );
    }

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!animate || reduceMotion) return builder(clamped.toDouble());
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: clamped.toDouble()),
      duration: const Duration(milliseconds: 220),
      curve: const Cubic(0.22, 1, 0.36, 1),
      builder: (context, animatedValue, _) => builder(animatedValue),
    );
  }
}

class _ProgressRingPainter extends CustomPainter {
  _ProgressRingPainter({
    required this.value,
    required this.strokeWidth,
    required this.trackColor,
    required this.colors,
  });

  final double value;
  final double strokeWidth;
  final Color trackColor;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = trackColor;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2, false, trackPaint);

    if (value <= 0) return;
    final progressPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: colors,
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect);
    final sweep = math.pi * 2 * value.clamp(0.0, 1.0);
    canvas.drawArc(rect, -math.pi / 2, sweep, false, progressPaint);
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.colors != colors;
  }
}
