import 'package:material_ui/material_ui.dart';

import '../../core/theme/novium_theme.dart';
import 'gradient_button.dart';

Future<T?> showNoviumSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.68),
    builder: (sheetContext) {
      return Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Builder(builder: builder),
        ),
      );
    },
  );
}

class NoviumSheet extends StatelessWidget {
  const NoviumSheet({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.footer,
    this.heightFactor = 0.9,
    this.showClose = true,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? footer;
  final double heightFactor;
  final bool showClose;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final media = MediaQuery.of(context);
    final height = (media.size.height - media.viewInsets.bottom) * heightFactor;
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        height: height.clamp(260.0, media.size.height * 0.94),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(
            color: palette.borderStrong.withValues(alpha: 0.65),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: 40,
              offset: const Offset(0, -10),
            ),
          ],
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 14, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: context.texts.headlineSmall),
                        if (subtitle != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            subtitle!,
                            style: context.texts.bodySmall?.copyWith(
                              color: palette.textMuted,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (showClose)
                    CircleIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Close',
                      onTap: () => Navigator.of(context).maybePop(),
                      size: 38,
                      iconSize: 18,
                    ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 20),
                physics: const BouncingScrollPhysics(),
                child: child,
              ),
            ),
            if (footer != null)
              Container(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
                decoration: BoxDecoration(
                  color: palette.surface,
                  border: Border(top: BorderSide(color: palette.border)),
                ),
                child: SafeArea(top: false, child: footer!),
              ),
          ],
        ),
      ),
    );
  }
}

/// Inline validation error shown inside a sheet near the field it belongs to.
class SheetErrorText extends StatelessWidget {
  const SheetErrorText(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null || message!.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, size: 15, color: palette.danger),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                message!,
                style: context.texts.bodySmall?.copyWith(
                  color: palette.danger,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SheetLabel extends StatelessWidget {
  const SheetLabel(this.text, {super.key, this.top = 16});
  final String text;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 8),
      child: Text(
        text,
        style: context.texts.labelMedium?.copyWith(
          color: context.palette.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
