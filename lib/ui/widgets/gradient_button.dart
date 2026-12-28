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
    late final Color background;
    late final Border? border;

    switch (variant) {
      case NoviumButtonVariant.primary:
        foreground = inkOn(palette.accent);
        background = palette.accent;
        border = null;
      case NoviumButtonVariant.secondary:
        foreground = palette.textPrimary;
        background = palette.surfaceHigh;
        border = Border.all(color: palette.borderStrong);
      case NoviumButtonVariant.ghost:
        foreground = palette.textSecondary;
        background = Colors.transparent;
        border = Border.all(color: palette.border);
      case NoviumButtonVariant.danger:
        foreground = palette.danger;
        background = palette.danger.withValues(alpha: 0.12);
        border = Border.all(color: palette.danger.withValues(alpha: 0.35));
    }

    final content = Container(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 13 : 16,
        vertical: compact ? 8 : 11,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(compact ? 9 : 10),
        border: border,
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading)
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(foreground),
              ),
            )
          else if (icon != null)
            Icon(icon, size: compact ? 15 : 17, color: foreground),
          if (loading || icon != null) const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                color: foreground,
                fontWeight: FontWeight.w600,
                fontSize: compact ? 12.5 : 13.5,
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
    if (!enabled) {
      return Semantics(
        button: true,
        enabled: false,
        label: loading ? '$label, loading' : label,
        excludeSemantics: true,
        child: wrapped,
      );
    }
    return PressableScale(
      onTap: onPressed,
      scale: 0.975,
      borderRadius: BorderRadius.circular(compact ? 9 : 10),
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
    this.size = 38,
    this.iconSize = 18,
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
                ? palette.accent.withValues(alpha: 0.16)
                : palette.surfaceHigh),
        borderRadius: BorderRadius.circular(10),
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
    final target = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      child: Center(widthFactor: 1, heightFactor: 1, child: button),
    );
    final tappable = onTap == null
        ? target
        : PressableScale(
            onTap: onTap,
            scale: 0.92,
            borderRadius: BorderRadius.circular(10),
            semanticsLabel: tooltip,
            child: target,
          );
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
    return Text(
      text,
      maxLines: maxLines,
      overflow: overflow,
      style: (style ??
              context.texts.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ))
          ?.copyWith(color: colors?.first ?? palette.textPrimary),
    );
  }
}
