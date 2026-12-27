import 'package:material_ui/material_ui.dart';

import '../../core/models/game.dart';
import '../../core/theme/novium_theme.dart';
import '../../core/theme/platform_style.dart';
import 'game_cover.dart';
import 'novium_card.dart';
import 'platform_badge.dart';
import 'pressable_scale.dart';

String formatPlaytime(int minutes) {
  if (minutes <= 0) return 'Not played';
  if (minutes < 60) return '${minutes}m';
  final hours = minutes / 60.0;
  if (hours >= 100) return '${hours.round()}h';
  return '${hours.toStringAsFixed(hours >= 10 ? 0 : 1)}h';
}

class GameProgressBar extends StatelessWidget {
  const GameProgressBar({
    super.key,
    required this.value,
    this.height = 5,
    this.colors,
  });

  final double value;
  final double height;
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final clamped = value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: Colors.white.withValues(alpha: 0.07)),
            Align(
              alignment: Alignment.centerLeft,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: clamped),
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) {
                  return FractionallySizedBox(
                    widthFactor: value,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: colors ?? [palette.accent, palette.accent2],
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GameGridCard extends StatelessWidget {
  const GameGridCard({
    super.key,
    required this.game,
    required this.onTap,
    this.heroTag,
  });

  final Game game;
  final VoidCallback onTap;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget cover = GameCover(game: game);
    if (heroTag != null) {
      cover = Hero(tag: heroTag!, child: cover);
    }
    return PressableScale(
      onTap: onTap,
      scale: 0.968,
      semanticsLabel:
          '${game.title}, ${game.completionPercent} percent complete',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                cover,
                Positioned(
                  left: 8,
                  top: 8,
                  child: PlatformBadge(
                    platform: game.platform,
                    compact: true,
                    darkBackground: true,
                  ),
                ),
                if (game.status == GameStatus.playing)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: palette.success.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: 14,
                        color: palette.success,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          SizedBox(
            height: 35,
            child: Text(
              game.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.texts.titleSmall?.copyWith(
                fontSize: 13.5,
                height: 1.25,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: Text(
                  formatPlaytime(game.playtimeMinutes),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.bodySmall?.copyWith(
                    fontSize: 11,
                    color: palette.textMuted,
                  ),
                ),
              ),
              Text(
                game.hasAchievements
                    ? '${game.completionPercent}%'
                    : game.status.label,
                style: context.texts.labelSmall?.copyWith(
                  fontSize: 10.5,
                  letterSpacing: 0.1,
                  color: game.hasAchievements
                      ? palette.accent
                      : palette.textMuted,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          GameProgressBar(
            value: game.completionRatio,
            colors: game.status == GameStatus.completed
                ? [palette.success, palette.accent2]
                : null,
          ),
        ],
      ),
    );
  }
}

class GameShelfCard extends StatelessWidget {
  const GameShelfCard({
    super.key,
    required this.game,
    required this.onTap,
    this.width = 148,
  });

  final Game game;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return PressableScale(
      onTap: onTap,
      scale: 0.97,
      semanticsLabel: game.title,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 3 / 4,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GameCover(game: game, borderRadius: 18),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: PlatformBadge(
                      platform: game.platform,
                      compact: true,
                      darkBackground: true,
                    ),
                  ),
                  if (game.isPerfect)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.verified_rounded,
                          size: 15,
                          color: palette.warning,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 9),
            Text(
              game.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.titleSmall?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${game.completionPercent}% · ${formatPlaytime(game.playtimeMinutes)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall?.copyWith(
                      fontSize: 11,
                      color: palette.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            GameProgressBar(value: game.completionRatio, height: 4),
          ],
        ),
      ),
    );
  }
}

class GameListTile extends StatelessWidget {
  const GameListTile({super.key, required this.game, required this.onTap});

  final Game game;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NoviumCard(
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      borderRadius: 20,
      child: Row(
        children: [
          SizedBox(
            width: 56,
            height: 74,
            child: GameCover(
              game: game,
              borderRadius: 12,
              showPlatformGlow: false,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        game.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (game.hasAchievements)
                      Text(
                        '${game.completionPercent}%',
                        style: context.texts.labelMedium?.copyWith(
                          color: game.isPerfect
                              ? palette.success
                              : palette.accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(
                      game.platform.icon,
                      size: 12,
                      color: game.platform.color,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      game.platform.shortLabel,
                      style: context.texts.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(status: game.status, compact: true),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        formatPlaytime(game.playtimeMinutes),
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.bodySmall?.copyWith(
                          fontSize: 11.5,
                          color: palette.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                GameProgressBar(value: game.completionRatio, height: 4),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded, color: palette.textMuted, size: 20),
        ],
      ),
    );
  }
}
