import 'package:material_ui/material_ui.dart';

import '../../../core/services/media_cache_service.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/novium_action_tile.dart';
import '../../widgets/novium_card.dart';
import '../../widgets/novium_toast.dart';
import '../../widgets/page_heading.dart';
import '../../widgets/snapshot_dialogs.dart';
import '../cloud/google_drive_panel.dart';

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  MediaCacheStats? _cacheStats;
  bool _clearingCache = false;

  @override
  void initState() {
    super.initState();
    _refreshCacheStats();
  }

  Future<void> _refreshCacheStats() async {
    if (!MediaCacheService.instance.isSupported) return;
    final stats = await MediaCacheService.instance.getStats();
    if (!mounted) return;
    setState(() => _cacheStats = stats);
  }

  Future<void> _clearImageCache() async {
    if (_clearingCache) return;
    setState(() => _clearingCache = true);
    try {
      await MediaCacheService.instance.clearNetworkCache();
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      await _refreshCacheStats();
      if (!mounted) return;
      showNoviumToast(context, 'Cached network images cleared.', success: true);
    } finally {
      if (mounted) setState(() => _clearingCache = false);
    }
  }

  Future<void> _clearLibrary(BuildContext context) async {
    final store = StoreScope.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear local library?'),
        content: Text(
          'Remove all ${store.totalGames} game${store.totalGames == 1 ? '' : 's'} and any linked local accounts from this device. Google Drive snapshots are not deleted.',
          style: dialogContext.texts.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          NoviumButton(
            label: 'Clear data',
            icon: Icons.delete_sweep_outlined,
            compact: true,
            variant: NoviumButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await store.clearLibrary();
    await _refreshCacheStats();
    if (!context.mounted) return;
    showNoviumToast(context, 'Local library cleared.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final palette = context.palette;
    final settings = store.settings;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PageHeading(title: 'Settings'),
                  const SizedBox(height: 16),
                  const SectionHeader(title: 'Appearance'),
                  NoviumCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Accent color',
                          style: context.texts.titleSmall?.copyWith(
                            fontSize: 13,
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final accent in noviumAccentPalettes)
                              _AccentChoice(
                                accent: accent,
                                selected: settings.accentId == accent.id,
                                onTap: () => store.updateSettings(
                                  settings.copyWith(accentId: accent.id),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Divider(color: palette.border),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: palette.surfaceHigh,
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(color: palette.border),
                              ),
                              child: Icon(
                                Icons.contrast_rounded,
                                size: 17,
                                color: palette.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'OLED black',
                                    style: context.texts.titleSmall?.copyWith(
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    'Pure #000000 canvas for AMOLED displays',
                                    style: context.texts.bodySmall?.copyWith(
                                      color: palette.textMuted,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Semantics(
                              label: 'OLED black background',
                              child: Switch(
                                value: settings.oledBlack,
                                onChanged: (value) {
                                  store.updateSettings(
                                    settings.copyWith(oledBlack: value),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const SectionHeader(title: 'Cloud sync'),
                  const GoogleDrivePanel(),
                  const SizedBox(height: 20),
                  const SectionHeader(title: 'Data & snapshots'),
                  NoviumCard(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      children: [
                        NoviumActionTile(
                          icon: Icons.ios_share_rounded,
                          title: 'Export JSON snapshot',
                          subtitle: 'Save or copy mobile + desktop-compatible JSON',
                          onTap: () => showExportSnapshotDialog(context),
                        ),
                        Divider(color: palette.border, height: 1),
                        NoviumActionTile(
                          icon: Icons.file_download_outlined,
                          title: 'Import snapshot',
                          subtitle:
                              'Pick a file or paste Novium / desktop JSON',
                          onTap: () => showImportSnapshotDialog(context),
                        ),
                        if (MediaCacheService.instance.isSupported) ...[
                          Divider(color: palette.border, height: 1),
                          NoviumActionTile(
                            icon: Icons.cleaning_services_outlined,
                            title: 'Clear image cache',
                            subtitle: _clearingCache
                                ? 'Clearing cached images...'
                                : (_cacheStats == null
                                      ? 'Calculating disk cache...'
                                      : (_cacheStats!.totalBytes == 0
                                            ? 'No cached images on disk'
                                            : '${_formatBytes(_cacheStats!.totalBytes)} on disk (${_formatBytes(_cacheStats!.networkBytes)} clearable)')),
                            onTap: () {
                              if (!_clearingCache) _clearImageCache();
                            },
                          ),
                        ],
                        Divider(color: palette.border, height: 1),
                        if (store.hasDemoGames)
                          NoviumActionTile(
                            icon: Icons.cleaning_services_rounded,
                            title: 'Remove demo library',
                            subtitle:
                                'Remove ${store.demoGamesCount} sample game${store.demoGamesCount == 1 ? '' : 's'} without touching your library',
                            onTap: () async {
                              final removed = await store.removeDemoData();
                              await _refreshCacheStats();
                              if (context.mounted && removed > 0) {
                                showNoviumToast(
                                  context,
                                  'Removed $removed demo game${removed == 1 ? '' : 's'}.',
                                  success: true,
                                );
                              }
                            },
                          )
                        else
                          NoviumActionTile(
                            icon: Icons.sports_esports_outlined,
                            title: 'Load demo library',
                            subtitle:
                                'Add a sample collection to explore the UI',
                            onTap: () async {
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
                        Divider(color: palette.border, height: 1),
                        NoviumActionTile(
                          icon: Icons.delete_sweep_outlined,
                          title: 'Clear library',
                          subtitle:
                              '${store.totalGames} game${store.totalGames == 1 ? '' : 's'} on this device',
                          danger: true,
                          onTap: () => _clearLibrary(context),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const SectionHeader(title: 'About'),
                  NoviumCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const BrandMark(size: 38),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Novium Mobile',
                                style: context.texts.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Version 1.0.0 · Companion to Novium Desktop',
                                style: context.texts.bodySmall?.copyWith(
                                  color: palette.textMuted,
                                  fontSize: 11.5,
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
          ),
        ),
      ],
    );
  }
}

class _AccentChoice extends StatelessWidget {
  const _AccentChoice({
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final AccentPalette accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '${accent.name} accent color',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? accent.primary.withValues(alpha: 0.14)
                    : palette.surfaceHigh,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: selected
                      ? accent.primary.withValues(alpha: 0.65)
                      : palette.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.primary,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    accent.name,
                    style: context.texts.labelMedium?.copyWith(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? palette.textPrimary
                          : palette.textSecondary,
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 4),
                    Icon(Icons.check_rounded, size: 13, color: accent.primary),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
