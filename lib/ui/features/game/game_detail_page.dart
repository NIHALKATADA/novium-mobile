import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/game.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../widgets/achievement_tile.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/game_card.dart';
import '../../widgets/game_cover.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/novium_card.dart';
import '../../widgets/novium_toast.dart';
import '../../widgets/platform_badge.dart';
import '../../widgets/sheet_scaffold.dart';
import 'add_edit_game_sheet.dart';

enum _AchievementFilter { all, unlocked, locked }

class GameDetailPage extends StatefulWidget {
  const GameDetailPage({super.key, required this.gameId, this.heroTag});

  final String gameId;
  final String? heroTag;

  @override
  State<GameDetailPage> createState() => _GameDetailPageState();
}

class _GameDetailPageState extends State<GameDetailPage> {
  final _achSearchController = TextEditingController();
  Timer? _achSearchDebounce;
  String _achQuery = '';
  _AchievementFilter _filter = _AchievementFilter.all;
  bool _revealHidden = false;
  bool _sortRarest = false;
  String _refreshStatus = '';

  @override
  void dispose() {
    _achSearchDebounce?.cancel();
    _achSearchController.dispose();
    super.dispose();
  }

  void _onAchSearchChanged(String raw) {
    _achSearchDebounce?.cancel();
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.isEmpty) {
      if (_achQuery.isNotEmpty) setState(() => _achQuery = '');
      return;
    }
    _achSearchDebounce = Timer(const Duration(milliseconds: 150), () {
      if (!mounted || _achQuery == trimmed) return;
      setState(() => _achQuery = trimmed);
    });
  }

  Future<void> _toggleFinished(Game game) async {
    HapticFeedback.lightImpact();
    final store = StoreScope.of(context);
    final isNowFinished = await store.toggleGameFinished(game.id);
    if (!mounted) return;
    showNoviumToast(
      context,
      isNowFinished
          ? 'Marked "${game.title}" as finished.'
          : 'Unmarked "${game.title}" as finished.',
      success: isNowFinished,
    );
  }

  Future<void> _edit(Game game) async {
    final id = await showAddEditGameSheet(context, game: game);
    if (id != null && mounted) {
      showNoviumToast(context, 'Game updated.', success: true);
    }
  }

  Future<void> _delete(Game game) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete game?'),
          content: Text(
            'Remove "${game.title}" and its achievement checklist from this device?',
            style: dialogContext.texts.bodyMedium,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            NoviumButton(
              label: 'Delete',
              icon: Icons.delete_outline_rounded,
              compact: true,
              variant: NoviumButtonVariant.danger,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    final store = StoreScope.of(context);
    final title = game.title;
    await store.deleteGame(game.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    showNoviumToast(context, 'Removed "$title" from your library.');
  }

  Future<void> _refresh(Game game) async {
    final store = StoreScope.of(context);
    setState(() => _refreshStatus = 'Connecting...');
    try {
      final result = await store.refreshGameFromSource(
        game.id,
        onProgress: (message) {
          if (mounted) setState(() => _refreshStatus = message);
        },
      );
      if (!mounted) return;
      setState(() => _refreshStatus = '');
      showNoviumToast(context, result.message, success: true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _refreshStatus = '');
      showNoviumToast(context, store.describeError(error), error: true);
    }
  }

  Future<void> _logPlaytime(Game game) async {
    final minutes = await showNoviumSheet<int>(
      context,
      builder: (_) => _PlaytimeSheet(game: game),
    );
    if (minutes == null || minutes <= 0 || !mounted) return;
    final store = StoreScope.of(context);
    await store.logPlaytime(game.id, minutes);
    if (!mounted) return;
    showNoviumToast(
      context,
      'Added ${formatPlaytime(minutes)} to ${game.title}.',
      success: true,
    );
  }

  Future<void> _openAchievementEditor(Game game, {Achievement? achievement}) {
    return showNoviumSheet<void>(
      context,
      builder: (_) =>
          _AchievementEditorSheet(game: game, achievement: achievement),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final game = store.gameById(widget.gameId);
    if (game == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Game')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: EmptyState(
            icon: Icons.search_off_rounded,
            title: 'Game not found',
            message: 'This game may have been removed from your library.',
            actions: [
              NoviumButton(
                label: 'Back to library',
                icon: Icons.arrow_back_rounded,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
      );
    }

    final palette = context.palette;
    final linkedAccount = store.linkedLiveAccountForGame(game);
    final canRefresh = linkedAccount != null && game.sourceGameId != null;
    final syncing = store.isSyncingGame(game.id);
    final achievements = game.achievements;
    final hiddenLockedCount = achievements
        .where((a) => a.hidden && !a.unlocked)
        .length;
    final hasRarity = achievements.any((a) => a.rarityPercent != null);
    final baseFiltered = switch (_filter) {
      _AchievementFilter.all => [...achievements],
      _AchievementFilter.unlocked =>
        achievements.where((a) => a.unlocked).toList(),
      _AchievementFilter.locked =>
        achievements.where((a) => !a.unlocked).toList(),
    };
    final filteredAchievements = _achQuery.isEmpty
        ? baseFiltered
        : baseFiltered.where((a) {
            final isHidden = a.hidden && !a.unlocked && !_revealHidden;
            if (isHidden) {
              return 'hidden achievement'.contains(_achQuery);
            }
            return a.name.toLowerCase().contains(_achQuery) ||
                a.description.toLowerCase().contains(_achQuery);
          }).toList();
    if (_sortRarest && hasRarity) {
      filteredAchievements.sort((a, b) {
        final ra = a.rarityPercent ?? 999.0;
        final rb = b.rarityPercent ?? 999.0;
        return ra.compareTo(rb);
      });
    }

    return Scaffold(
      backgroundColor: palette.bg,
      body: RefreshIndicator(
        color: palette.accent,
        backgroundColor: palette.surfaceHigh,
        onRefresh: () async {
          if (canRefresh) {
            await _refresh(game);
            return;
          }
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
          SliverAppBar(
            expandedHeight: 210,
            pinned: true,
            stretch: true,
            backgroundColor: palette.bg,
            surfaceTintColor: Colors.transparent,
            leadingWidth: 62,
            leading: Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Center(
                child: CircleIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Back',
                  background: Colors.black.withValues(alpha: 0.6),
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: CircleIconButton(
                    icon: Icons.edit_outlined,
                    tooltip: 'Edit game',
                    background: Colors.black.withValues(alpha: 0.6),
                    onTap: () => _edit(game),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(
                  child: CircleIconButton(
                    icon: Icons.delete_outline_rounded,
                    tooltip: 'Delete game',
                    background: Colors.black.withValues(alpha: 0.6),
                    onTap: () => _delete(game),
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              stretchModes: const [StretchMode.zoomBackground],
              background: Stack(
                fit: StackFit.expand,
                children: [
                  GameCover(
                    game: game,
                    borderRadius: 0,
                    variant: GameCoverVariant.hero,
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.45),
                          Colors.black.withValues(alpha: 0.15),
                          palette.bg.withValues(alpha: 0.85),
                          palette.bg,
                        ],
                        stops: const [0.0, 0.4, 0.82, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 74,
                        height: 110,
                        child: GameCoverHero(
                          tag: widget.heroTag,
                          game: game,
                          borderRadius: 10,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: palette.borderStrong),
                            ),
                            child: GameCover(
                              game: game,
                              borderRadius: 9,
                              variant: GameCoverVariant.poster,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              game.title,
                              style: context.texts.headlineMedium?.copyWith(
                                fontSize: 20,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                PlatformBadge(
                                  platform: game.platform,
                                  detail: game.platformDetail,
                                  compact: true,
                                ),
                                StatusPill(status: game.status, compact: true),
                                if (game.playtimeMinutes > 0)
                                  _MetaPill(
                                    icon: Icons.schedule_rounded,
                                    label: formatPlaytime(game.playtimeMinutes),
                                  ),
                                if (game.developer.trim().isNotEmpty)
                                  _MetaPill(
                                    icon: Icons.apartment_rounded,
                                    label: game.developer,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (game.notes.trim().isNotEmpty) ...[
                    const SizedBox(height: 14),
                    NoviumCard(
                      padding: const EdgeInsets.all(13),
                      borderRadius: 12,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.sticky_note_2_outlined,
                            size: 16,
                            color: palette.textMuted,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              game.notes,
                              style: context.texts.bodyMedium?.copyWith(
                                color: palette.textSecondary,
                                fontSize: 13,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (game.tags.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final tag in game.tags)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surfaceHigh,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: palette.border),
                            ),
                            child: Text(
                              '#$tag',
                              style: context.texts.labelSmall?.copyWith(
                                fontSize: 10.5,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  _ProgressCard(
                    game: game,
                    canRefresh: canRefresh,
                    linkedLabel: linkedAccount?.provider.label ?? '',
                    syncing: syncing,
                    refreshStatus: _refreshStatus,
                    onRefresh: () => _refresh(game),
                    onToggleFinished: () => _toggleFinished(game),
                    onLogPlaytime: () => _logPlaytime(game),
                    onEdit: () => _edit(game),
                  ),
                  const SizedBox(height: 20),
                  SectionHeader(
                    title: 'Achievements',
                    subtitle: game.totalAchievements == 0
                        ? 'No achievements tracked'
                        : '${game.unlockedAchievements} of ${game.totalAchievements} unlocked',
                    trailing: CircleIconButton(
                      icon: Icons.add_rounded,
                      tooltip: 'Add achievement',
                      size: 34,
                      iconSize: 18,
                      onTap: () => _openAchievementEditor(game),
                    ),
                  ),
                  if (achievements.isNotEmpty) ...[
                    if (achievements.length >= 6) ...[
                      TextField(
                        controller: _achSearchController,
                        onChanged: _onAchSearchChanged,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Search ${achievements.length} achievements...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          suffixIcon: _achSearchController.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear achievement search',
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 17,
                                  ),
                                  onPressed: () {
                                    _achSearchDebounce?.cancel();
                                    _achSearchController.clear();
                                    setState(() => _achQuery = '');
                                  },
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      clipBehavior: Clip.none,
                      child: Row(
                        children: [
                          _FilterChip(
                            label: 'All (${achievements.length})',
                            selected: _filter == _AchievementFilter.all,
                            onTap: () => setState(
                              () => _filter = _AchievementFilter.all,
                            ),
                          ),
                          const SizedBox(width: 7),
                          _FilterChip(
                            label: 'Unlocked (${game.unlockedAchievements})',
                            selected: _filter == _AchievementFilter.unlocked,
                            onTap: () => setState(
                              () => _filter = _AchievementFilter.unlocked,
                            ),
                          ),
                          const SizedBox(width: 7),
                          _FilterChip(
                            label:
                                'Locked (${achievements.length - game.unlockedAchievements})',
                            selected: _filter == _AchievementFilter.locked,
                            onTap: () => setState(
                              () => _filter = _AchievementFilter.locked,
                            ),
                          ),
                          if (hasRarity) ...[
                            const SizedBox(width: 7),
                            _FilterChip(
                              label: 'Rarest first',
                              selected: _sortRarest,
                              onTap: () =>
                                  setState(() => _sortRarest = !_sortRarest),
                            ),
                          ],
                          if (hiddenLockedCount > 0) ...[
                            const SizedBox(width: 7),
                            _FilterChip(
                              label: _revealHidden
                                  ? 'Hide spoilers'
                                  : 'Show hidden ($hiddenLockedCount)',
                              selected: _revealHidden,
                              onTap: () => setState(
                                () => _revealHidden = !_revealHidden,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (achievements.isEmpty)
                    EmptyState(
                      icon: Icons.emoji_events_outlined,
                      title: 'No achievement checklist yet',
                      message: game.summaryTotal > 0
                          ? 'Imported progress shows ${game.summaryUnlocked} of ${game.summaryTotal} unlocked. Sync from desktop Novium or refresh a linked account for full details.'
                          : 'Add achievements manually or sync from desktop Novium.',
                      compact: true,
                      actions: [
                        if (canRefresh)
                          NoviumButton(
                            label:
                                'Refresh from ${linkedAccount.provider.label}',
                            icon: Icons.sync_rounded,
                            compact: true,
                            loading: syncing,
                            onPressed: syncing ? null : () => _refresh(game),
                          ),
                        NoviumButton(
                          label: 'Add achievement',
                          icon: Icons.add_rounded,
                          compact: true,
                          variant: NoviumButtonVariant.secondary,
                          onPressed: () => _openAchievementEditor(game),
                        ),
                      ],
                    )
                  else if (filteredAchievements.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          _achQuery.isNotEmpty
                              ? 'No achievements match "$_achQuery".'
                              : (_filter == _AchievementFilter.unlocked
                                    ? 'No achievements unlocked yet.'
                                    : 'Every achievement is unlocked.'),
                          textAlign: TextAlign.center,
                          style: context.texts.bodySmall?.copyWith(
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (filteredAchievements.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.builder(
                itemCount: filteredAchievements.length,
                addRepaintBoundaries: true,
                addAutomaticKeepAlives: false,
                itemBuilder: (context, index) {
                  final achievement = filteredAchievements[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AchievementTile(
                      key: ValueKey(achievement.id),
                      achievement: achievement,
                      revealHidden: _revealHidden,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        store.toggleAchievement(game.id, achievement.id);
                      },
                      onLongPress: () => _openAchievementEditor(
                        game,
                        achievement: achievement,
                      ),
                    ),
                  );
                },
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 48),
              child: achievements.isNotEmpty
                  ? Center(
                      child: TextButton.icon(
                        onPressed: () => _openAchievementEditor(game),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Add achievement'),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: palette.surfaceHigh,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: palette.textMuted),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.labelSmall?.copyWith(
                fontSize: 10.5,
                color: palette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.game,
    required this.canRefresh,
    required this.linkedLabel,
    required this.syncing,
    required this.refreshStatus,
    required this.onRefresh,
    required this.onToggleFinished,
    required this.onLogPlaytime,
    required this.onEdit,
  });

  final Game game;
  final bool canRefresh;
  final String linkedLabel;
  final bool syncing;
  final String refreshStatus;
  final VoidCallback onRefresh;
  final VoidCallback onToggleFinished;
  final VoidCallback onLogPlaytime;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final summaryOnly = game.achievements.isEmpty && game.summaryTotal > 0;
    final isFinished = game.status == GameStatus.completed;
    return NoviumCard(
      padding: const EdgeInsets.all(15),
      borderRadius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Achievement progress',
                      style: context.texts.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      game.totalAchievements == 0
                          ? 'No achievements tracked yet'
                          : '${game.unlockedAchievements} of ${game.totalAchievements} unlocked${game.isPerfect ? ' · Perfect' : (isFinished ? ' · Finished' : '')}',
                      style: context.texts.bodySmall?.copyWith(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${game.completionPercent}%',
                style: context.texts.headlineSmall?.copyWith(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: game.isPerfect ? palette.success : palette.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GameProgressBar(
            value: game.completionRatio,
            height: 5,
            animate: true,
            colors: game.isPerfect ? [palette.success] : null,
          ),
          if (summaryOnly) ...[
            const SizedBox(height: 8),
            Text(
              'Imported summary counts. Re-sync from desktop Novium for the full checklist.',
              style: context.texts.bodySmall?.copyWith(
                color: palette.textMuted,
                fontSize: 11.5,
              ),
            ),
          ],
          if (refreshStatus.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              refreshStatus,
              style: context.texts.bodySmall?.copyWith(
                color: palette.accent,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canRefresh)
                NoviumButton(
                  label: syncing
                      ? 'Refreshing...'
                      : 'Refresh from $linkedLabel',
                  icon: Icons.sync_rounded,
                  compact: true,
                  loading: syncing,
                  onPressed: syncing ? null : onRefresh,
                ),
              NoviumButton(
                label: isFinished ? 'Finished' : 'Mark finished',
                icon: isFinished
                    ? Icons.check_circle_rounded
                    : Icons.check_circle_outline_rounded,
                compact: true,
                variant: isFinished
                    ? NoviumButtonVariant.secondary
                    : (canRefresh
                          ? NoviumButtonVariant.secondary
                          : NoviumButtonVariant.primary),
                onPressed: onToggleFinished,
              ),
              NoviumButton(
                label: 'Log playtime',
                icon: Icons.timer_outlined,
                compact: true,
                variant: NoviumButtonVariant.secondary,
                onPressed: onLogPlaytime,
              ),
              NoviumButton(
                label: 'Edit',
                icon: Icons.edit_outlined,
                compact: true,
                variant: NoviumButtonVariant.secondary,
                onPressed: onEdit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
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
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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
                  fontSize: 11.5,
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

class _PlaytimeSheet extends StatefulWidget {
  const _PlaytimeSheet({required this.game});

  final Game game;

  @override
  State<_PlaytimeSheet> createState() => _PlaytimeSheetState();
}

class _PlaytimeSheetState extends State<_PlaytimeSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _addCustom() {
    final minutes = int.tryParse(_controller.text.trim());
    if (minutes == null || minutes <= 0) return;
    Navigator.of(context).pop(minutes);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NoviumSheet(
      title: 'Log playtime',
      subtitle: widget.game.title,
      heightFactor: 0.62,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Currently ${formatPlaytime(widget.game.playtimeMinutes)} tracked.',
            style: context.texts.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final minutes in [15, 30, 60, 120, 180])
                NoviumButton(
                  label: minutes >= 60 ? '${minutes ~/ 60}h' : '${minutes}m',
                  icon: Icons.add_rounded,
                  compact: true,
                  variant: NoviumButtonVariant.secondary,
                  onPressed: () => Navigator.of(context).pop(minutes),
                ),
            ],
          ),
          const SheetLabel('Custom amount (minutes)'),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addCustom(),
                  decoration: const InputDecoration(
                    hintText: 'e.g. 45',
                    prefixIcon: Icon(Icons.timer_outlined),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              NoviumButton(
                label: 'Add',
                icon: Icons.check_rounded,
                onPressed: _addCustom,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AchievementEditorSheet extends StatefulWidget {
  const _AchievementEditorSheet({required this.game, this.achievement});

  final Game game;
  final Achievement? achievement;

  @override
  State<_AchievementEditorSheet> createState() =>
      _AchievementEditorSheetState();
}

class _AchievementEditorSheetState extends State<_AchievementEditorSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late bool _unlocked;
  bool _saving = false;

  bool get _isEditing => widget.achievement != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.achievement?.name ?? '',
    );
    _descriptionController = TextEditingController(
      text: widget.achievement?.description ?? '',
    );
    _unlocked = widget.achievement?.unlocked ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      showNoviumToast(context, 'Give the achievement a name.', error: true);
      return;
    }
    final store = StoreScope.of(context);
    setState(() => _saving = true);
    final now = DateTime.now().toUtc();
    final existing = widget.achievement;
    final achievement = existing == null
        ? Achievement(
            id: 'ach_${now.microsecondsSinceEpoch}',
            name: name,
            description: _descriptionController.text.trim(),
            unlocked: _unlocked,
            unlockedAt: _unlocked ? now : null,
          )
        : existing.copyWith(
            name: name,
            description: _descriptionController.text.trim(),
            unlocked: _unlocked,
            unlockedAt: _unlocked
                ? (existing.unlocked ? existing.unlockedAt ?? now : now)
                : null,
          );
    try {
      if (existing == null) {
        await store.addAchievement(widget.game.id, achievement);
      } else {
        await store.updateAchievement(widget.game.id, achievement);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showNoviumToast(context, store.describeError(error), error: true);
      }
    }
  }

  Future<void> _delete() async {
    if (_saving) return;
    final existing = widget.achievement;
    if (existing == null) return;
    final store = StoreScope.of(context);
    setState(() => _saving = true);
    try {
      await store.removeAchievement(widget.game.id, existing.id);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showNoviumToast(context, store.describeError(error), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NoviumSheet(
      title: _isEditing ? 'Edit achievement' : 'Add achievement',
      subtitle: widget.game.title,
      heightFactor: 0.68,
      footer: Row(
        children: [
          if (_isEditing)
            Expanded(
              child: NoviumButton(
                label: 'Delete',
                icon: Icons.delete_outline_rounded,
                variant: NoviumButtonVariant.danger,
                onPressed: _saving ? null : _delete,
              ),
            ),
          if (_isEditing) const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: NoviumButton(
              label: _isEditing ? 'Save' : 'Add achievement',
              icon: Icons.check_rounded,
              loading: _saving,
              onPressed: _save,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _nameController,
            autofocus: !_isEditing,
            decoration: const InputDecoration(
              labelText: 'Name',
              prefixIcon: Icon(Icons.emoji_events_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descriptionController,
            maxLines: 3,
            minLines: 2,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: palette.surfaceHigh,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Unlocked',
                        style: context.texts.titleSmall?.copyWith(fontSize: 13.5),
                      ),
                      Text(
                        _unlocked ? 'Marked as earned' : 'Still locked',
                        style: context.texts.bodySmall?.copyWith(
                          color: palette.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _unlocked,
                  onChanged: (value) => setState(() => _unlocked = value),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
