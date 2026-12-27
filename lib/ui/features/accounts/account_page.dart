import 'package:material_ui/material_ui.dart';

import '../../../core/models/game.dart';
import '../../../core/state/app_store.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../../core/theme/platform_style.dart';
import '../../widgets/novium_action_tile.dart';
import '../../widgets/novium_card.dart';
import '../../widgets/page_heading.dart';
import '../../widgets/snapshot_dialogs.dart';
import '../cloud/google_drive_panel.dart';

/// Account tab: a single Google sign-in that syncs the whole library.
///
/// Platform names are game tags rather than separate logins; PC/console
/// libraries arrive through the Google Drive snapshot from desktop Novium
/// and manual/mobile entries are added on-device.
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final palette = context.palette;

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
                    eyebrow: 'Sync',
                    title: 'Account',
                    subtitle: 'One Google sign-in syncs every platform',
                  ),
                  const SizedBox(height: 18),
                  const GoogleDrivePanel(
                    variant: GoogleDrivePanelVariant.account,
                  ),
                  const SizedBox(height: 24),
                  const SectionHeader(
                    title: 'One login, every platform',
                    subtitle: 'Platforms are tags on your games',
                  ),
                  const _PlatformSyncCard(),
                  const SizedBox(height: 24),
                  SectionHeader(
                    title: 'On this device',
                    subtitle: store.totalGames == 0
                        ? 'Nothing tracked yet'
                        : '${store.totalGames} game${store.totalGames == 1 ? '' : 's'} in your local library',
                  ),
                  _LocalLibraryCard(store: store),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 16,
                        color: palette.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'No platform logins, API keys or passwords are needed on this phone. Novium signs in with Google once and keeps backups in its private Drive app folder (drive.appdata).',
                          style: context.texts.bodySmall?.copyWith(
                            color: palette.textMuted,
                            fontSize: 11.5,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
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

const _platformTags = [
  GamePlatform.steam,
  GamePlatform.retroAchievements,
  GamePlatform.epic,
  GamePlatform.playStation,
  GamePlatform.xbox,
  GamePlatform.nintendo,
  GamePlatform.android,
  GamePlatform.emulator,
];

class _PlatformSyncCard extends StatelessWidget {
  const _PlatformSyncCard();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NoviumCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final platform in _platformTags)
                _PlatformTag(platform: platform),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'These are game tags, not separate logins. Your Steam, Epic, PlayStation, Xbox and RetroAchievements libraries come from your desktop Novium snapshot in Google Drive — and you can add mobile, emulator or any other game manually.',
            style: context.texts.bodySmall?.copyWith(
              color: palette.textSecondary,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatformTag extends StatelessWidget {
  const _PlatformTag({required this.platform});

  final GamePlatform platform;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: platform.color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: platform.color.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(platform.icon, size: 13, color: platform.color),
          const SizedBox(width: 5),
          Text(
            platform.label,
            style: context.texts.labelSmall?.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _LocalLibraryCard extends StatelessWidget {
  const _LocalLibraryCard({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NoviumCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
            child: Row(
              children: [
                Expanded(
                  child: _LibraryStat(
                    value: '${store.totalGames}',
                    label: 'Games',
                  ),
                ),
                _StatDivider(color: palette.border),
                Expanded(
                  child: _LibraryStat(
                    value: '${store.unlockedAchievements}',
                    label: 'Unlocked',
                  ),
                ),
                _StatDivider(color: palette.border),
                Expanded(
                  child: _LibraryStat(
                    value: '${store.platformCounts.length}',
                    label: 'Platforms',
                  ),
                ),
              ],
            ),
          ),
          Divider(color: palette.border, height: 1),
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
            subtitle: 'Merge or replace from desktop Novium or another device',
            onTap: () => showImportSnapshotDialog(context),
          ),
        ],
      ),
    );
  }
}

class _LibraryStat extends StatelessWidget {
  const _LibraryStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: context.texts.titleLarge?.copyWith(
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.texts.labelSmall?.copyWith(
            fontSize: 10,
            letterSpacing: 0.4,
            color: palette.textMuted,
          ),
        ),
      ],
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 30, color: color);
  }
}
