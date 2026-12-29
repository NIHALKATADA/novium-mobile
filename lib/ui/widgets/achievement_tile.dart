import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/models/game.dart';
import '../../core/services/media_cache_service.dart';
import '../../core/theme/novium_theme.dart';
import '../../core/utils/json_utils.dart';
import 'game_cover.dart';
import 'local_file_image.dart';
import 'pressable_scale.dart';

class AchievementTile extends StatelessWidget {
  const AchievementTile({
    super.key,
    required this.achievement,
    this.onTap,
    this.onLongPress,
    this.showGameTitle = false,
    this.gameTitle,
    this.revealHidden = false,
  });

  final Achievement achievement;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool showGameTitle;
  final String? gameTitle;
  final bool revealHidden;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final unlocked = achievement.unlocked;
    final hidden = achievement.hidden && !unlocked && !revealHidden;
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

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final tile = AnimatedContainer(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: unlocked
            ? Color.lerp(palette.surface, palette.accent, 0.06)
            : palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: unlocked
              ? palette.accent.withValues(alpha: 0.28)
              : palette.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _AchievementIcon(achievement: achievement, unlocked: unlocked),
          const SizedBox(width: 11),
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
                          fontSize: 13,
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
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.bodySmall?.copyWith(
                    fontSize: 11.5,
                    height: 1.35,
                    color: hidden ? palette.textMuted : palette.textSecondary,
                  ),
                ),
                if (showGameTitle &&
                    gameTitle != null &&
                    gameTitle!.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    gameTitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: palette.textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (achievement.hidden && !unlocked && revealHidden)
                      _MetaPill(
                        icon: Icons.visibility_outlined,
                        label: 'Hidden',
                        color: palette.textSecondary,
                      ),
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
          _UnlockIndicator(unlocked: unlocked),
        ],
      ),
    );

    if (onTap == null && onLongPress == null) return tile;
    return PressableScale(
      onTap: onTap,
      onLongPress: onLongPress,
      scale: 0.988,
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
    final iconUrl = safeCoverImageRef(achievement.iconUrl) ?? '';
    final fallback = Icon(
      unlocked ? Icons.emoji_events_rounded : Icons.lock_outline_rounded,
      size: 19,
      color: unlocked ? palette.accent : palette.textMuted,
    );
    Widget imageWidget;
    if (iconUrl.isEmpty) {
      imageWidget = Center(child: fallback);
    } else if (iconUrl.startsWith(MediaCacheService.schemePrefix)) {
      final path = MediaCacheService.instance.resolveMediaFilePath(iconUrl);
      final fileImg = path == null
          ? null
          : buildLocalFileImage(
              path: path,
              fit: BoxFit.cover,
              cacheWidth: 96,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => Center(child: fallback),
            );
      imageWidget = fileImg == null
          ? Center(child: fallback)
          : Opacity(opacity: unlocked ? 1 : 0.45, child: fileImg);
    } else if (iconUrl.startsWith('data:image/')) {
      final bytes = decodeDataUriBytes(iconUrl);
      imageWidget = bytes == null
          ? Center(child: fallback)
          : Opacity(
              opacity: unlocked ? 1 : 0.45,
              child: Image.memory(
                bytes,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                cacheWidth: 96,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => Center(child: fallback),
              ),
            );
    } else {
      final cachedPath = MediaCacheService.instance.resolveCachedNetworkPath(
        iconUrl,
      );
      final cachedImg = cachedPath == null
          ? null
          : buildLocalFileImage(
              path: cachedPath,
              fit: BoxFit.cover,
              cacheWidth: 128,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => Center(child: fallback),
            );
      if (cachedImg != null) {
        imageWidget = Opacity(opacity: unlocked ? 1 : 0.45, child: cachedImg);
      } else {
        if (MediaCacheService.instance.isSupported) {
          unawaited(
            MediaCacheService.instance.fetchAndCacheNetworkImage(iconUrl),
          );
        }
        imageWidget = Opacity(
          opacity: unlocked ? 1 : 0.45,
          child: Image.network(
            iconUrl,
            fit: BoxFit.cover,
            cacheWidth: 128,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => Center(child: fallback),
          ),
        );
      }
    }
    return Container(
      width: 40,
      height: 40,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: unlocked
            ? palette.accent.withValues(alpha: 0.14)
            : palette.surfaceHigh,
        border: Border.all(
          color: unlocked
              ? palette.accent.withValues(alpha: 0.35)
              : palette.border,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: imageWidget,
      ),
    );
  }
}

class _UnlockIndicator extends StatelessWidget {
  const _UnlockIndicator({required this.unlocked});

  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedContainer(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: unlocked ? palette.accent : Colors.transparent,
        border: Border.all(
          color: unlocked ? palette.accent : palette.borderStrong,
          width: 1.5,
        ),
      ),
      child: Icon(
        Icons.check_rounded,
        size: 15,
        color: unlocked ? inkOn(palette.accent) : Colors.transparent,
      ),
    );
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
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10.5, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
