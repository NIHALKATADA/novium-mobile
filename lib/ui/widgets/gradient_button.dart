import 'package:material_ui/material_ui.dart';

import '../../core/theme/novium_theme.dart';
import 'pressable_scale.dart';

enum NoviumButtonVariant { primary, secondary, ghost, danger }

class NoviumButton extends StatelessWidget {
  const NoviumButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.loading = false,
    this.expand = false,
    this.variant = NoviumButtonVariant.primary,
    this.compact = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool loading;
  final bool expand;
  final NoviumButtonVariant variant;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onPressed != null && !loading;

    late final Color foreground;
    late final Gradient? gradient;
    late final Color background;
    late final Border? border;

    switch (variant) {
      case NoviumButtonVariant.primary:
        foreground = inkOn(palette.accent);
        gradient = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            palette.accent,
            Color.lerp(palette.accent, palette.accent2, 0.55)!,
          ],
        );
        background = palette.accent;
        border = null;
      case NoviumButtonVariant.secondary:
        foreground = palette.textPrimary;
        gradient = null;
        background = palette.surfaceHigh.withValues(alpha: 0.85);
        border = Border.all(color: palette.borderStrong);
      case NoviumButtonVariant.ghost:
        foreground = palette.accent;
        gradient = null;
        background = Colors.transparent;
        border = null;
      case NoviumButtonVariant.danger:
        foreground = palette.danger;
        gradient = null;
        background = palette.danger.withValues(alpha: 0.12);
        border = Border.all(color: palette.danger.withValues(alpha: 0.35));
    }

    final content = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 14 : 18,
        vertical: compact ? 9 : 13,
      ),
      decoration: BoxDecoration(
        gradient: gradient,
        color: gradient == null ? background : null,
        borderRadius: BorderRadius.circular(compact ? 14 : 16),
        border: border,
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading)
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                valueColor: AlwaysStoppedAnimation<Color>(foreground),
              ),
            )
          else if (icon != null)
            Icon(icon, size: compact ? 16 : 18, color: foreground),
          if (loading || icon != null) const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontWeight: FontWeight.w700,
                fontSize: compact ? 12.5 : 14,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ],
      ),
    );

    final wrapped = Opacity(
      opacity: enabled || loading ? 1 : 0.45,
      child: content,
    );
    if (!enabled) return wrapped;
    return PressableScale(
      onTap: onPressed,
      scale: 0.97,
      semanticsLabel: label,
      child: wrapped,
    );
  }
}

class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.size = 42,
    this.iconSize = 20,
    this.active = false,
    this.background,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;
  final double iconSize;
  final bool active;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final button = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color:
            background ??
            (active
                ? palette.accent.withValues(alpha: 0.2)
                : palette.surfaceHigh.withValues(alpha: 0.8)),
        shape: BoxShape.circle,
        border: Border.all(
          color: active
              ? palette.accent.withValues(alpha: 0.45)
              : palette.border,
        ),
      ),
      child: Icon(
        icon,
        size: iconSize,
        color: active ? palette.accent : palette.textSecondary,
      ),
    );
    final tappable = onTap == null
        ? button
        : PressableScale(onTap: onTap, scale: 0.9, child: button);
    if (tooltip == null) return tappable;
    return Tooltip(message: tooltip!, child: tappable);
  }
}

class GradientText extends StatelessWidget {
  const GradientText(
    this.text, {
    super.key,
    this.style,
    this.colors,
    this.begin = Alignment.topLeft,
    this.end = Alignment.bottomRight,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle? style;
  final List<Color>? colors;
  final Alignment begin;
  final Alignment end;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: begin,
        end: end,
        colors: colors ?? [palette.accent, palette.accent2],
      ).createShader(Rect.fromLTWH(0, 0, bounds.width, bounds.height)),
      child: Text(
        text,
        maxLines: maxLines,
        overflow: overflow,
        style:
            style ??
            context.texts.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
      ),
    );
  }
}
