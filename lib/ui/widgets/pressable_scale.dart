import 'package:material_ui/material_ui.dart';

import '../../core/theme/novium_theme.dart';

class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.borderRadius,
    this.semanticsLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final BorderRadius? borderRadius;
  final String? semanticsLabel;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;
  bool _focused = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  void _setFocused(bool value) {
    if (_focused == value) return;
    setState(() => _focused = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final palette = context.palette;
    Widget child = AnimatedScale(
      scale: _pressed && enabled ? widget.scale : 1.0,
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 130),
      curve: Curves.easeOutCubic,
      child: widget.child,
    );
    if (!enabled) return child;

    child = FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowFocusHighlight: _setFocused,
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedContainer(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 120),
          foregroundDecoration: _focused
              ? BoxDecoration(
                  borderRadius:
                      widget.borderRadius ?? BorderRadius.circular(12),
                  border: Border.all(color: palette.accent, width: 2),
                )
              : null,
          child: child,
        ),
      ),
    );

    return Semantics(
      button: true,
      label: widget.semanticsLabel,
      onTap: widget.semanticsLabel != null ? widget.onTap : null,
      onLongPress: widget.semanticsLabel != null ? widget.onLongPress : null,
      excludeSemantics: widget.semanticsLabel != null,
      child: child,
    );
  }
}
