import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/models/game.dart';
import '../../core/services/media_cache_service.dart';
import '../../core/theme/novium_theme.dart';
import '../../core/theme/platform_style.dart';
import '../../core/utils/json_utils.dart';
import 'local_file_image.dart';

final LinkedHashMap<String, Uint8List> _decodedDataUriCache =
    LinkedHashMap<String, Uint8List>();
const int _maxCachedDataUris = 180;

Uint8List? decodeDataUriBytes(String dataUri) {
  final cached = _decodedDataUriCache.remove(dataUri);
  if (cached != null) {
    _decodedDataUriCache[dataUri] = cached;
    return cached;
  }
  final comma = dataUri.indexOf(',');
  if (comma < 0 || comma + 1 >= dataUri.length) return null;
  try {
    final bytes = base64Decode(dataUri.substring(comma + 1));
    if (bytes.isEmpty) return null;
    if (_decodedDataUriCache.length >= _maxCachedDataUris) {
      _decodedDataUriCache.remove(_decodedDataUriCache.keys.first);
    }
    _decodedDataUriCache[dataUri] = bytes;
    return bytes;
  } catch (_) {
    return null;
  }
}

enum GameCoverVariant { poster, hero }

/// Shared-element Hero wrapper for poster covers with a clean stateless
/// shuttle that never flashes, clips awkwardly, or fights fixed child sizing.
class GameCoverHero extends StatelessWidget {
  const GameCoverHero({
    super.key,
    required this.tag,
    required this.game,
    required this.child,
    this.borderRadius = 11,
  });

  final String? tag;
  final Game game;
  final Widget child;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final heroTag = tag;
    if (heroTag == null || heroTag.isEmpty) return child;
    return Hero(
      tag: heroTag,
      flightShuttleBuilder:
          (
            flightContext,
            animation,
            flightDirection,
            fromHeroContext,
            toHeroContext,
          ) {
            return Material(
              type: MaterialType.transparency,
              child: GameCover(
                game: game,
                borderRadius: borderRadius,
                variant: GameCoverVariant.poster,
              ),
            );
          },
      child: child,
    );
  }
}

class _CoverCandidate {
  const _CoverCandidate(this.url, {this.isLandscapeFallback = false});

  final String url;
  final bool isLandscapeFallback;
}

final RegExp _steamAppIdInUrl = RegExp(
  r'steamstatic\.com/(?:store_item_assets/)?steam/apps/(\d+)/',
  caseSensitive: false,
);
final RegExp _digitsOnly = RegExp(r'^\d+$');

String? _extractSteamAppId(Game game) {
  final rawSource = game.sourceGameId?.trim() ?? '';
  if (game.platform == GamePlatform.steam && _digitsOnly.hasMatch(rawSource)) {
    return rawSource;
  }
  final url = game.coverUrl?.trim() ?? '';
  if (url.isNotEmpty) {
    final match = _steamAppIdInUrl.firstMatch(url);
    if (match != null) return match.group(1);
  }
  return null;
}

bool _isSteamLandscapeUrl(String url) {
  final lower = url.toLowerCase();
  return lower.contains('steamstatic.com') &&
      (lower.contains('/header.jpg') ||
          lower.contains('/header_2x.jpg') ||
          lower.contains('/library_hero'));
}

List<_CoverCandidate> _buildCandidates(Game game, GameCoverVariant variant) {
  final candidates = <_CoverCandidate>[];
  final seen = <String>{};

  void add(String url, {bool isLandscapeFallback = false}) {
    final safe = safeCoverImageRef(url);
    if (safe == null || !seen.add(safe)) return;
    candidates.add(
      _CoverCandidate(safe, isLandscapeFallback: isLandscapeFallback),
    );
  }

  final rawUrl = game.coverUrl?.trim() ?? '';
  final steamAppId = _extractSteamAppId(game);

  if (variant == GameCoverVariant.hero) {
    if (rawUrl.startsWith('data:image/') ||
        rawUrl.startsWith(MediaCacheService.schemePrefix)) {
      add(rawUrl);
    }
    if (steamAppId != null) {
      add(
        'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$steamAppId/library_hero.jpg',
      );
      add(
        'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$steamAppId/header.jpg',
      );
    }
    if (rawUrl.isNotEmpty) {
      add(rawUrl);
    }
    return candidates;
  }

  // Portrait poster card: prefer true 2:3 portrait box art before landscape.
  if (rawUrl.isNotEmpty && !_isSteamLandscapeUrl(rawUrl)) {
    add(rawUrl);
  }
  if (steamAppId != null) {
    add(
      'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$steamAppId/library_600x900.jpg',
    );
    add(
      'https://cdn.akamai.steamstatic.com/steam/apps/$steamAppId/library_600x900.jpg',
    );
    add(
      'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$steamAppId/header.jpg',
      isLandscapeFallback: true,
    );
  }
  if (rawUrl.isNotEmpty && _isSteamLandscapeUrl(rawUrl)) {
    add(rawUrl, isLandscapeFallback: true);
  }
  return candidates;
}

class GameCover extends StatefulWidget {
  const GameCover({
    super.key,
    required this.game,
    this.borderRadius = 12,
    this.showPlatformGlow = false,
    this.variant = GameCoverVariant.poster,
  });

  final Game game;
  final double borderRadius;
  final bool showPlatformGlow;
  final GameCoverVariant variant;

  @override
  State<GameCover> createState() => _GameCoverState();
}

class _GameCoverState extends State<GameCover> {
  late List<_CoverCandidate> _candidates;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _candidates = _buildCandidates(widget.game, widget.variant);
  }

  @override
  void didUpdateWidget(covariant GameCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game.coverUrl != widget.game.coverUrl ||
        oldWidget.game.sourceGameId != widget.game.sourceGameId ||
        oldWidget.game.platform != widget.game.platform ||
        oldWidget.variant != widget.variant) {
      _candidates = _buildCandidates(widget.game, widget.variant);
      _index = 0;
    }
  }

  void _advanceCandidate(int failedIndex) {
    if (!mounted || failedIndex != _index) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || failedIndex != _index) return;
      setState(() => _index = failedIndex + 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fallback = _GeneratedCover(
      game: widget.game,
      isHero: widget.variant == GameCoverVariant.hero,
    );

    Widget child;
    if (_index >= _candidates.length) {
      child = fallback;
    } else {
      final candidate = _candidates[_index];
      final currentIndex = _index;
      final cacheWidth = widget.variant == GameCoverVariant.hero ? 720 : 360;

      if (candidate.url.startsWith(MediaCacheService.schemePrefix)) {
        final localPath = MediaCacheService.instance.resolveMediaFilePath(
          candidate.url,
        );
        final fileWidget = localPath == null
            ? null
            : buildLocalFileImage(
                path: localPath,
                key: ValueKey(candidate.url),
                fit: BoxFit.cover,
                alignment: Alignment.center,
                width: double.infinity,
                height: double.infinity,
                cacheWidth: cacheWidth,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) {
                  _advanceCandidate(currentIndex);
                  return fallback;
                },
              );
        if (fileWidget == null) {
          _advanceCandidate(currentIndex);
          child = fallback;
        } else {
          child = fileWidget;
        }
      } else if (candidate.url.startsWith('data:image/')) {
        final bytes = decodeDataUriBytes(candidate.url);
        if (bytes == null) {
          _advanceCandidate(currentIndex);
          child = fallback;
        } else {
          child = Image.memory(
            bytes,
            key: ValueKey(candidate.url.hashCode),
            fit: BoxFit.cover,
            alignment: Alignment.center,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
            cacheWidth: cacheWidth,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) {
              _advanceCandidate(currentIndex);
              return fallback;
            },
          );
        }
      } else if (candidate.isLandscapeFallback &&
          widget.variant == GameCoverVariant.poster) {
        // Center landscape artwork cleanly over a blurred backdrop so title
        // text is never sliced off on 2:3 portrait poster cards.
        child = _CenteredLandscapeCover(
          url: candidate.url,
          cacheWidth: cacheWidth,
          fallback: fallback,
          onError: () => _advanceCandidate(currentIndex),
        );
      } else {
        final cachedPath = MediaCacheService.instance.resolveCachedNetworkPath(
          candidate.url,
        );
        final cachedWidget = cachedPath == null
            ? null
            : buildLocalFileImage(
                path: cachedPath,
                key: ValueKey(cachedPath),
                fit: BoxFit.cover,
                alignment: Alignment.center,
                width: double.infinity,
                height: double.infinity,
                cacheWidth: cacheWidth,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) {
                  _advanceCandidate(currentIndex);
                  return fallback;
                },
              );
        if (cachedWidget != null) {
          child = cachedWidget;
        } else {
          if (MediaCacheService.instance.isSupported) {
            unawaited(
              MediaCacheService.instance.fetchAndCacheNetworkImage(
                candidate.url,
              ),
            );
          }
          child = Image.network(
            candidate.url,
            key: ValueKey(candidate.url),
            fit: BoxFit.cover,
            alignment: Alignment.center,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
            cacheWidth: cacheWidth,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) {
              _advanceCandidate(currentIndex);
              return fallback;
            },
            frameBuilder: (context, img, frame, wasSynchronouslyLoaded) {
              if (wasSynchronouslyLoaded || frame != null) return img;
              return fallback;
            },
          );
        }
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.surfaceHigh,
          boxShadow: widget.showPlatformGlow
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: child,
      ),
    );
  }
}

class _CenteredLandscapeCover extends StatelessWidget {
  const _CenteredLandscapeCover({
    required this.url,
    required this.cacheWidth,
    required this.fallback,
    required this.onError,
  });

  final String url;
  final int cacheWidth;
  final Widget fallback;
  final VoidCallback onError;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: palette.surface),
        // Tiny low-res upscaled backdrop gives a soft ambient frame without
        // allocating a GPU Gaussian blur saveLayer on every scrolling card.
        Opacity(
          opacity: 0.34,
          child: Image.network(
            url,
            fit: BoxFit.cover,
            alignment: Alignment.center,
            gaplessPlayback: true,
            cacheWidth: 48,
            filterQuality: FilterQuality.low,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.5),
                Colors.black.withValues(alpha: 0.25),
                Colors.black.withValues(alpha: 0.6),
              ],
            ),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.network(
                url,
                fit: BoxFit.contain,
                alignment: Alignment.center,
                gaplessPlayback: true,
                cacheWidth: cacheWidth,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) {
                  onError();
                  return fallback;
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GeneratedCover extends StatelessWidget {
  const _GeneratedCover({required this.game, this.isHero = false});

  final Game game;
  final bool isHero;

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
    final tint = [
      platformColor,
      palette.textSecondary,
      const Color(0xFF60A5FA),
      const Color(0xFF14B8A6),
    ][seed % 4];

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(palette.surfaceHigh, tint, 0.08)!,
            palette.surface,
            palette.bg,
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!isHero)
            LayoutBuilder(
              builder: (context, constraints) {
                final compact =
                    constraints.maxHeight < 128 || constraints.maxWidth < 90;
                if (compact) {
                  return Center(
                    child: Icon(
                      game.platform.icon,
                      size: 20,
                      color: palette.textMuted.withValues(alpha: 0.7),
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.fromLTRB(10, 32, 10, 12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        game.platform.icon,
                        size: 22,
                        color: palette.textMuted.withValues(alpha: 0.65),
                      ),
                      const SizedBox(height: 8),
                      Flexible(
                        child: Text(
                          game.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: context.texts.titleSmall?.copyWith(
                            fontSize: 12.5,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                            color: palette.textPrimary.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
