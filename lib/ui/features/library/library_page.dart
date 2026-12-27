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
        return 'Completed';
      case _StatusFilter.perfect:
        return '100%';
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
  _StatusFilter _status = _StatusFilter.all;
  GamePlatform? _platform;
  _LibrarySort _sort = _LibrarySort.recentlyUpdated;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Game> _applyFilters(List<Game> games) {
    final query = _searchController.text.trim().toLowerCase();
    var result = games.where((game) {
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
          final aDate =
              a.lastPlayedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bDate =
              b.lastPlayedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bDate.compareTo(aDate);
        });
    }
    return result;
  }

  bool get _hasActiveFilters =>
      _status != _StatusFilter.all ||
      _platform != null ||
      _searchController.text.trim().isNotEmpty;

  void _clearFilters() {
    setState(() {
      _status = _StatusFilter.all;
      _platform = null;
      _searchController.clear();
    });
  }

  void _openDetail(Game game) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => GameDetailPage(gameId: game.id)),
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
        if (store.driveConnected) {
          await store.syncFromDriveSilently(force: true);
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
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeading(
                    eyebrow: 'Collection',
                    title: 'Library',
                    subtitle: allGames.isEmpty
                        ? 'Your tracked games live here'
                        : '${filtered.length} of ${allGames.length} game${allGames.length == 1 ? '' : 's'}',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleIconButton(
                          icon: grid
                              ? Icons.view_agenda_rounded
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
                          onSelected: (value) => setState(() => _sort = value),
                          itemBuilder: (context) => [
                            for (final sort in _LibrarySort.values)
                              PopupMenuItem<_LibrarySort>(
                                value: sort,
                                child: Row(
                                  children: [
                                    Icon(
                                      sort.icon,
                                      size: 17,
                                      color: sort == _sort
                                          ? palette.accent
                                          : palette.textMuted,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      sort.label,
                                      style: context.texts.bodyMedium?.copyWith(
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
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: palette.surfaceHigh.withValues(alpha: 0.8),
                              shape: BoxShape.circle,
                              border: Border.all(color: palette.border),
                            ),
                            child: Icon(
                              Icons.swap_vert_rounded,
                              size: 20,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search games, tags, platforms...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close_rounded, size: 19),
                              onPressed: () {
                                _searchController.clear();
                                setState(() {});
                              },
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    clipBehavior: Clip.none,
                    child: Row(
                      children: [
                        for (final status in _StatusFilter.values) ...[
                          _LibraryChip(
                            label: status.label,
                            selected: _status == status,
                            onTap: () => setState(() => _status = status),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                  if (platforms.length > 1) ...[
                    const SizedBox(height: 9),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      clipBehavior: Clip.none,
                      child: Row(
                        children: [
                          _LibraryChip(
                            label: 'All platforms',
                            selected: _platform == null,
                            onTap: () => setState(() => _platform = null),
                          ),
                          const SizedBox(width: 8),
                          for (final platform in platforms) ...[
                            _LibraryChip(
                              label: platform.shortLabel,
                              icon: platform.icon,
                              color: platform.color,
                              selected: _platform == platform,
                              onTap: () => setState(() {
                                _platform = _platform == platform
                                    ? null
                                    : platform;
                              }),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ),
        ),
        if (allGames.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
              child: EmptyState(
                icon: Icons.library_books_rounded,
                title: 'No games yet',
                message: 'Add a game manually, sync your library with Google Drive, or load the demo library to see Novium in action.',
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
                    icon: Icons.auto_awesome_rounded,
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
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
              child: EmptyState(
                icon: Icons.filter_alt_off_rounded,
                title: 'No games match',
                message: 'Try a different search or clear the active filters.',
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
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 196,
                childAspectRatio: 0.58,
                crossAxisSpacing: 14,
                mainAxisSpacing: 18,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final game = filtered[index];
                return GameGridCard(
                  game: game,
                  heroTag: 'cover-${game.id}',
                  onTap: () => _openDetail(game),
                );
              }, childCount: filtered.length),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
            sliver: SliverList.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final game = filtered[index];
                return GameListTile(game: game, onTap: () => _openDetail(game));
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
    this.icon,
    this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final accent = color ?? palette.accent;
    return PressableScale(
      onTap: onTap,
      scale: 0.95,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.16)
              : palette.surfaceHigh.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? accent.withValues(alpha: 0.55) : palette.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 13,
                color: selected ? accent : palette.textMuted,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: context.texts.labelMedium?.copyWith(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? palette.textPrimary : palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
