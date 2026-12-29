import 'package:material_ui/material_ui.dart';

import '../../core/models/game.dart';
import '../../core/theme/novium_theme.dart';
import '../../core/theme/platform_style.dart';
import 'game_cover.dart';
import 'novium_card.dart';
import 'platform_badge.dart';
import 'pressable_scale.dart';

String formatPlaytime(int minutes, {bool compact = false}) {
  if (minutes <= 0) return 'Not played';
  if (minutes < 60) return '${minutes}m';
  final whole = minutes ~/ 60;
  final rem = minutes % 60;
  if (compact && whole >= 100) {
    return '${(minutes / 60.0).round()}h';
  }
  return rem == 0 ? '${whole}h' : '${whole}h ${rem}m';
}

String formatGameMeta(Game game) {
  final parts = <String>[];
  if (game.hasAchievements) {
    parts.add('${game.unlockedAchievements}/${game.totalAchievements}');
  }
  if (game.playtimeMinutes > 0) {
    parts.add(formatPlaytime(game.playtimeMinutes, compact: true));
  }
  if (parts.isEmpty) {
    return game.status.label;
  }
  return parts.join(' · ');
}

class GameProgressBar extends StatelessWidget {
  const GameProgressBar({
    super.key,
    required this.value,
    this.height = 3.5,
    this.colors,
    this.animate = false,
  });

  final double value;
  final double height;
  final List<Color>? colors;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final clamped = value.clamp(0.0, 1.0);
    final fillColor = colors?.first ?? palette.accent;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final fill = FractionallySizedBox(
      widthFactor: clamped,
      heightFactor: 1.0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fillColor,
          borderRadius: BorderRadius.circular(999),
        ),
        child: const SizedBox.expand(),
      ),
    );
    return Semantics(
      label: '${(clamped * 100).round()} percent complete',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: SizedBox(
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: Colors.white.withValues(alpha: 0.08)),
              Align(
                alignment: Alignment.centerLeft,
                child: (!animate || reduceMotion)
                    ? fill
                    : TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: clamped),
                        duration: const Duration(milliseconds: 220),
                        curve: const Cubic(0.22, 1, 0.36, 1),
                        builder: (context, animatedValue, _) {
                          return FractionallySizedBox(
                            widthFactor: animatedValue,
                            heightFactor: 1.0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: fillColor,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const SizedBox.expand(),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PosterFrame extends StatelessWidget {
  const _PosterFrame({
    required this.game,
    required this.borderRadius,
    this.heroTag,
  });

  final Game game;
  final double borderRadius;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget cover = GameCover(
      game: game,
      borderRadius: borderRadius,
      variant: GameCoverVariant.poster,
    );
    cover = GameCoverHero(
      tag: heroTag,
      game: game,
      borderRadius: borderRadius,
      child: cover,
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: palette.border),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          cover,
          if (game.hasAchievements && game.completionPercent > 0)
            Positioned(
              left: 7,
              top: 7,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: game.isPerfect
                        ? palette.success.withValues(alpha: 0.45)
                        : Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (game.isPerfect) ...[
                      Icon(
                        Icons.check_rounded,
                        size: 10.5,
                        color: palette.success,
                      ),
                      const SizedBox(width: 3),
                    ],
                    Text(
                      game.isPerfect
                          ? '100%'
                          : '${game.completionPercent}%',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: game.isPerfect ? palette.success : Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            right: 7,
            top: 7,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.68),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: Icon(
                game.platform.icon,
                size: 12,
                color: Colors.white.withValues(alpha: 0.88),
              ),
            ),
          ),
          if (game.status == GameStatus.completed && !game.isPerfect)
            Positioned(
              left: 7,
              bottom: 7,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: palette.success.withValues(alpha: 0.52),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_rounded,
                      size: 10.5,
                      color: palette.success,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'Finished',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: palette.success,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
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
    return RepaintBoundary(
      child: PressableScale(
        onTap: onTap,
        scale: 0.972,
        semanticsLabel:
            '${game.title}, ${game.completionPercent} percent complete${game.status == GameStatus.completed ? ', finished' : ''}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _PosterFrame(
                game: game,
                borderRadius: 11,
                heroTag: heroTag,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              game.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.texts.titleSmall?.copyWith(
                fontSize: 12.5,
                height: 1.28,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    formatGameMeta(game),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall?.copyWith(
                      fontSize: 11,
                      color: palette.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            GameProgressBar(
              value: game.completionRatio,
              height: 3,
              colors: game.isPerfect ? [palette.success] : null,
            ),
          ],
        ),
      ),
    );
  }
}

class GameShelfCard extends StatelessWidget {
  const GameShelfCard({
    super.key,
    required this.game,
    required this.onTap,
    this.width = 134,
    this.heroTag,
  });

  final Game game;
  final VoidCallback onTap;
  final double width;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return RepaintBoundary(
      child: PressableScale(
        onTap: onTap,
        scale: 0.972,
        semanticsLabel:
            '${game.title}${game.status == GameStatus.completed ? ', finished' : ''}',
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 2 / 3,
                child: _PosterFrame(
                  game: game,
                  borderRadius: 11,
                  heroTag: heroTag,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                game.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.titleSmall?.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                formatGameMeta(game),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.bodySmall?.copyWith(
                  fontSize: 11,
                  color: palette.textMuted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 6),
              GameProgressBar(
                value: game.completionRatio,
                height: 3,
                colors: game.isPerfect ? [palette.success] : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class GameListTile extends StatelessWidget {
  const GameListTile({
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
    return RepaintBoundary(
      child: NoviumCard(
        onTap: onTap,
        padding: const EdgeInsets.all(10),
        borderRadius: 12,
        child: Row(
          children: [
            Container(
              width: 48,
              height: 72,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: palette.border),
              ),
              child: GameCoverHero(
                tag: heroTag,
                game: game,
                borderRadius: 7,
                child: GameCover(
                  game: game,
                  borderRadius: 7,
                  variant: GameCoverVariant.poster,
                ),
              ),
            ),
          const SizedBox(width: 12),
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
                        style: context.texts.titleMedium?.copyWith(
                          fontSize: 14,
                        ),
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
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          game.platform.icon,
                          size: 12,
                          color: game.platform.color,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          game.platform.shortLabel,
                          style: context.texts.bodySmall?.copyWith(
                            fontSize: 11,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    StatusPill(status: game.status, compact: true),
                    Text(
                      formatGameMeta(game),
                      style: context.texts.bodySmall?.copyWith(
                        fontSize: 11,
                        color: palette.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                GameProgressBar(
                  value: game.completionRatio,
                  height: 3,
                  colors: game.isPerfect ? [palette.success] : null,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, color: palette.textMuted, size: 18),
        ],
      ),
      ),
    );
  }
}
