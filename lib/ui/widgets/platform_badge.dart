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
    final color = platform.color;
    final label = detail != null && detail!.trim().isNotEmpty
        ? '${platform.shortLabel} · ${detail!.trim()}'
        : platform.shortLabel;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 3.5 : 5,
      ),
      decoration: BoxDecoration(
        color: darkBackground
            ? Colors.black.withValues(alpha: 0.45)
            : color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(compact ? 8 : 10),
        border: Border.all(
          color: darkBackground
              ? Colors.white.withValues(alpha: 0.14)
              : color.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            platform.icon,
            size: compact ? 11 : 13,
            color: darkBackground ? Colors.white : color,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 10 : 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
                color: darkBackground ? Colors.white : color,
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
        color = palette.success;
      case GameStatus.completed:
        color = palette.accent2;
      case GameStatus.backlog:
        color = palette.textMuted;
      case GameStatus.onHold:
        color = palette.warning;
      case GameStatus.dropped:
        color = palette.danger;
    }
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 5 : 6,
            height: compact ? 5 : 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            status.label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: compact ? 10 : 11,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}
