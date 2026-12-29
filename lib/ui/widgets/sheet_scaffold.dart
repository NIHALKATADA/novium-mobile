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
    this.pinnedHeader,
    this.footer,
    this.heightFactor = 0.9,
    this.showClose = true,
    this.scrollableBody = true,
  });

  final String title;
  final String? subtitle;
  final Widget? pinnedHeader;
  final Widget child;
  final Widget? footer;
  final double heightFactor;
  final bool showClose;
  final bool scrollableBody;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final media = MediaQuery.of(context);
    final height = (media.size.height - media.viewInsets.bottom) * heightFactor;
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        height: height.clamp(260.0, media.size.height * 0.94),
        // Top-only 1px curved rim highlight without side/bottom screen borders.
        padding: const EdgeInsets.only(top: 1),
        decoration: BoxDecoration(
          color: palette.borderStrong.withValues(alpha: 0.75),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.6),
              blurRadius: 32,
              offset: const Offset(0, -8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(23)),
          child: Material(
            color: palette.bgAccent,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 12, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: context.texts.headlineSmall),
                            if (subtitle != null) ...[
                              const SizedBox(height: 3),
                              Text(
                                subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.texts.bodySmall?.copyWith(
                                  color: palette.textMuted,
                                  height: 1.3,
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
                          size: 36,
                          iconSize: 18,
                        ),
                    ],
                  ),
                ),
                if (pinnedHeader != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: pinnedHeader!,
                  ),
                Divider(color: palette.border, height: 1),
                Expanded(
                  child: scrollableBody
                      ? SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            18,
                            14,
                            18,
                            footer == null
                                ? media.padding.bottom + 20
                                : 20,
                          ),
                          physics: const BouncingScrollPhysics(),
                          child: child,
                        )
                      : child,
                ),
                if (footer != null)
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                    decoration: BoxDecoration(
                      color: palette.bgAccent,
                      border: Border(top: BorderSide(color: palette.border)),
                    ),
                    child: SafeArea(top: false, child: footer!),
                  ),
              ],
            ),
          ),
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
