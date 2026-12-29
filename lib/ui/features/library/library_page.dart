import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/models/game.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../../core/theme/platform_style.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/game_card.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/novium_toast.dart';
import '../../widgets/page_heading.dart';
import '../../widgets/pressable_scale.dart';
import '../../widgets/snapshot_dialogs.dart';
import '../game/add_edit_game_sheet.dart';
import '../game/game_detail_page.dart';

enum _LibrarySort {
  recentlyUpdated,
  title,
  completion,
  playtime,
  recentlyPlayed,
}

enum _StatusFilter { all, playing, backlog, completed, perfect }

extension on _StatusFilter {
  String get label {
    switch (this) {
      case _StatusFilter.all:
        return 'All';
      case _StatusFilter.playing:
        return 'Playing';
      case _StatusFilter.backlog:
        return 'Backlog';
      case _StatusFilter.completed:
        return 'Finished';
      case _StatusFilter.perfect:
        return 'Perfect';
    }
  }
}

extension on _LibrarySort {
  String get label {
    switch (this) {
      case _LibrarySort.recentlyUpdated:
        return 'Recently updated';
      case _LibrarySort.title:
        return 'Title A-Z';
      case _LibrarySort.completion:
        return 'Completion';
      case _LibrarySort.playtime:
        return 'Playtime';
      case _LibrarySort.recentlyPlayed:
        return 'Recently played';
    }
  }

  IconData get icon {
    switch (this) {
      case _LibrarySort.recentlyUpdated:
        return Icons.update_rounded;
      case _LibrarySort.title:
        return Icons.sort_by_alpha_rounded;
      case _LibrarySort.completion:
        return Icons.emoji_events_rounded;
      case _LibrarySort.playtime:
        return Icons.schedule_rounded;
      case _LibrarySort.recentlyPlayed:
        return Icons.history_rounded;
    }
  }
}

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _debouncedQuery = '';
  _StatusFilter _status = _StatusFilter.all;
  GamePlatform? _platform;
  _LibrarySort _sort = _LibrarySort.recentlyPlayed;

  List<Game>? _cachedGamesRef;
  String? _cachedQuery;
  _StatusFilter? _cachedStatus;
  GamePlatform? _cachedPlatform;
  bool _cachedHasPlatform = false;
  _LibrarySort? _cachedSort;
  List<Game> _cachedResult = const [];

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final trimmed = value.trim().toLowerCase();
    if (trimmed.isEmpty) {
      if (_debouncedQuery.isNotEmpty) {
        setState(() => _debouncedQuery = '');
      } else {
        setState(() {});
      }
      return;
    }
    // Keep clear button icon responsive while debouncing full grid filtering.
    _searchDebounce = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      if (_debouncedQuery != trimmed) {
        setState(() => _debouncedQuery = trimmed);
      }
    });
  }

  List<Game> _applyFilters(List<Game> games) {
    final query = _debouncedQuery;
    if (identical(_cachedGamesRef, games) &&
        _cachedQuery == query &&
        _cachedStatus == _status &&
        _cachedHasPlatform == (_platform != null) &&
        _cachedPlatform == _platform &&
        _cachedSort == _sort) {
      return _cachedResult;
    }
    final result = games.where((game) {
      if (_status != _StatusFilter.all) {
        switch (_status) {
          case _StatusFilter.playing:
            if (game.status != GameStatus.playing) return false;
          case _StatusFilter.backlog:
            if (game.status != GameStatus.backlog) return false;
          case _StatusFilter.completed:
            if (game.status != GameStatus.completed && !game.isPerfect) {
              return false;
            }
          case _StatusFilter.perfect:
            if (!game.isPerfect) return false;
          case _StatusFilter.all:
            break;
        }
      }
      if (_platform != null && game.platform != _platform) return false;
      if (query.isNotEmpty) {
        final haystack = [
          game.title,
          game.platform.label,
          game.platformDetail,
          game.developer,
          game.notes,
          ...game.tags,
        ].join(' ').toLowerCase();
        if (!haystack.contains(query)) return false;
      }
      return true;
    }).toList();

    switch (_sort) {
      case _LibrarySort.recentlyUpdated:
        result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      case _LibrarySort.title:
        result.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case _LibrarySort.completion:
        result.sort(
          (a, b) => b.completionPercent.compareTo(a.completionPercent),
        );
      case _LibrarySort.playtime:
        result.sort((a, b) => b.playtimeMinutes.compareTo(a.playtimeMinutes));
      case _LibrarySort.recentlyPlayed:
        result.sort((a, b) {
          final aPlayed = a.lastPlayedAt;
          final bPlayed = b.lastPlayedAt;
          if (aPlayed != null && bPlayed != null) {
            final byPlayed = bPlayed.compareTo(aPlayed);
            if (byPlayed != 0) return byPlayed;
          } else if (aPlayed != null) {
            return -1;
          } else if (bPlayed != null) {
            return 1;
          }
          final byPlaytime = b.playtimeMinutes.compareTo(a.playtimeMinutes);
          if (byPlaytime != 0) return byPlaytime;
          final byUpdated = b.updatedAt.compareTo(a.updatedAt);
          if (byUpdated != 0) return byUpdated;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
    }
    _cachedGamesRef = games;
    _cachedQuery = query;
    _cachedStatus = _status;
    _cachedPlatform = _platform;
    _cachedHasPlatform = _platform != null;
    _cachedSort = _sort;
    _cachedResult = result;
    return result;
  }

  bool get _hasActiveFilters =>
      _status != _StatusFilter.all ||
      _platform != null ||
      _debouncedQuery.isNotEmpty ||
      _searchController.text.trim().isNotEmpty;

  void _clearFilters() {
    _searchDebounce?.cancel();
    setState(() {
      _status = _StatusFilter.all;
      _platform = null;
      _debouncedQuery = '';
      _searchController.clear();
    });
  }

  void _openDetail(Game game, {String? heroTag}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GameDetailPage(gameId: game.id, heroTag: heroTag),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final store = StoreScope.of(context);
    final allGames = store.games;
    final filtered = _applyFilters(allGames);
    final grid = store.settings.libraryGridView;
    final platformCounts = store.platformCounts;
    final platforms = platformCounts.keys.toList()
      ..sort(
        (a, b) => (platformCounts[b] ?? 0).compareTo(platformCounts[a] ?? 0),
      );

    return RefreshIndicator(
      color: palette.accent,
      backgroundColor: palette.surfaceHigh,
      onRefresh: () async {
        if (!store.driveConnected) {
          if (context.mounted) {
            showNoviumToast(
              context,
              'Connect Google Drive in Account to refresh.',
            );
          }
          return;
        }
        try {
          final message = await store.refreshFromDrive();
          if (context.mounted) {
            showNoviumToast(context, message, success: true);
          }
        } catch (error) {
          if (context.mounted) {
            showNoviumToast(context, store.describeError(error));
          }
        }
      },
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeading(
                      title: 'Library',
                      subtitle: allGames.isEmpty
                          ? 'Your tracked games'
                          : '${filtered.length} of ${allGames.length} game${allGames.length == 1 ? '' : 's'}',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleIconButton(
                            icon: grid
                                ? Icons.view_agenda_outlined
                                : Icons.grid_view_rounded,
                            tooltip: grid ? 'List view' : 'Grid view',
                            onTap: () {
                              store.updateSettings(
                                store.settings.copyWith(libraryGridView: !grid),
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                          PopupMenuButton<_LibrarySort>(
                            initialValue: _sort,
                            tooltip: 'Sort library',
                            color: palette.surfaceHigh,
                            onSelected: (value) =>
                                setState(() => _sort = value),
                            itemBuilder: (context) => [
                              for (final sort in _LibrarySort.values)
                                PopupMenuItem<_LibrarySort>(
                                  value: sort,
                                  child: Row(
                                    children: [
                                      Icon(
                                        sort.icon,
                                        size: 16,
                                        color: sort == _sort
                                            ? palette.accent
                                            : palette.textMuted,
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        sort.label,
                                        style: context.texts.bodyMedium
                                            ?.copyWith(
                                              color: sort == _sort
                                                  ? palette.accent
                                                  : palette.textPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: Center(
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: palette.surfaceHigh,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: palette.border),
                                  ),
                                  child: Icon(
                                    Icons.swap_vert_rounded,
                                    size: 18,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search games, tags, platforms...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 19),
                        suffixIcon: _searchController.text.isNotEmpty ||
                                _debouncedQuery.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _searchDebounce?.cancel();
                                  _searchController.clear();
                                  setState(() => _debouncedQuery = '');
                                },
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      clipBehavior: Clip.none,
                      child: Row(
                        children: [
                          if (platforms.length > 1 || _platform != null) ...[
                            PopupMenuButton<Object>(
                              tooltip: 'Filter platform',
                              color: palette.surfaceHigh,
                              onSelected: (value) => setState(
                                () => _platform =
                                    value is GamePlatform ? value : null,
                              ),
                              itemBuilder: (context) => [
                                PopupMenuItem<Object>(
                                  value: const _AllPlatformsFilter(),
                                  child: Text(
                                    'All platforms',
                                    style: context.texts.bodyMedium?.copyWith(
                                      color: _platform == null
                                          ? palette.accent
                                          : palette.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                for (final p in platforms)
                                  PopupMenuItem<Object>(
                                    value: p,
                                    child: Row(
                                      children: [
                                        Icon(p.icon, size: 15, color: p.color),
                                        const SizedBox(width: 8),
                                        Text(
                                          '${p.label} (${platformCounts[p] ?? 0})',
                                          style: context.texts.bodyMedium
                                              ?.copyWith(
                                                color: _platform == p
                                                    ? palette.accent
                                                    : palette.textPrimary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                  minWidth: 48,
                                ),
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6.5,
                                ),
                                decoration: BoxDecoration(
                                  color: _platform != null
                                      ? palette.accent.withValues(alpha: 0.16)
                                      : palette.surface,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _platform != null
                                        ? palette.accent.withValues(alpha: 0.5)
                                        : palette.border,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _platform?.icon ??
                                          Icons.layers_outlined,
                                      size: 13,
                                      color: _platform?.color ??
                                          palette.textSecondary,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      _platform?.shortLabel ?? 'Platform',
                                      style: context.texts.labelMedium
                                          ?.copyWith(
                                            fontSize: 12,
                                            color: _platform != null
                                                ? palette.textPrimary
                                                : palette.textSecondary,
                                          ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 15,
                                      color: palette.textMuted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          for (final status in _StatusFilter.values) ...[
                            _LibraryChip(
                              label: status.label,
                              selected: _status == status,
                              onTap: () => setState(() => _status = status),
                            ),
                            const SizedBox(width: 7),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
            ),
          ),
          if (allGames.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                child: EmptyState(
                  icon: Icons.library_books_outlined,
                  title: 'No games yet',
                  message:
                      'Add a game manually, sync your library with Google Drive, or load the demo library.',
                  actions: [
                    NoviumButton(
                      label: 'Add a game',
                      icon: Icons.add_rounded,
                      onPressed: () async {
                        final id = await showAddEditGameSheet(context);
                        if (id != null && context.mounted) {
                          showNoviumToast(
                            context,
                            'Game added to your library.',
                            success: true,
                          );
                        }
                      },
                    ),
                    NoviumButton(
                      label: 'Load demo library',
                      icon: Icons.sports_esports_outlined,
                      variant: NoviumButtonVariant.secondary,
                      onPressed: () async {
                        await store.loadDemoData();
                        if (context.mounted) {
                          showNoviumToast(
                            context,
                            'Demo library loaded.',
                            success: true,
                          );
                        }
                      },
                    ),
                    NoviumButton(
                      label: 'Import snapshot',
                      icon: Icons.file_upload_outlined,
                      variant: NoviumButtonVariant.ghost,
                      onPressed: () => showImportSnapshotDialog(context),
                    ),
                  ],
                ),
              ),
            )
          else if (filtered.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                child: EmptyState(
                  icon: Icons.filter_alt_off_rounded,
                  title: 'No games match',
                  message: 'Try a different search or clear active filters.',
                  compact: true,
                  actions: [
                    NoviumButton(
                      label: 'Clear filters',
                      icon: Icons.restart_alt_rounded,
                      compact: true,
                      variant: NoviumButtonVariant.secondary,
                      onPressed: _hasActiveFilters ? _clearFilters : null,
                    ),
                  ],
                ),
              ),
            )
          else if (grid)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 196,
                  childAspectRatio: 0.54,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 16,
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final game = filtered[index];
                  final heroTag = 'hero-grid-${game.id}';
                  return GameGridCard(
                    game: game,
                    heroTag: heroTag,
                    onTap: () => _openDetail(game, heroTag: heroTag),
                  );
                }, childCount: filtered.length),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
              sliver: SliverList.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final game = filtered[index];
                  final heroTag = 'hero-list-${game.id}';
                  return GameListTile(
                    game: game,
                    heroTag: heroTag,
                    onTap: () => _openDetail(game, heroTag: heroTag),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _LibraryChip extends StatelessWidget {
  const _LibraryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      selected: selected,
      child: PressableScale(
        onTap: onTap,
        scale: 0.96,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
            child: AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(
                horizontal: 11,
                vertical: 6.5,
              ),
              decoration: BoxDecoration(
                color: selected
                    ? palette.accent.withValues(alpha: 0.16)
                    : palette.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: selected
                      ? palette.accent.withValues(alpha: 0.5)
                      : palette.border,
                ),
              ),
              child: Text(
                label,
                style: context.texts.labelMedium?.copyWith(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? palette.textPrimary : palette.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AllPlatformsFilter {
  const _AllPlatformsFilter();
}
