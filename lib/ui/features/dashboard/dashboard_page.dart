import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/game.dart';
import '../../../core/state/app_store.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../../core/theme/platform_style.dart';
import '../../widgets/achievement_tile.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/game_card.dart';
import '../../widgets/game_cover.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/novium_card.dart';
import '../../widgets/novium_toast.dart';
import '../../widgets/page_heading.dart';
import '../../widgets/sheet_scaffold.dart';
import '../../widgets/snapshot_dialogs.dart';
import '../game/add_edit_game_sheet.dart';
import '../game/game_detail_page.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.onNavigate});

  final ValueChanged<int> onNavigate;

  Future<void> _openAdd(BuildContext context) async {
    final id = await showAddEditGameSheet(context);
    if (id != null && context.mounted) {
      showNoviumToast(context, 'Game added to your library.', success: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final palette = context.palette;
    final games = store.games;
    final continueGames = store.continuePlaying;
    final shelfGames = continueGames.isNotEmpty
        ? continueGames.take(10).toList()
        : ([...games]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)))
              .take(10)
              .toList();

    // Avoid duplicating the same games back-to-back across the two top shelves.
    final primaryIds = shelfGames.take(6).map((g) => g.id).toSet();
    final rawAlmost = store.almostComplete;
    final dedupedAlmost = rawAlmost
        .where((g) => !primaryIds.contains(g.id))
        .take(10)
        .toList();
    final almostComplete = dedupedAlmost.isNotEmpty
        ? dedupedAlmost
        : rawAlmost.take(10).toList();

    final recentUnlocks = store.recentUnlocks.take(5).toList();
    final shelfHeight = _shelfHeight(context);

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
                    _DashboardHeader(
                      driveConnected: store.driveConnected,
                      needsReconnect: store.driveNeedsReconnect,
                      onCloudTap: () => onNavigate(2),
                    ),
                    const SizedBox(height: 16),
                    RepaintBoundary(child: _OverviewCard(store: store)),
                    const SizedBox(height: 20),
                    if (games.isEmpty)
                      EmptyState(
                        icon: Icons.videogame_asset_outlined,
                        title: 'Your collection starts here',
                        message:
                            'Sign in with Google to pull your desktop Novium library, add games manually, or import a JSON snapshot.',
                        actions: [
                          NoviumButton(
                            label: 'Google Drive sync',
                            icon: Icons.cloud_sync_rounded,
                            onPressed: () => onNavigate(2),
                          ),
                          NoviumButton(
                            label: 'Add a game',
                            icon: Icons.add_rounded,
                            variant: NoviumButtonVariant.secondary,
                            onPressed: () => _openAdd(context),
                          ),
                          NoviumButton(
                            label: 'Load demo library',
                            icon: Icons.sports_esports_outlined,
                            variant: NoviumButtonVariant.ghost,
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
                  ],
                ),
              ),
            ),
          ),
          if (games.isNotEmpty) ...[
            if (shelfGames.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionHeader(
                        title: continueGames.isNotEmpty
                            ? 'Continue playing'
                            : 'Recently updated',
                        trailing: TextButton(
                          onPressed: () => onNavigate(1),
                          child: const Text('All games'),
                        ),
                      ),
                      SizedBox(
                        height: shelfHeight,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: shelfGames.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(width: 11),
                          itemBuilder: (context, index) {
                            final game = shelfGames[index];
                            final heroTag = 'hero-continue-${game.id}';
                            return GameShelfCard(
                              game: game,
                              heroTag: heroTag,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => GameDetailPage(
                                    gameId: game.id,
                                    heroTag: heroTag,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (almostComplete.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionHeader(
                        title: 'Almost complete',
                        trailing: TextButton(
                          onPressed: () => onNavigate(1),
                          child: const Text('Library'),
                        ),
                      ),
                      SizedBox(
                        height: shelfHeight,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: almostComplete.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(width: 11),
                          itemBuilder: (context, index) {
                            final game = almostComplete[index];
                            final heroTag = 'hero-almost-${game.id}';
                            return GameShelfCard(
                              game: game,
                              heroTag: heroTag,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => GameDetailPage(
                                    gameId: game.id,
                                    heroTag: heroTag,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (recentUnlocks.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionHeader(title: 'Recent unlocks'),
                      for (final entry in recentUnlocks) ...[
                        AchievementTile(
                          achievement: entry.achievement,
                          gameTitle: entry.game.title,
                          showGameTitle: true,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  GameDetailPage(gameId: entry.game.id),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionHeader(title: 'Platforms'),
                    _PlatformBreakdownCard(store.platformCounts),
                  ],
                ),
              ),
            ),
          ] else
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }
}

double _shelfHeight(BuildContext context) {
  // Poster is 134x201 (2:3); title and meta lines grow with the text scale.
  final scaler = MediaQuery.textScalerOf(context);
  return 201 + 8 + scaler.scale(18) + 2 + scaler.scale(15) + 6 + 3 + 8;
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.driveConnected,
    required this.needsReconnect,
    required this.onCloudTap,
  });

  final bool driveConnected;
  final bool needsReconnect;
  final VoidCallback onCloudTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final statusColor = needsReconnect
        ? palette.warning
        : (driveConnected ? palette.success : palette.textMuted);
    final statusLabel = needsReconnect
        ? 'Reconnect'
        : (driveConnected ? 'Synced' : 'Cloud off');
    return Row(
      children: [
        const BrandMark(size: 30),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Novium',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.texts.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 17,
              color: palette.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Semantics(
          button: true,
          onTap: onCloudTap,
          label: needsReconnect
              ? 'Google Drive session expired. Open account settings to reconnect'
              : (driveConnected
                    ? 'Google Drive synced. Open account settings'
                    : 'Cloud sync off. Sign in with Google'),
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onCloudTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Center(
                  child: Ink(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: needsReconnect
                            ? palette.warning.withValues(alpha: 0.45)
                            : palette.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: statusColor,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          statusLabel,
                          style: context.texts.labelSmall?.copyWith(
                            fontSize: 11,
                            letterSpacing: 0.1,
                            color: needsReconnect
                                ? palette.warning
                                : (driveConnected
                                      ? palette.textPrimary
                                      : palette.textMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final totalGames = store.totalGames;
    final unlocked = store.unlockedAchievements;
    final totalAchievements = store.totalAchievements;
    final hasPlayedMetric = store.playedTrackedGamesCount > 0;
    final headlineLabel = hasPlayedMetric
        ? 'Played completion'
        : 'Overall completion';
    final percent = hasPlayedMetric
        ? store.playedAchievementCompletionPercent
        : store.overallCompletionPercent;
    final completion = hasPlayedMetric
        ? store.playedAchievementCompletion
        : store.overallCompletion;
    final completedGames = store.completedGames;
    final perfectGames = store.perfectGames;
    final totalMinutes = store.totalPlaytimeMinutes;
    final hoursText = totalMinutes <= 0
        ? '0h'
        : formatPlaytime(totalMinutes, compact: true);

    return NoviumCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            label:
                '$headlineLabel $percent percent, $unlocked of $totalAchievements achievements unlocked. Tap to view per-game breakdown',
            onTap: () => _openStatsBreakdown(
              context,
              store,
              initialTab: _StatsTab.achievements,
            ),
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _openStatsBreakdown(
                context,
                store,
                initialTab: _StatsTab.achievements,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      headlineLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.texts.labelMedium
                                          ?.copyWith(
                                            color: palette.textMuted,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 15,
                                    color: palette.textMuted,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '$percent%',
                                  style: context.texts.displayLarge?.copyWith(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w600,
                                    height: 1.0,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                totalAchievements == 0
                                    ? 'No achievements yet'
                                    : '$unlocked / $totalAchievements',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.texts.titleSmall?.copyWith(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                totalAchievements == 0
                                    ? 'Sync or add games'
                                    : (hasPlayedMetric
                                          ? 'unlocked · ${store.overallCompletionPercent}% overall'
                                          : 'achievements unlocked'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.texts.bodySmall?.copyWith(
                                  fontSize: 11,
                                  color: palette.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    GameProgressBar(value: completion, height: 5, animate: true),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Divider(color: palette.border, height: 1),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _StatCell(
                  value: '$totalGames',
                  label: 'Games',
                  onTap: () => _openStatsBreakdown(
                    context,
                    store,
                    initialTab: _StatsTab.achievements,
                  ),
                ),
              ),
              _VerticalHairline(color: palette.border),
              Expanded(
                child: _StatCell(
                  value: '$completedGames',
                  label: 'Finished',
                  onTap: () => _openStatsBreakdown(
                    context,
                    store,
                    initialTab: _StatsTab.finished,
                  ),
                ),
              ),
              _VerticalHairline(color: palette.border),
              Expanded(
                child: _StatCell(
                  value: '$perfectGames',
                  label: 'Perfect',
                  onTap: () => _openStatsBreakdown(
                    context,
                    store,
                    initialTab: _StatsTab.perfect,
                  ),
                ),
              ),
              _VerticalHairline(color: palette.border),
              Expanded(
                child: _StatCell(
                  value: hoursText,
                  label: 'Playtime',
                  onTap: () => _openStatsBreakdown(
                    context,
                    store,
                    initialTab: _StatsTab.playtime,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.value,
    required this.label,
    required this.onTap,
  });

  final String value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      label: '$label: $value. Open breakdown',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: context.texts.titleMedium?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.bodySmall?.copyWith(
                    fontSize: 10.5,
                    color: palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _StatsTab { playtime, achievements, finished, perfect }

Future<void> _openStatsBreakdown(
  BuildContext context,
  AppStore store, {
  required _StatsTab initialTab,
}) {
  return showNoviumSheet<void>(
    context,
    builder: (context) => _StatsBreakdownSheet(
      store: store,
      initialTab: initialTab,
    ),
  );
}

class _StatsBreakdownSheet extends StatefulWidget {
  const _StatsBreakdownSheet({
    required this.store,
    required this.initialTab,
  });

  final AppStore store;
  final _StatsTab initialTab;

  @override
  State<_StatsBreakdownSheet> createState() => _StatsBreakdownSheetState();
}

class _StatsBreakdownSheetState extends State<_StatsBreakdownSheet> {
  late _StatsTab _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final games = widget.store.games;
    final totalPlaytime = widget.store.totalPlaytimeMinutes;
    final totalUnlocked = widget.store.unlockedAchievements;
    final totalAch = widget.store.totalAchievements;

    late final List<Game> items;
    late final String subtitle;
    switch (_tab) {
      case _StatsTab.playtime:
        items = games.where((g) => g.playtimeMinutes > 0).toList()
          ..sort((a, b) => b.playtimeMinutes.compareTo(a.playtimeMinutes));
        subtitle = totalPlaytime == 0
            ? 'No playtime tracked yet.'
            : '${formatPlaytime(totalPlaytime)} across ${items.length} game${items.length == 1 ? '' : 's'}';
      case _StatsTab.achievements:
        items = games
            .where((g) => g.unlockedAchievements > 0 || g.totalAchievements > 0)
            .toList()
          ..sort((a, b) {
            final byUnlocked =
                b.unlockedAchievements.compareTo(a.unlockedAchievements);
            if (byUnlocked != 0) return byUnlocked;
            return b.completionPercent.compareTo(a.completionPercent);
          });
        final playedAvg = widget.store.playedTrackedGamesCount > 0
            ? ' · ${widget.store.playedAchievementCompletionPercent}% played avg'
            : '';
        subtitle = totalAch == 0
            ? 'No achievements tracked yet.'
            : '$totalUnlocked of $totalAch unlocked$playedAvg';
      case _StatsTab.finished:
        items = games
            .where((g) => g.status == GameStatus.completed || g.isPerfect)
            .toList()
          ..sort((a, b) => b.completionPercent.compareTo(a.completionPercent));
        final playedRatio = widget.store.playedOrFinishedGamesCount > 0
            ? ' · ${widget.store.finishedPlayedPercent}% of played'
            : '';
        subtitle =
            '${items.length} finished game${items.length == 1 ? '' : 's'}$playedRatio';
      case _StatsTab.perfect:
        items = games.where((g) => g.isPerfect).toList()
          ..sort((a, b) => b.totalAchievements.compareTo(a.totalAchievements));
        subtitle = '${items.length} 100% perfected game${items.length == 1 ? '' : 's'}';
    }

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return NoviumSheet(
      title: 'Library breakdown',
      subtitle: subtitle,
      heightFactor: 0.84,
      scrollableBody: false,
      pinnedHeader: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            _BreakdownChip(
              label: 'Playtime',
              selected: _tab == _StatsTab.playtime,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _tab = _StatsTab.playtime);
              },
            ),
            const SizedBox(width: 8),
            _BreakdownChip(
              label: 'Achievements',
              selected: _tab == _StatsTab.achievements,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _tab = _StatsTab.achievements);
              },
            ),
            const SizedBox(width: 8),
            _BreakdownChip(
              label: 'Finished',
              selected: _tab == _StatsTab.finished,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _tab = _StatsTab.finished);
              },
            ),
            const SizedBox(width: 8),
            _BreakdownChip(
              label: 'Perfect',
              selected: _tab == _StatsTab.perfect,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _tab = _StatsTab.perfect);
              },
            ),
          ],
        ),
      ),
      child: items.isEmpty
          ? Center(
              child: Padding(
                padding: EdgeInsets.fromLTRB(24, 24, 24, bottomInset + 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bar_chart_rounded,
                      size: 30,
                      color: palette.textMuted.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No games in this category yet.',
                      textAlign: TextAlign.center,
                      style: context.texts.bodyMedium?.copyWith(
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset + 20),
              physics: const BouncingScrollPhysics(),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final game = items[index];
                return _BreakdownGameRow(
                  rank: index + 1,
                  game: game,
                  tab: _tab,
                  totalPlaytime: totalPlaytime,
                  totalUnlocked: totalUnlocked,
                  onTap: () {
                    final gameId = game.id;
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => GameDetailPage(gameId: gameId),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

class _BreakdownChip extends StatelessWidget {
  const _BreakdownChip({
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
      child: Material(
        color: selected ? palette.accent : palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: selected ? palette.accent : palette.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: context.texts.labelMedium?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? inkOn(palette.accent)
                        : palette.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BreakdownGameRow extends StatelessWidget {
  const _BreakdownGameRow({
    required this.rank,
    required this.game,
    required this.tab,
    required this.totalPlaytime,
    required this.totalUnlocked,
    required this.onTap,
  });

  final int rank;
  final Game game;
  final _StatsTab tab;
  final int totalPlaytime;
  final int totalUnlocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    late final String primaryMetric;
    late final String shareText;
    late final double barRatio;

    switch (tab) {
      case _StatsTab.playtime:
        final pct = totalPlaytime > 0
            ? (game.playtimeMinutes / totalPlaytime * 100)
            : 0.0;
        primaryMetric = formatPlaytime(game.playtimeMinutes);
        shareText = pct >= 1
            ? '${pct.round()}% of total'
            : '<1% of total';
        barRatio = totalPlaytime > 0
            ? (game.playtimeMinutes / totalPlaytime).clamp(0.0, 1.0)
            : 0.0;
      case _StatsTab.achievements:
        final sharePct = totalUnlocked > 0
            ? (game.unlockedAchievements / totalUnlocked * 100)
            : 0.0;
        primaryMetric =
            '${game.unlockedAchievements}/${game.totalAchievements}';
        shareText = game.unlockedAchievements > 0 && totalUnlocked > 0
            ? '${game.completionPercent}% · ${sharePct >= 1 ? '${sharePct.round()}%' : '<1%'} of unlocked'
            : '${game.completionPercent}%';
        barRatio = game.completionRatio;
      case _StatsTab.finished:
      case _StatsTab.perfect:
        primaryMetric = '${game.completionPercent}%';
        shareText = game.hasAchievements
            ? '${game.unlockedAchievements}/${game.totalAchievements}${game.playtimeMinutes > 0 ? ' · ${formatPlaytime(game.playtimeMinutes)}' : ''}'
            : formatPlaytime(game.playtimeMinutes);
        barRatio = game.completionRatio;
    }

    final isFinishedRow =
        tab == _StatsTab.finished || game.isPerfect;

    return RepaintBoundary(
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    '$rank',
                    textAlign: TextAlign.center,
                    style: context.texts.labelSmall?.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: rank <= 3
                          ? palette.textPrimary
                          : palette.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 38,
                  height: 54,
                  child: GameCover(
                    game: game,
                    borderRadius: 6,
                    variant: GameCoverVariant.poster,
                  ),
                ),
                const SizedBox(width: 11),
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
                              style: context.texts.titleSmall?.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (isFinishedRow) ...[
                            Icon(
                              Icons.check_rounded,
                              size: 13,
                              color: palette.success,
                            ),
                            const SizedBox(width: 3),
                          ],
                          Text(
                            primaryMetric,
                            style: context.texts.titleSmall?.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isFinishedRow
                                  ? palette.success
                                  : palette.textPrimary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        shareText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.bodySmall?.copyWith(
                          fontSize: 11.5,
                          color: palette.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 7),
                      GameProgressBar(
                        value: barRatio,
                        height: 3,
                        colors: isFinishedRow ? [palette.success] : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: palette.textMuted.withValues(alpha: 0.7),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VerticalHairline extends StatelessWidget {
  const _VerticalHairline({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 26, color: color);
  }
}

class _PlatformBreakdownCard extends StatelessWidget {
  const _PlatformBreakdownCard(this.counts);

  final Map<GamePlatform, int> counts;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxCount = entries.isEmpty ? 1 : entries.first.value;
    return NoviumCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const SizedBox(height: 11),
            Row(
              children: [
                Icon(
                  entries[i].key.icon,
                  size: 15,
                  color: entries[i].key.color,
                ),
                const SizedBox(width: 9),
                Expanded(
                  flex: 3,
                  child: Text(
                    entries[i].key.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.titleSmall?.copyWith(fontSize: 12.5),
                  ),
                ),
                Expanded(
                  flex: 5,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 4.5,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: entries[i].value / maxCount,
                              heightFactor: 1.0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: entries[i].key.color,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 26),
                  child: Text(
                    '${entries[i].value}',
                    textAlign: TextAlign.right,
                    style: context.texts.labelMedium?.copyWith(
                      color: palette.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
