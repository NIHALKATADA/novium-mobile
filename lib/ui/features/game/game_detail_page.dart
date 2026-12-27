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
import '../../widgets/progress_ring.dart';
import '../../widgets/sheet_scaffold.dart';
import 'add_edit_game_sheet.dart';

enum _AchievementFilter { all, unlocked, locked }

class GameDetailPage extends StatefulWidget {
  const GameDetailPage({super.key, required this.gameId});

  final String gameId;

  @override
  State<GameDetailPage> createState() => _GameDetailPageState();
}

class _GameDetailPageState extends State<GameDetailPage> {
  _AchievementFilter _filter = _AchievementFilter.all;
  String _refreshStatus = '';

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
          padding: const EdgeInsets.all(20),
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
    final filteredAchievements = switch (_filter) {
      _AchievementFilter.all => achievements,
      _AchievementFilter.unlocked =>
        achievements.where((a) => a.unlocked).toList(),
      _AchievementFilter.locked =>
        achievements.where((a) => !a.unlocked).toList(),
    };

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverAppBar(
            expandedHeight: 310,
            pinned: true,
            stretch: true,
            backgroundColor: palette.bg,
            surfaceTintColor: Colors.transparent,
            leadingWidth: 62,
            leading: Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Center(
                child: CircleIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Back',
                  background: Colors.black.withValues(alpha: 0.45),
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: CircleIconButton(
                    icon: Icons.edit_rounded,
                    tooltip: 'Edit game',
                    background: Colors.black.withValues(alpha: 0.45),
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
                    background: Colors.black.withValues(alpha: 0.45),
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
                  Hero(
                    tag: 'cover-${game.id}',
                    child: GameCover(
                      game: game,
                      borderRadius: 0,
                      showPlatformGlow: false,
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.35),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.25),
                          palette.bg,
                        ],
                        stops: const [0.0, 0.32, 0.7, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 80),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(game.title, style: context.texts.headlineLarge),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      PlatformBadge(
                        platform: game.platform,
                        detail: game.platformDetail,
                      ),
                      StatusPill(status: game.status),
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
                  const SizedBox(height: 12),
                  _InteractiveRating(
                    rating: game.rating,
                    onChanged: (value) async {
                      await store.setGameRating(game.id, value);
                    },
                  ),
                  if (game.notes.trim().isNotEmpty) ...[
                    const SizedBox(height: 14),
                    NoviumCard(
                      padding: const EdgeInsets.all(15),
                      borderRadius: 18,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.sticky_note_2_outlined,
                            size: 18,
                            color: palette.accent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              game.notes,
                              style: context.texts.bodyMedium?.copyWith(
                                color: palette.textSecondary,
                                fontSize: 13.5,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (game.tags.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        for (final tag in game.tags)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: palette.accent.withValues(alpha: 0.09),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: palette.accent.withValues(alpha: 0.2),
                              ),
                            ),
                            child: Text(
                              '#$tag',
                              style: context.texts.labelSmall?.copyWith(
                                fontSize: 10.5,
                                letterSpacing: 0.2,
                                color: palette.accent,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  _ProgressCard(
                    game: game,
                    canRefresh: canRefresh,
                    linkedLabel: linkedAccount?.provider.label ?? '',
                    syncing: syncing,
                    refreshStatus: _refreshStatus,
                    onRefresh: () => _refresh(game),
                    onLogPlaytime: () => _logPlaytime(game),
                    onEdit: () => _edit(game),
                  ),
                  const SizedBox(height: 24),
                  SectionHeader(
                    title: 'Achievements',
                    subtitle: game.totalAchievements == 0
                        ? 'No achievements tracked'
                        : '${game.unlockedAchievements} of ${game.totalAchievements} unlocked',
                    trailing: CircleIconButton(
                      icon: Icons.add_rounded,
                      tooltip: 'Add achievement',
                      onTap: () => _openAchievementEditor(game),
                    ),
                  ),
                  if (achievements.isNotEmpty) ...[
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
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: 'Unlocked (${game.unlockedAchievements})',
                            selected: _filter == _AchievementFilter.unlocked,
                            onTap: () => setState(
                              () => _filter = _AchievementFilter.unlocked,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _FilterChip(
                            label:
                                'Locked (${achievements.length - game.unlockedAchievements})',
                            selected: _filter == _AchievementFilter.locked,
                            onTap: () => setState(
                              () => _filter = _AchievementFilter.locked,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (achievements.isEmpty)
                    EmptyState(
                      icon: Icons.emoji_events_outlined,
                      title: 'No achievement checklist yet',
                      message: game.summaryTotal > 0
                          ? 'Imported progress shows ${game.summaryUnlocked} of ${game.summaryTotal} unlocked. Refresh from the linked account to load the full checklist.'
                          : 'Add achievements manually or link Steam / RetroAchievements to sync them automatically.',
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
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          _filter == _AchievementFilter.unlocked
                              ? 'No achievements unlocked yet. Keep going!'
                              : 'Every achievement is unlocked. Nice work!',
                          textAlign: TextAlign.center,
                          style: context.texts.bodySmall?.copyWith(
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    )
                  else
                    for (final achievement in filteredAchievements) ...[
                      AchievementTile(
                        key: ValueKey(achievement.id),
                        achievement: achievement,
                        onTap: () =>
                            store.toggleAchievement(game.id, achievement.id),
                        onLongPress: () => _openAchievementEditor(
                          game,
                          achievement: achievement,
                        ),
                      ),
                      const SizedBox(height: 9),
                    ],
                  if (achievements.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton.icon(
                        onPressed: () => _openAchievementEditor(game),
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: const Text('Add achievement'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: palette.surfaceHigh.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: palette.textMuted),
          const SizedBox(width: 5),
          Text(
            label,
            style: context.texts.labelSmall?.copyWith(
              fontSize: 10.5,
              letterSpacing: 0.2,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _InteractiveRating extends StatelessWidget {
  const _InteractiveRating({required this.rating, required this.onChanged});

  final double? rating;
  final ValueChanged<double?> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        for (var i = 1; i <= 5; i++)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () =>
                onChanged(rating == i.toDouble() ? null : i.toDouble()),
            child: Padding(
              padding: const EdgeInsets.only(right: 3, top: 2, bottom: 2),
              child: Icon(
                rating == null
                    ? Icons.star_outline_rounded
                    : (rating! >= i - 0.25
                          ? Icons.star_rounded
                          : (rating! >= i - 0.75
                                ? Icons.star_half_rounded
                                : Icons.star_outline_rounded)),
                size: 21,
                color: rating == null || rating! < i - 0.75
                    ? palette.textMuted
                    : palette.warning,
              ),
            ),
          ),
        const SizedBox(width: 6),
        Text(
          rating == null
              ? 'Rate this game'
              : '${rating!.toStringAsFixed(rating! % 1 == 0 ? 0 : 1)} / 5',
          style: context.texts.bodySmall?.copyWith(
            color: palette.textMuted,
            fontSize: 12,
          ),
        ),
      ],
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
    required this.onLogPlaytime,
    required this.onEdit,
  });

  final Game game;
  final bool canRefresh;
  final String linkedLabel;
  final bool syncing;
  final String refreshStatus;
  final VoidCallback onRefresh;
  final VoidCallback onLogPlaytime;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final summaryOnly = game.achievements.isEmpty && game.summaryTotal > 0;
    return NoviumCard(
      padding: const EdgeInsets.all(18),
      borderRadius: 24,
      borderColor: palette.accent.withValues(alpha: 0.18),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(palette.surface, palette.accent, 0.12)!,
          palette.surface,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProgressRing(
                value: game.completionRatio,
                size: 92,
                strokeWidth: 8,
                colors: game.isPerfect
                    ? [palette.success, palette.accent2]
                    : null,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${game.completionPercent}%',
                      style: context.texts.titleLarge?.copyWith(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'unlocked',
                      style: context.texts.bodySmall?.copyWith(
                        fontSize: 9,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Achievement progress',
                      style: context.texts.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      game.totalAchievements == 0
                          ? 'No achievements tracked yet'
                          : '${game.unlockedAchievements} of ${game.totalAchievements} unlocked${game.isPerfect ? ' - perfect!' : ''}',
                      style: context.texts.bodySmall?.copyWith(
                        color: palette.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                    if (summaryOnly) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Imported summary counts. Refresh the linked account to load individual achievements.',
                        style: context.texts.bodySmall?.copyWith(
                          color: palette.textMuted,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                    if (canRefresh && linkedLabel.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(
                            Icons.link_rounded,
                            size: 12,
                            color: palette.accent2,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Linked to $linkedLabel',
                              overflow: TextOverflow.ellipsis,
                              style: context.texts.labelSmall?.copyWith(
                                fontSize: 10.5,
                                letterSpacing: 0.1,
                                color: palette.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (refreshStatus.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              refreshStatus,
              style: context.texts.bodySmall?.copyWith(
                color: palette.accent2,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 14),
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
                label: 'Log playtime',
                icon: Icons.timer_outlined,
                compact: true,
                variant: canRefresh
                    ? NoviumButtonVariant.secondary
                    : NoviumButtonVariant.primary,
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? palette.accent.withValues(alpha: 0.16)
              : palette.surfaceHigh.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(999),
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
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? palette.textPrimary : palette.textSecondary,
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
            spacing: 10,
            runSpacing: 10,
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
    if (existing == null) {
      await store.addAchievement(widget.game.id, achievement);
    } else {
      await store.updateAchievement(widget.game.id, achievement);
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final existing = widget.achievement;
    if (existing == null) return;
    final store = StoreScope.of(context);
    await store.removeAchievement(widget.game.id, existing.id);
    if (mounted) Navigator.of(context).pop();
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
              color: palette.surfaceHigh.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(16),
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
                        style: context.texts.titleSmall?.copyWith(fontSize: 14),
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
