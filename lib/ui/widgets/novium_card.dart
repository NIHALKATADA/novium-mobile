import 'package:material_ui/material_ui.dart';

import '../../core/theme/novium_theme.dart';
import 'pressable_scale.dart';

class NoviumCard extends StatelessWidget {
  const NoviumCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin,
    this.onTap,
    this.onLongPress,
    this.borderRadius = 24,
    this.backgroundColor,
    this.gradient,
    this.borderColor,
    this.glowColor,
    this.elevated = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double borderRadius;
  final Color? backgroundColor;
  final Gradient? gradient;
  final Color? borderColor;
  final Color? glowColor;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = BorderRadius.circular(borderRadius);
    final container = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? (backgroundColor ?? palette.surface) : null,
        gradient:
            gradient ??
            LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                palette.surface,
                Color.lerp(palette.surface, palette.bg, 0.35)!,
              ],
            ),
        borderRadius: radius,
        border: Border.all(color: borderColor ?? palette.border),
        boxShadow: [
          if (elevated || glowColor != null)
            BoxShadow(
              color: (glowColor ?? Colors.black).withValues(
                alpha: glowColor != null ? 0.22 : 0.3,
              ),
              blurRadius: glowColor != null ? 28 : 24,
              offset: const Offset(0, 12),
            ),
        ],
      ),
      child: child,
    );
    if (onTap == null && onLongPress == null) return container;
    return PressableScale(
      onTap: onTap,
      onLongPress: onLongPress,
      scale: 0.985,
      borderRadius: radius,
      child: container,
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(4, 0, 4, 12),
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.texts.titleLarge?.copyWith(fontSize: 17),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    style: context.texts.bodySmall?.copyWith(
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
