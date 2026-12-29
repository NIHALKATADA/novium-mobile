import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/game.dart';
import '../../../core/services/media_cache_service.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../../core/theme/platform_style.dart';
import '../../../core/utils/json_utils.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/novium_toast.dart';
import '../../widgets/sheet_scaffold.dart';

Future<String?> showAddEditGameSheet(BuildContext context, {Game? game}) {
  final store = StoreScope.of(context);
  final initialPlatform = GamePlatform.fromId(store.settings.defaultPlatformId);
  return showNoviumSheet<String>(
    context,
    builder: (_) =>
        _AddEditGameSheet(existing: game, initialPlatform: initialPlatform),
  );
}

class _AchievementDraft {
  _AchievementDraft({
    required this.id,
    required this.nameController,
    required this.descriptionController,
    required this.unlocked,
    this.original,
  });

  final String id;
  final TextEditingController nameController;
  final TextEditingController descriptionController;
  bool unlocked;
  final Achievement? original;

  void dispose() {
    nameController.dispose();
    descriptionController.dispose();
  }
}

class _AddEditGameSheet extends StatefulWidget {
  const _AddEditGameSheet({this.existing, required this.initialPlatform});

  final Game? existing;
  final GamePlatform initialPlatform;

  @override
  State<_AddEditGameSheet> createState() => _AddEditGameSheetState();
}

class _AddEditGameSheetState extends State<_AddEditGameSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _platformDetailController;
  late final TextEditingController _coverUrlController;
  late final TextEditingController _playtimeController;
  late final TextEditingController _tagsController;
  late final TextEditingController _notesController;
  late final TextEditingController _developerController;
  late GamePlatform _platform;
  late GameStatus _status;
  late final List<_AchievementDraft> _drafts;
  bool _saving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _platformDetailController = TextEditingController(
      text: existing?.platformDetail ?? '',
    );
    final existingCover = existing?.coverUrl ?? '';
    _coverUrlController = TextEditingController(
      text:
          (existingCover.startsWith('data:image/') ||
              existingCover.startsWith(MediaCacheService.schemePrefix))
          ? ''
          : existingCover,
    );
    final hours = (existing?.playtimeMinutes ?? 0) / 60.0;
    _playtimeController = TextEditingController(
      text: existing == null || existing.playtimeMinutes == 0
          ? ''
          : (hours == hours.roundToDouble()
                ? hours.round().toString()
                : hours.toStringAsFixed(1)),
    );
    _tagsController = TextEditingController(
      text: existing?.tags.join(', ') ?? '',
    );
    _notesController = TextEditingController(text: existing?.notes ?? '');
    _developerController = TextEditingController(
      text: existing?.developer ?? '',
    );
    _platform = existing?.platform ?? widget.initialPlatform;
    _status = existing?.status ?? GameStatus.backlog;
    _drafts = (existing?.achievements ?? const <Achievement>[])
        .map(
          (achievement) => _AchievementDraft(
            id: achievement.id,
            nameController: TextEditingController(text: achievement.name),
            descriptionController: TextEditingController(
              text: achievement.description,
            ),
            unlocked: achievement.unlocked,
            original: achievement,
          ),
        )
        .toList();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _platformDetailController.dispose();
    _coverUrlController.dispose();
    _playtimeController.dispose();
    _tagsController.dispose();
    _notesController.dispose();
    _developerController.dispose();
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  void _addAchievementDraft() {
    final now = DateTime.now().microsecondsSinceEpoch;
    setState(() {
      _drafts.add(
        _AchievementDraft(
          id: 'ach_${now}_${_drafts.length}',
          nameController: TextEditingController(),
          descriptionController: TextEditingController(),
          unlocked: false,
        ),
      );
    });
  }

  void _removeDraft(int index) {
    final draft = _drafts.removeAt(index);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => draft.dispose());
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final store = StoreScope.of(context);
    final now = DateTime.now().toUtc();
    final existing = widget.existing;

    final hours =
        double.tryParse(_playtimeController.text.trim().replaceAll(',', '.')) ??
        0;
    final playtimeMinutes = (hours.clamp(0, 100000) * 60).round();
    final tags = _tagsController.text
        .split(',')
        .map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty)
        .toSet()
        .toList();

    final achievements = <Achievement>[];
    for (final draft in _drafts) {
      final name = draft.nameController.text.trim();
      final description = draft.descriptionController.text.trim();
      if (name.isEmpty && description.isEmpty) continue;
      final original = draft.original;
      final wasUnlocked = original?.unlocked ?? false;
      final unlockedAt = draft.unlocked
          ? (wasUnlocked ? original?.unlockedAt ?? now : now)
          : null;
      final base =
          original ??
          Achievement(
            id: draft.id.isEmpty
                ? 'ach_${now.microsecondsSinceEpoch}_${achievements.length}'
                : draft.id,
            name: name.isEmpty
                ? 'Achievement ${achievements.length + 1}'
                : name,
          );
      achievements.add(
        base.copyWith(
          name: name.isEmpty ? 'Achievement ${achievements.length + 1}' : name,
          description: description,
          unlocked: draft.unlocked,
          unlockedAt: unlockedAt,
        ),
      );
    }

    final enteredCover = _coverUrlController.text.trim();
    final existingCover = existing?.coverUrl ?? '';
    final preserveLocalCover =
        existingCover.startsWith('data:image/') ||
        existingCover.startsWith(MediaCacheService.schemePrefix);
    final resolvedCover = enteredCover.isNotEmpty
        ? enteredCover
        : (preserveLocalCover ? existingCover : null);

    final Game game;
    if (existing != null) {
      game = existing.copyWith(
        title: _titleController.text.trim(),
        platform: _platform,
        platformDetail: _platformDetailController.text.trim(),
        status: _status,
        coverUrl: resolvedCover,
        playtimeMinutes: playtimeMinutes,
        notes: _notesController.text.trim(),
        tags: tags,
        updatedAt: now,
        developer: _developerController.text.trim(),
        achievements: achievements,
        summaryTotal: achievements.length,
        summaryUnlocked: achievements.where((a) => a.unlocked).length,
      );
    } else {
      game = Game(
        id: 'game_${now.microsecondsSinceEpoch}',
        title: _titleController.text.trim(),
        platform: _platform,
        platformDetail: _platformDetailController.text.trim(),
        status: _status,
        coverUrl: resolvedCover,
        playtimeMinutes: playtimeMinutes,
        notes: _notesController.text.trim(),
        tags: tags,
        addedAt: now,
        updatedAt: now,
        developer: _developerController.text.trim(),
        achievements: achievements,
        summaryTotal: achievements.length,
        summaryUnlocked: achievements.where((a) => a.unlocked).length,
      );
    }

    setState(() => _saving = true);
    try {
      if (existing != null) {
        await store.updateGame(game);
      } else {
        await store.addGame(game);
      }
      if (mounted) Navigator.of(context).pop(game.id);
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showNoviumToast(context, store.describeError(error), error: true);
      }
    }
  }

  bool get _hasUnsavedChanges {
    final existing = widget.existing;
    if (existing == null) {
      return _titleController.text.trim().isNotEmpty ||
          _coverUrlController.text.trim().isNotEmpty ||
          _playtimeController.text.trim().isNotEmpty ||
          _notesController.text.trim().isNotEmpty ||
          _drafts.isNotEmpty;
    }
    return _titleController.text.trim() != existing.title ||
        _platform != existing.platform ||
        _status != existing.status ||
        _notesController.text.trim() != existing.notes ||
        _developerController.text.trim() != existing.developer ||
        _tagsController.text.trim() != existing.tags.join(', ');
  }

  Future<void> _confirmDiscard() async {
    if (_saving) return;
    if (!_hasUnsavedChanges) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard changes?'),
        content: Text(
          'Your unsaved edits for this game will be lost.',
          style: dialogContext.texts.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep editing'),
          ),
          NoviumButton(
            label: 'Discard',
            compact: true,
            variant: NoviumButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final previewUrl = safeImageUrl(_coverUrlController.text.trim());
    return PopScope(
      canPop: !_hasUnsavedChanges && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: NoviumSheet(
        title: _isEditing ? 'Edit game' : 'Add a game',
        subtitle: _isEditing
            ? 'Update details, progress or achievements.'
            : 'Track a game manually or keep it ready for sync.',
        footer: Row(
          children: [
            Expanded(
              child: NoviumButton(
                label: 'Cancel',
                variant: NoviumButtonVariant.secondary,
                onPressed: _saving ? null : _confirmDiscard,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: NoviumButton(
                label: _isEditing ? 'Save changes' : 'Add to library',
                icon: Icons.check_rounded,
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ),
          ],
        ),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _titleController,
                textInputAction: TextInputAction.next,
                autofocus: !_isEditing,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'e.g. Elden Ring',
                  prefixIcon: Icon(Icons.videogame_asset_rounded),
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Give this game a title.'
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<GamePlatform>(
                initialValue: _platform,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Platform',
                  prefixIcon: Icon(Icons.devices_other_rounded),
                ),
                dropdownColor: palette.surfaceHigh,
                borderRadius: BorderRadius.circular(16),
                items: GamePlatform.values
                    .map(
                      (platform) => DropdownMenuItem(
                        value: platform,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(platform.icon, size: 16, color: platform.color),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                platform.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _platform = value);
                },
              ),
              const SizedBox(height: 12),
              Text(
                'Status',
                style: context.texts.labelMedium?.copyWith(
                  color: palette.textSecondary,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final status in GameStatus.values)
                    _StatusChoiceChip(
                      status: status,
                      selected: _status == status,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _status = status);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _platformDetailController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Platform detail (optional)',
                  hintText: 'Console, storefront or emulator',
                  prefixIcon: Icon(Icons.tune_rounded),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _coverUrlController,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Cover image URL (optional)',
                        hintText: 'https://...',
                        prefixIcon: Icon(Icons.image_rounded),
                      ),
                      validator: (value) {
                        final trimmed = value?.trim() ?? '';
                        if (trimmed.isEmpty) return null;
                        if (trimmed.length > 2048) {
                          return 'Cover URL is too long.';
                        }
                        final uri = Uri.tryParse(trimmed);
                        if (uri == null ||
                            (uri.scheme != 'https' && uri.scheme != 'http') ||
                            uri.host.isEmpty) {
                          return 'Enter a valid http:// or https:// image URL.';
                        }
                        return null;
                      },
                    ),
                  ),
                  if (previewUrl != null) ...[
                    const SizedBox(width: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: 40,
                        height: 58,
                        decoration: BoxDecoration(
                          color: palette.surfaceHigh,
                          border: Border.all(color: palette.border),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Image.network(
                          previewUrl,
                          fit: BoxFit.cover,
                          cacheWidth: 120,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.broken_image_outlined,
                            size: 16,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _playtimeController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Playtime (h)',
                        hintText: '0',
                        prefixIcon: Icon(Icons.schedule_rounded),
                      ),
                      validator: (value) {
                        final raw = value?.trim().replaceAll(',', '.') ?? '';
                        if (raw.isEmpty) return null;
                        final parsed = double.tryParse(raw);
                        if (parsed == null || !parsed.isFinite || parsed < 0) {
                          return 'Enter hours as a number (e.g. 12.5).';
                        }
                        if (parsed > 100000) {
                          return 'Playtime must be under 100,000h.';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _developerController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Developer',
                        prefixIcon: Icon(Icons.apartment_rounded),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _tagsController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Tags (optional)',
                  hintText: 'Roguelike, Indie, Cozy',
                  prefixIcon: Icon(Icons.sell_rounded),
                ),
              ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesController,
              maxLines: 3,
              minLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Goals, build ideas, spoiler-free reminders...',
                alignLabelWithHint: true,
                prefixIcon: Padding(
                  padding: EdgeInsets.only(bottom: 28),
                  child: Icon(Icons.notes_rounded),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Achievements', style: context.texts.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        _drafts.isEmpty
                            ? 'Add a checklist or sync from Steam / RetroAchievements.'
                            : '${_drafts.where((d) => d.unlocked).length} of ${_drafts.length} unlocked',
                        style: context.texts.bodySmall?.copyWith(
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                NoviumButton(
                  label: 'Add',
                  icon: Icons.add_rounded,
                  compact: true,
                  variant: NoviumButtonVariant.secondary,
                  onPressed: _addAchievementDraft,
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_drafts.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.surfaceHigh.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.emoji_events_outlined,
                      color: palette.textMuted,
                      size: 19,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'No achievements yet. You can also add them later from the game page.',
                        style: context.texts.bodySmall?.copyWith(
                          color: palette.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              ...List.generate(
                _drafts.length,
                (index) => _AchievementDraftCard(
                  key: ValueKey(_drafts[index].id),
                  draft: _drafts[index],
                  onToggle: () => setState(
                    () => _drafts[index].unlocked = !_drafts[index].unlocked,
                  ),
                  onRemove: () => _removeDraft(index),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChoiceChip extends StatelessWidget {
  const _StatusChoiceChip({
    required this.status,
    required this.selected,
    required this.onTap,
  });

  final GameStatus status;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tint = switch (status) {
      GameStatus.completed => palette.success,
      GameStatus.playing => palette.accent,
      GameStatus.onHold => palette.warning,
      GameStatus.dropped => palette.danger,
      GameStatus.backlog => palette.textSecondary,
    };
    return Semantics(
      button: true,
      selected: selected,
      label: status.label,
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
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: selected
                    ? tint.withValues(alpha: 0.16)
                    : palette.surfaceHigh,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: selected
                      ? tint.withValues(alpha: 0.55)
                      : palette.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (status == GameStatus.completed)
                    Icon(
                      Icons.check_rounded,
                      size: 12,
                      color: selected ? tint : palette.textMuted,
                    )
                  else
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? tint : palette.textMuted,
                      ),
                    ),
                  const SizedBox(width: 6),
                  Text(
                    status.label,
                    style: context.texts.labelMedium?.copyWith(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? palette.textPrimary
                          : palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AchievementDraftCard extends StatelessWidget {
  const _AchievementDraftCard({
    super.key,
    required this.draft,
    required this.onToggle,
    required this.onRemove,
  });

  final _AchievementDraft draft;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
      decoration: BoxDecoration(
        color: palette.surfaceHigh.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            toggled: draft.unlocked,
            label: draft.unlocked ? 'Mark achievement locked' : 'Mark achievement unlocked',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8, right: 4),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: draft.unlocked ? palette.accent : Colors.transparent,
                        border: Border.all(
                          color: draft.unlocked
                              ? palette.accent
                              : palette.borderStrong,
                          width: 1.5,
                        ),
                      ),
                      child: Icon(
                        draft.unlocked
                            ? Icons.check_rounded
                            : Icons.lock_outline_rounded,
                        size: draft.unlocked ? 15 : 13,
                        color: draft.unlocked
                            ? inkOn(palette.accent)
                            : palette.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                TextField(
                  controller: draft.nameController,
                  decoration: const InputDecoration(
                    labelText: 'Achievement name',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: draft.descriptionController,
                  maxLines: 2,
                  minLines: 1,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove achievement',
            onPressed: onRemove,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 19,
              color: palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
