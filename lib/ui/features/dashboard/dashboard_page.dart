import 'package:material_ui/material_ui.dart';

import '../../../core/models/game.dart';
import '../../../core/state/app_store.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../../core/theme/platform_style.dart';
import '../../widgets/achievement_tile.dart';
import '../../widgets/animated_entrance.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/game_card.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/novium_card.dart';
import '../../widgets/novium_toast.dart';
import '../../widgets/page_heading.dart';
import '../../widgets/progress_ring.dart';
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
        ? continueGames.take(8).toList()
        : ([...games]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)))
              .take(8)
              .toList();
    final almostComplete = store.almostComplete.take(8).toList();
    final recentUnlocks = store.recentUnlocks.take(5).toList();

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
                  _DashboardHeader(
                    driveConnected: store.driveConnected,
                    onCloudTap: () => onNavigate(2),
                  ),
                  const SizedBox(height: 20),
                  AnimatedEntrance(child: _HeroProgressCard(store: store)),
                  const SizedBox(height: 14),
                  AnimatedEntrance(
                    index: 1,
                    child: Row(
                      children: [
                        Expanded(
                          child: _QuickAction(
                            icon: Icons.add_rounded,
                            label: 'Add game',
                            accent: palette.accent,
                            onTap: () => _openAdd(context),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _QuickAction(
                            icon: Icons.cloud_sync_rounded,
                            label: 'Account',
                            accent: palette.accent2,
                            onTap: () => onNavigate(2),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _QuickAction(
                            icon: Icons.file_download_outlined,
                            label: 'Import',
                            accent: palette.accent3,
                            onTap: () => showImportSnapshotDialog(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (games.isEmpty)
                    AnimatedEntrance(
                      index: 2,
                      child: EmptyState(
                        icon: Icons.auto_awesome_rounded,
                        title: 'Your collection starts here',
                        message: 'Add games manually, sync your library with Google Drive, or import a Novium snapshot to bring your collection with you.',
                        actions: [
                          NoviumButton(
                            label: 'Add a game',
                            icon: Icons.add_rounded,
                            onPressed: () => _openAdd(context),
                          ),
                          NoviumButton(
                            label: 'Google Drive sync',
                            icon: Icons.cloud_sync_rounded,
                            variant: NoviumButtonVariant.secondary,
                            onPressed: () => onNavigate(2),
                          ),
                          NoviumButton(
                            label: 'Load demo library',
                            icon: Icons.auto_awesome_rounded,
                            variant: NoviumButtonVariant.ghost,
                            onPressed: () async {
                              await store.loadDemoData();
                              if (context.mounted) {
                                showNoviumToast(
                                  context,
                                  'Demo library loaded. Explore away!',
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
                ],
              ),
            ),
          ),
        ),
        if (games.isNotEmpty) ...[
          if (shelfGames.isNotEmpty)
            SliverToBoxAdapter(
              child: AnimatedEntrance(
                index: 2,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionHeader(
                        title: continueGames.isNotEmpty
                            ? 'Continue playing'
                            : 'Recently updated',
                        subtitle: continueGames.isNotEmpty
                            ? 'Jump back into your active games'
                            : 'Your latest additions',
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                      ),
                      SizedBox(
                        height: 264,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          itemCount: shelfGames.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (context, index) {
                            final game = shelfGames[index];
                            return GameShelfCard(
                              game: game,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      GameDetailPage(gameId: game.id),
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
            ),
          if (almostComplete.isNotEmpty)
            SliverToBoxAdapter(
              child: AnimatedEntrance(
                index: 3,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionHeader(
                        title: 'Almost complete',
                        subtitle: 'A few unlocks away from perfection',
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                        trailing: TextButton(
                          onPressed: () => onNavigate(1),
                          child: const Text('Library'),
                        ),
                      ),
                      SizedBox(
                        height: 264,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          itemCount: almostComplete.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (context, index) {
                            final game = almostComplete[index];
                            return GameShelfCard(
                              game: game,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      GameDetailPage(gameId: game.id),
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
            ),
          if (recentUnlocks.isNotEmpty)
            SliverToBoxAdapter(
              child: AnimatedEntrance(
                index: 4,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionHeader(
                        title: 'Recent unlocks',
                        subtitle: 'Your latest achievements',
                      ),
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
                        const SizedBox(height: 9),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: AnimatedEntrance(
              index: 5,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionHeader(
                      title: 'Platform breakdown',
                      subtitle: 'Where your games live',
                    ),
                    _PlatformBreakdownCard(store.platformCounts),
                  ],
                ),
              ),
            ),
          ),
        ] else
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.driveConnected,
    required this.onCloudTap,
  });

  final bool driveConnected;
  final VoidCallback onCloudTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        const BrandMark(size: 34),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GradientText(
                'NOVIUM',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.2,
                  fontSize: 19,
                ),
              ),
              Text(
                'Achievement tracker',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.bodySmall?.copyWith(
                  color: palette.textMuted,
                  fontSize: 11,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Semantics(
          button: true,
          label: driveConnected
              ? 'Google Drive synced. Open account settings'
              : 'Cloud sync off. Sign in with Google',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: onCloudTap,
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: palette.surfaceHigh.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      driveConnected
                          ? Icons.cloud_done_rounded
                          : Icons.cloud_off_rounded,
                      size: 15,
                      color: driveConnected
                          ? palette.success
                          : palette.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      driveConnected ? 'Drive synced' : 'Cloud off',
                      style: context.texts.labelSmall?.copyWith(
                        fontSize: 10.5,
                        letterSpacing: 0.2,
                        color: driveConnected
                            ? palette.success
                            : palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroProgressCard extends StatelessWidget {
  const _HeroProgressCard({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final int totalGames = store.totalGames;
    final int unlocked = store.unlockedAchievements;
    final int totalAchievements = store.totalAchievements;
    final int percent = store.overallCompletionPercent;
    final double completion = store.overallCompletion;
    final int completedGames = store.completedGames;
    final double hours = store.totalPlaytimeHours;
    final String hoursText = hours >= 100
        ? hours.round().toString()
        : hours.toStringAsFixed(1);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(palette.surface, palette.accent, 0.18)!,
            palette.surface,
            Color.lerp(palette.surface, palette.accent2, 0.09)!,
          ],
        ),
        border: Border.all(color: palette.accent.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: palette.accent.withValues(alpha: 0.12),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Stack(
          children: [
            Positioned(
              right: -50,
              top: -60,
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      palette.accent.withValues(alpha: 0.22),
                      palette.accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'OVERALL COMPLETION',
                          style: context.texts.labelSmall?.copyWith(
                            color: palette.accent,
                            letterSpacing: 1.35,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '$percent%',
                              style: context.texts.displayLarge?.copyWith(
                                fontSize: 42,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                totalAchievements == 0
                                    ? 'ready to track'
                                    : 'of achievements',
                                style: context.texts.bodySmall?.copyWith(
                                  color: palette.textMuted,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          totalAchievements == 0
                              ? 'Add a game with achievements to see live progress.'
                              : '$unlocked of $totalAchievements achievements unlocked',
                          style: context.texts.bodyMedium?.copyWith(
                            color: palette.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _HeroMiniStat(
                              icon: Icons.videogame_asset_rounded,
                              label: '$totalGames games',
                            ),
                            _HeroMiniStat(
                              icon: Icons.workspace_premium_rounded,
                              label: '$completedGames finished',
                            ),
                            _HeroMiniStat(
                              icon: Icons.schedule_rounded,
                              label: '$hoursText h played',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ProgressRing(
                    value: completion,
                    size: 108,
                    strokeWidth: 9,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$percent%',
                          style: context.texts.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 21,
                          ),
                        ),
                        Text(
                          'complete',
                          style: context.texts.bodySmall?.copyWith(
                            fontSize: 9.5,
                            color: palette.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroMiniStat extends StatelessWidget {
  const _HeroMiniStat({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: palette.surfaceHigh.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: palette.textSecondary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.labelSmall?.copyWith(
                color: palette.textSecondary,
                fontSize: 10.5,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NoviumCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
      borderRadius: 18,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 15, color: accent),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                maxLines: 1,
                style: context.texts.titleSmall?.copyWith(
                  fontSize: 12,
                  letterSpacing: -0.1,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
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
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const SizedBox(height: 13),
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: entries[i].key.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    entries[i].key.icon,
                    size: 15,
                    color: entries[i].key.color,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: Text(
                    entries[i].key.label,
                    style: context.texts.titleSmall?.copyWith(fontSize: 13),
                  ),
                ),
                Expanded(
                  flex: 5,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 6,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(
                            color: palette.surfaceHigh.withValues(alpha: 0.8),
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: entries[i].value / maxCount,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: entries[i].key.color,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 24,
                  child: Text(
                    '${entries[i].value}',
                    textAlign: TextAlign.right,
                    style: context.texts.labelMedium?.copyWith(
                      color: palette.textSecondary,
                      fontWeight: FontWeight.w800,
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
