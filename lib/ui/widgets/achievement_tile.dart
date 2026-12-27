import 'package:material_ui/material_ui.dart';

import '../../core/models/game.dart';
import '../../core/theme/novium_theme.dart';
import 'pressable_scale.dart';

class AchievementTile extends StatelessWidget {
  const AchievementTile({
    super.key,
    required this.achievement,
    this.onTap,
    this.onLongPress,
    this.showGameTitle = false,
    this.gameTitle,
  });

  final Achievement achievement;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool showGameTitle;
  final String? gameTitle;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final unlocked = achievement.unlocked;
    final hidden = achievement.hidden && !unlocked;
    final title = hidden ? 'Hidden achievement' : achievement.name;
    final description = hidden
        ? 'Unlock this achievement to reveal the details.'
        : (achievement.description.trim().isEmpty
              ? (unlocked ? 'Unlocked' : 'Locked')
              : achievement.description);
    final rarity = achievement.rarityPercent;
    final rarityColor = rarity == null
        ? palette.textMuted
        : (rarity <= 5
              ? palette.warning
              : (rarity <= 20 ? palette.accent : palette.textMuted));

    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: unlocked
            ? palette.accent.withValues(alpha: 0.075)
            : palette.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: unlocked
              ? palette.accent.withValues(alpha: 0.24)
              : palette.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _AchievementIcon(achievement: achievement, unlocked: unlocked),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.titleSmall?.copyWith(
                          fontSize: 13.5,
                          color: unlocked
                              ? palette.textPrimary
                              : palette.textSecondary,
                        ),
                      ),
                    ),
                    if (achievement.points != null &&
                        achievement.points! > 0) ...[
                      const SizedBox(width: 8),
                      Text(
                        '${achievement.points} pts',
                        style: context.texts.labelSmall?.copyWith(
                          fontSize: 10,
                          letterSpacing: 0.2,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.bodySmall?.copyWith(
                    fontSize: 12,
                    height: 1.35,
                    color: hidden ? palette.textMuted : palette.textSecondary,
                  ),
                ),
                if (showGameTitle &&
                    gameTitle != null &&
                    gameTitle!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        Icons.videogame_asset_rounded,
                        size: 12,
                        color: palette.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          gameTitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.labelSmall?.copyWith(
                            fontSize: 10.5,
                            letterSpacing: 0.1,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (rarity != null)
                      _MetaPill(
                        icon: Icons.local_fire_department_rounded,
                        label: '${rarity.toStringAsFixed(rarity < 1 ? 1 : 0)}%',
                        color: rarityColor,
                      ),
                    if (unlocked)
                      _MetaPill(
                        icon: Icons.check_circle_rounded,
                        label: achievement.unlockedAt == null
                            ? 'Unlocked'
                            : _formatRelativeDate(achievement.unlockedAt!),
                        color: palette.success,
                      )
                    else
                      _MetaPill(
                        icon: Icons.lock_outline_rounded,
                        label: 'Locked',
                        color: palette.textMuted,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _UnlockIndicator(unlocked: unlocked, onTap: onTap),
        ],
      ),
    );

    if (onTap == null && onLongPress == null) return tile;
    return PressableScale(
      onTap: onTap,
      onLongPress: onLongPress,
      scale: 0.985,
      semanticsLabel: '$title, ${unlocked ? 'unlocked' : 'locked'}',
      child: tile,
    );
  }

  String _formatRelativeDate(DateTime date) {
    final local = date.toLocal();
    final now = DateTime.now();
    final difference = now.difference(local);
    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours}h ago';
    if (difference.inDays < 7) return '${difference.inDays}d ago';
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
  }
}

class _AchievementIcon extends StatelessWidget {
  const _AchievementIcon({required this.achievement, required this.unlocked});

  final Achievement achievement;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final iconUrl = achievement.iconUrl?.trim() ?? '';
    final fallback = Icon(
      unlocked ? Icons.emoji_events_rounded : Icons.lock_outline_rounded,
      size: 21,
      color: unlocked ? palette.accent : palette.textMuted,
    );
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: unlocked
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  palette.accent.withValues(alpha: 0.32),
                  palette.accent2.withValues(alpha: 0.14),
                ],
              )
            : null,
        color: unlocked ? null : palette.surfaceHigh.withValues(alpha: 0.8),
        border: Border.all(
          color: unlocked
              ? palette.accent.withValues(alpha: 0.45)
              : palette.border,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: iconUrl.isEmpty
            ? Center(child: fallback)
            : Opacity(
                opacity: unlocked ? 1 : 0.48,
                child: Image.network(
                  iconUrl,
                  fit: BoxFit.cover,
                  cacheWidth: 128,
                  errorBuilder: (_, _, _) => Center(child: fallback),
                ),
              ),
      ),
    );
  }
}

class _UnlockIndicator extends StatelessWidget {
  const _UnlockIndicator({required this.unlocked, this.onTap});

  final bool unlocked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final indicator = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: unlocked ? palette.accentGradient : null,
        color: unlocked ? null : Colors.transparent,
        border: Border.all(
          color: unlocked ? Colors.transparent : palette.borderStrong,
          width: 1.5,
        ),
        boxShadow: unlocked
            ? [
                BoxShadow(
                  color: palette.accent.withValues(alpha: 0.32),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: AnimatedScale(
        scale: unlocked ? 1 : 0.4,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: Icon(
          Icons.check_rounded,
          size: 17,
          color: unlocked ? inkOn(palette.accent) : Colors.transparent,
        ),
      ),
    );
    return indicator;
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}
