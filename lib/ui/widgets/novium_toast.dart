import 'package:material_ui/material_ui.dart';

import '../../core/theme/novium_theme.dart';

void showNoviumToast(
  BuildContext context,
  String message, {
  bool error = false,
  bool success = false,
  IconData? icon,
}) {
  final palette = context.palette;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  final resolvedIcon =
      icon ??
      (error
          ? Icons.error_outline_rounded
          : (success
                ? Icons.check_circle_outline_rounded
                : Icons.info_outline_rounded));
  final accent = error
      ? palette.danger
      : (success ? palette.success : palette.accent);
  messenger.showSnackBar(
    SnackBar(
      duration: Duration(milliseconds: error ? 4200 : 3000),
      content: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(resolvedIcon, size: 17, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: context.texts.bodyMedium?.copyWith(
                color: palette.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
