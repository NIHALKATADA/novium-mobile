import 'package:material_ui/material_ui.dart';

import '../../core/models/game.dart';
import '../../core/theme/novium_theme.dart';
import '../../core/theme/platform_style.dart';

class GameCover extends StatelessWidget {
  const GameCover({
    super.key,
    required this.game,
    this.borderRadius = 18,
    this.showPlatformGlow = true,
  });

  final Game game;
  final double borderRadius;
  final bool showPlatformGlow;

  @override
  Widget build(BuildContext context) {
    final url = game.coverUrl?.trim() ?? '';
    final fallback = _GeneratedCover(game: game);
    final child = url.isEmpty
        ? fallback
        : Image.network(
            url,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: 480,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => fallback,
            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
              if (wasSynchronouslyLoaded) return child;
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                child: frame == null ? fallback : child,
              );
            },
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.palette.surfaceHigh,
          boxShadow: showPlatformGlow
              ? [
                  BoxShadow(
                    color: game.platform.color.withValues(alpha: 0.14),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ]
              : null,
        ),
        child: child,
      ),
    );
  }
}

class _GeneratedCover extends StatelessWidget {
  const _GeneratedCover({required this.game});

  final Game game;

  int _hash(String value) {
    var hash = 7;
    for (final code in value.codeUnits) {
      hash = (hash * 31 + code) & 0x7fffffff;
    }
    return hash;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final platformColor = game.platform.color;
    final seed = _hash(game.title);
    final secondary = [
      palette.accent,
      palette.accent2,
      palette.accent3,
      platformColor,
    ][seed % 4];
    final trimmedTitle = game.title.trim();
    final initial = trimmedTitle.isEmpty
        ? '?'
        : trimmedTitle.substring(0, 1).toUpperCase();
    final angle = (seed % 7 - 3) * 0.18;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(platformColor, palette.surfaceHigh, 0.52)!,
            Color.lerp(secondary, palette.surface, 0.66)!,
            palette.bg,
          ],
          stops: const [0.0, 0.52, 1.0],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -38,
            top: -34,
            child: Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    platformColor.withValues(alpha: 0.34),
                    platformColor.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: -46,
            bottom: -58,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.06),
                  width: 18,
                ),
              ),
            ),
          ),
          Transform.rotate(
            angle: angle,
            child: Center(
              child: Icon(
                game.platform.icon,
                size: 78,
                color: Colors.white.withValues(alpha: 0.16),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 14,
            bottom: 14,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  initial,
                  style: TextStyle(
                    fontSize: 52,
                    height: 0.9,
                    fontWeight: FontWeight.w900,
                    color: Colors.white.withValues(alpha: 0.9),
                    letterSpacing: -2,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Icon(
                    game.platform.icon,
                    size: 14,
                    color: Colors.white.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.08),
                    Colors.black.withValues(alpha: 0.42),
                  ],
                  stops: const [0.35, 0.65, 1.0],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
