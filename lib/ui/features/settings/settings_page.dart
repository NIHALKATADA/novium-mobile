import 'package:material_ui/material_ui.dart';

import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/novium_action_tile.dart';
import '../../widgets/novium_card.dart';
import '../../widgets/novium_toast.dart';
import '../../widgets/page_heading.dart';
import '../../widgets/snapshot_dialogs.dart';
import '../cloud/google_drive_panel.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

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
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PageHeading(
                    eyebrow: 'Preferences',
                    title: 'Settings',
                    subtitle: 'Make Novium yours',
                  ),
                  const SizedBox(height: 20),
                  const SectionHeader(title: 'Appearance'),
                  NoviumCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Accent palette',
                          style: context.texts.titleSmall?.copyWith(
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 9,
                          runSpacing: 9,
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
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: palette.surfaceHigh,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: palette.border),
                              ),
                              child: Icon(
                                Icons.contrast_rounded,
                                size: 18,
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
                                  const SizedBox(height: 2),
                                  Text(
                                    'True-black backgrounds for OLED displays',
                                    style: context.texts.bodySmall?.copyWith(
                                      color: palette.textMuted,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: settings.oledBlack,
                              onChanged: (value) {
                                store.updateSettings(
                                  settings.copyWith(oledBlack: value),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const SectionHeader(title: 'Cloud sync'),
                  const GoogleDrivePanel(),
                  const SizedBox(height: 24),
                  const SectionHeader(title: 'Data & snapshots'),
                  NoviumCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        NoviumActionTile(
                          icon: Icons.ios_share_rounded,
                          title: 'Export JSON snapshot',
                          subtitle: 'Copy mobile + desktop-compatible JSON',
                          onTap: () => showExportSnapshotDialog(context),
                        ),
                        Divider(color: palette.border, height: 1),
                        NoviumActionTile(
                          icon: Icons.file_download_outlined,
                          title: 'Import snapshot',
                          subtitle:
                              'Merge or replace from Novium / desktop JSON',
                          onTap: () => showImportSnapshotDialog(context),
                        ),
                        Divider(color: palette.border, height: 1),
                        NoviumActionTile(
                          icon: Icons.auto_awesome_rounded,
                          title: 'Load demo library',
                          subtitle: 'Add a sample collection to explore the UI',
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
                  const SizedBox(height: 24),
                  const SectionHeader(title: 'About'),
                  NoviumCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const BrandMark(size: 42),
                        const SizedBox(width: 13),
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
                                'Version 1.0.0 · Standalone companion to Novium for desktop',
                                style: context.texts.bodySmall?.copyWith(
                                  color: palette.textMuted,
                                  fontSize: 11.5,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                'Your library stays on-device unless you choose to sync it to your own Google Drive.',
                                style: context.texts.bodySmall?.copyWith(
                                  color: palette.textSecondary,
                                  fontSize: 11.5,
                                  height: 1.35,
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? accent.primary.withValues(alpha: 0.14)
              : palette.surfaceHigh.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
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
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [accent.primary, accent.secondary],
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
              ),
            ),
            const SizedBox(width: 7),
            Text(
              accent.name,
              style: context.texts.labelMedium?.copyWith(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? palette.textPrimary : palette.textSecondary,
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 5),
              Icon(Icons.check_rounded, size: 14, color: accent.primary),
            ],
          ],
        ),
      ),
    );
  }
}
