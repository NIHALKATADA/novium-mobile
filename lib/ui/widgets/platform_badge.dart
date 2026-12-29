import 'package:material_ui/material_ui.dart';

import '../../core/models/game.dart';
import '../../core/theme/novium_theme.dart';
import '../../core/theme/platform_style.dart';

class PlatformBadge extends StatelessWidget {
  const PlatformBadge({
    super.key,
    required this.platform,
    this.detail,
    this.compact = false,
    this.darkBackground = false,
  });

  final GamePlatform platform;
  final String? detail;
  final bool compact;
  final bool darkBackground;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = platform.color;
    final label = detail != null && detail!.trim().isNotEmpty
        ? '${platform.shortLabel} · ${detail!.trim()}'
        : platform.shortLabel;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: darkBackground
            ? Colors.black.withValues(alpha: 0.65)
            : palette.surfaceHigh,
        borderRadius: BorderRadius.circular(compact ? 6 : 7),
        border: Border.all(
          color: darkBackground
              ? Colors.white.withValues(alpha: 0.14)
              : palette.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            platform.icon,
            size: compact ? 11 : 12.5,
            color: darkBackground ? Colors.white.withValues(alpha: 0.9) : color,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: compact ? 10 : 11,
                fontWeight: FontWeight.w600,
                color: darkBackground ? Colors.white : palette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status, this.compact = false});

  final GameStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    late final Color color;
    switch (status) {
      case GameStatus.playing:
        color = palette.accent;
      case GameStatus.completed:
        color = palette.success;
      case GameStatus.backlog:
        color = palette.textMuted;
      case GameStatus.onHold:
        color = palette.warning;
      case GameStatus.dropped:
        color = palette.danger;
    }
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2.5 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status == GameStatus.completed)
            Icon(
              Icons.check_rounded,
              size: compact ? 11 : 12.5,
              color: color,
            )
          else
            Container(
              width: compact ? 5 : 5.5,
              height: compact ? 5 : 5.5,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(
              fontFamily: 'Inter',
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: compact ? 10 : 11,
            ),
          ),
        ],
      ),
    );
  }
}
