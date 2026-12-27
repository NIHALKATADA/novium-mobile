import 'package:material_ui/material_ui.dart';

import '../../../core/models/app_settings.dart';
import '../../../core/state/app_store.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/novium_card.dart';
import '../../widgets/novium_toast.dart';
import '../../widgets/page_heading.dart';
import '../../widgets/sheet_scaffold.dart';
import '../../widgets/snapshot_dialogs.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _driveBusy = false;

  Future<void> _openDriveSetup({bool connectAfter = false}) async {
    final store = StoreScope.of(context);
    final saved = await showNoviumSheet<bool>(
      context,
      builder: (_) => _OAuthSetupSheet(
        initialClientId: store.settings.driveClientId,
        initialServerClientId: store.settings.driveServerClientId,
      ),
    );
    if (saved == true && connectAfter && mounted) {
      await _connectDrive();
    }
  }

  Future<void> _connectDrive() async {
    if (_driveBusy) return;
    final store = StoreScope.of(context);
    if (!store.isDriveConfigured) {
      await _openDriveSetup(connectAfter: true);
      return;
    }
    setState(() => _driveBusy = true);
    try {
      final info = await store.connectDrive();
      if (!mounted) return;
      showNoviumToast(
        context,
        'Connected Google Drive for ${info.email}.',
        success: true,
      );
    } catch (error) {
      if (!mounted) return;
      showNoviumToast(context, store.describeError(error), error: true);
    } finally {
      if (mounted) setState(() => _driveBusy = false);
    }
  }

  Future<void> _pushDrive() async {
    if (_driveBusy) return;
    final store = StoreScope.of(context);
    setState(() => _driveBusy = true);
    try {
      final message = await store.pushToDrive();
      if (!mounted) return;
      showNoviumToast(context, message, success: true);
    } catch (error) {
      if (!mounted) return;
      showNoviumToast(context, store.describeError(error), error: true);
    } finally {
      if (mounted) setState(() => _driveBusy = false);
    }
  }

  Future<void> _pullDrive() async {
    if (_driveBusy) return;
    final store = StoreScope.of(context);
    final merge = await showNoviumSheet<bool>(
      context,
      builder: (sheetContext) {
        final palette = sheetContext.palette;
        return NoviumSheet(
          title: 'Restore from Google Drive',
          subtitle: 'Choose how to apply the latest snapshot',
          heightFactor: 0.5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _RestoreOption(
                icon: Icons.merge_rounded,
                title: 'Merge with this library',
                subtitle: 'Keeps local games and adds anything new or updated from Drive.',
                accent: palette.accent,
                onTap: () => Navigator.of(sheetContext).pop(true),
              ),
              const SizedBox(height: 10),
              _RestoreOption(
                icon: Icons.swap_horiz_rounded,
                title: 'Replace local library',
                subtitle:
                    'Replaces games and accounts with the Drive snapshot.',
                accent: palette.danger,
                onTap: () => Navigator.of(sheetContext).pop(false),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(null),
                child: const Text('Cancel'),
              ),
            ],
          ),
        );
      },
    );
    if (merge == null || !mounted) return;
    setState(() => _driveBusy = true);
    try {
      final summary = await store.pullFromDrive(merge: merge);
      if (!mounted) return;
      showNoviumToast(context, summary.description, success: true);
    } catch (error) {
      if (!mounted) return;
      showNoviumToast(context, store.describeError(error), error: true);
    } finally {
      if (mounted) setState(() => _driveBusy = false);
    }
  }

  Future<void> _disconnectDrive() async {
    final store = StoreScope.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Disconnect Google Drive?'),
        content: Text(
          'Novium will stop syncing to Google Drive. Your existing snapshot in Drive stays there until you reconnect or delete it.',
          style: dialogContext.texts.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          NoviumButton(
            label: 'Disconnect',
            icon: Icons.link_off_rounded,
            compact: true,
            variant: NoviumButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await store.disconnectDrive();
    if (!mounted) return;
    showNoviumToast(context, 'Disconnected from Google Drive.');
  }

  Future<void> _clearLibrary() async {
    final store = StoreScope.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear local library?'),
        content: Text(
          'Remove all ${store.totalGames} games and ${store.accounts.length} linked accounts from this device. Cloud snapshots are not deleted.',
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
    if (confirmed != true || !mounted) return;
    await store.clearLibrary();
    if (!mounted) return;
    showNoviumToast(context, 'Local library and accounts cleared.');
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
                  _CloudSyncCard(
                    store: store,
                    busy: _driveBusy,
                    onConnect: _connectDrive,
                    onSetup: () => _openDriveSetup(),
                    onPush: _pushDrive,
                    onPull: _pullDrive,
                    onDisconnect: _disconnectDrive,
                  ),
                  const SizedBox(height: 24),
                  const SectionHeader(title: 'Data & snapshots'),
                  NoviumCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        _SettingsActionTile(
                          icon: Icons.ios_share_rounded,
                          title: 'Export JSON snapshot',
                          subtitle: 'Copy mobile + desktop-compatible JSON',
                          onTap: () => showExportSnapshotDialog(context),
                        ),
                        Divider(color: palette.border, height: 1),
                        _SettingsActionTile(
                          icon: Icons.file_download_outlined,
                          title: 'Import snapshot',
                          subtitle:
                              'Merge or replace from Novium / desktop JSON',
                          onTap: () => showImportSnapshotDialog(context),
                        ),
                        Divider(color: palette.border, height: 1),
                        _SettingsActionTile(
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
                        _SettingsActionTile(
                          icon: Icons.delete_sweep_outlined,
                          title: 'Clear library & accounts',
                          subtitle:
                              '${store.totalGames} games · ${store.accounts.length} accounts on this device',
                          danger: true,
                          onTap: _clearLibrary,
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

class _CloudSyncCard extends StatelessWidget {
  const _CloudSyncCard({
    required this.store,
    required this.busy,
    required this.onConnect,
    required this.onSetup,
    required this.onPush,
    required this.onPull,
    required this.onDisconnect,
  });

  final AppStore store;
  final bool busy;
  final VoidCallback onConnect;
  final VoidCallback onSetup;
  final VoidCallback onPush;
  final VoidCallback onPull;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final settings = store.settings;
    final connected = store.driveConnected;
    final configured = store.isDriveConfigured;

    return NoviumCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 24,
      borderColor: connected
          ? palette.success.withValues(alpha: 0.22)
          : palette.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: (connected ? palette.success : palette.accent)
                      .withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: (connected ? palette.success : palette.accent)
                        .withValues(alpha: 0.24),
                  ),
                ),
                child: Icon(
                  connected ? Icons.cloud_done_rounded : Icons.cloud_outlined,
                  color: connected ? palette.success : palette.accent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Google Drive',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: connected
                                ? palette.success.withValues(alpha: 0.13)
                                : palette.surfaceHigh,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            connected ? 'CONNECTED' : 'NOT CONNECTED',
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.65,
                              color: connected
                                  ? palette.success
                                  : palette.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      connected
                          ? (settings.driveEmail ?? 'Google account')
                          : 'Private app folder sync for your JSON snapshots',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.bodySmall?.copyWith(
                        color: connected
                            ? palette.textSecondary
                            : palette.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (settings.lastDriveSyncMessage.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: palette.surfaceHigh.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                children: [
                  Icon(Icons.sync_rounded, size: 14, color: palette.textMuted),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      settings.lastDriveSyncMessage,
                      style: context.texts.bodySmall?.copyWith(
                        color: palette.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          if (connected) ...[
            Row(
              children: [
                Expanded(
                  child: NoviumButton(
                    label: 'Sync now',
                    icon: Icons.cloud_upload_outlined,
                    compact: true,
                    loading: busy,
                    onPressed: busy ? null : onPush,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NoviumButton(
                    label: 'Restore',
                    icon: Icons.cloud_download_outlined,
                    compact: true,
                    variant: NoviumButtonVariant.secondary,
                    onPressed: busy ? null : onPull,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    onPressed: busy ? null : onSetup,
                    icon: const Icon(Icons.settings_outlined, size: 15),
                    label: const Text('OAuth setup'),
                    style: TextButton.styleFrom(
                      foregroundColor: palette.textSecondary,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: busy ? null : onDisconnect,
                    icon: const Icon(Icons.link_off_rounded, size: 15),
                    label: const Text('Disconnect'),
                    style: TextButton.styleFrom(
                      foregroundColor: palette.textMuted,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            NoviumButton(
              label: configured
                  ? 'Connect Google Drive'
                  : 'Set up Google Drive',
              icon: configured ? Icons.login_rounded : Icons.settings_outlined,
              compact: true,
              loading: busy,
              onPressed: busy ? null : (configured ? onConnect : onSetup),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 14,
                  color: palette.textMuted,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    configured
                        ? 'Uses the drive.appdata scope - only Novium\'s hidden app folder is accessible.'
                        : 'Add a Google OAuth client ID once, then connect with your Google account. Snapshots live in Novium\'s hidden appDataFolder.',
                    style: context.texts.bodySmall?.copyWith(
                      color: palette.textMuted,
                      fontSize: 11.5,
                      height: 1.38,
                    ),
                  ),
                ),
              ],
            ),
            if (configured) ...[
              const SizedBox(height: 4),
              TextButton(
                onPressed: busy ? null : onSetup,
                child: const Text('Edit OAuth client IDs'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SettingsActionTile extends StatelessWidget {
  const _SettingsActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = danger ? palette.danger : palette.accent;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: context.texts.titleSmall?.copyWith(
                      fontSize: 13.5,
                      color: danger ? palette.danger : palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall?.copyWith(
                      color: palette.textMuted,
                      fontSize: 11.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              size: 19,
              color: palette.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _RestoreOption extends StatelessWidget {
  const _RestoreOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.surfaceHigh.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: accent, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: context.texts.titleSmall?.copyWith(fontSize: 13.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: context.texts.bodySmall?.copyWith(
                      color: palette.textMuted,
                      fontSize: 11.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded, color: palette.textMuted),
          ],
        ),
      ),
    );
  }
}

class _OAuthSetupSheet extends StatefulWidget {
  const _OAuthSetupSheet({
    required this.initialClientId,
    required this.initialServerClientId,
  });

  final String initialClientId;
  final String initialServerClientId;

  @override
  State<_OAuthSetupSheet> createState() => _OAuthSetupSheetState();
}

class _OAuthSetupSheetState extends State<_OAuthSetupSheet> {
  late final TextEditingController _clientIdController;
  late final TextEditingController _serverClientIdController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _clientIdController = TextEditingController(text: widget.initialClientId);
    _serverClientIdController = TextEditingController(
      text: widget.initialServerClientId,
    );
  }

  @override
  void dispose() {
    _clientIdController.dispose();
    _serverClientIdController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final store = StoreScope.of(context);
    final clientId = _clientIdController.text.trim();
    final serverClientId = _serverClientIdController.text.trim();
    if (clientId.isEmpty && serverClientId.isEmpty) {
      showNoviumToast(
        context,
        'Add at least one OAuth client ID.',
        error: true,
      );
      return;
    }
    setState(() => _saving = true);
    final AppSettings updated = store.settings.copyWith(
      driveClientId: clientId,
      driveServerClientId: serverClientId,
    );
    await store.updateSettings(updated);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NoviumSheet(
      title: 'Google Drive OAuth setup',
      subtitle: 'Enable Google Sign-In for Novium',
      heightFactor: 0.86,
      footer: Row(
        children: [
          Expanded(
            child: NoviumButton(
              label: 'Cancel',
              variant: NoviumButtonVariant.secondary,
              onPressed: _saving
                  ? null
                  : () => Navigator.of(context).maybePop(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: NoviumButton(
              label: 'Save OAuth settings',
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
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.accent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.accent.withValues(alpha: 0.22)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'One-time Google Cloud setup',
                  style: context.texts.titleSmall?.copyWith(fontSize: 13.5),
                ),
                const SizedBox(height: 6),
                Text(
                  '1. Create a project at console.cloud.google.com\n'
                  '2. Enable the Google Drive API and configure the OAuth consent screen\n'
                  '3. Create an Android OAuth client for com.novium.novium_mobile (with your signing SHA-1) and a Web client. Paste the Web client ID as the server client ID below.\n'
                  '4. For iOS, create an iOS client for com.novium.noviumMobile and paste its client ID.',
                  style: context.texts.bodySmall?.copyWith(
                    color: palette.textSecondary,
                    fontSize: 11.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SheetLabel('Web / Server OAuth Client ID (Android, Web)'),
          TextField(
            controller: _serverClientIdController,
            autocorrect: false,
            decoration: const InputDecoration(
              hintText: '1234567890-xxxx.apps.googleusercontent.com',
              prefixIcon: Icon(Icons.key_rounded),
            ),
          ),
          const SheetLabel('iOS / Native OAuth Client ID (optional)'),
          TextField(
            controller: _clientIdController,
            autocorrect: false,
            decoration: const InputDecoration(
              hintText: '1234567890-yyyy.apps.googleusercontent.com',
              prefixIcon: Icon(Icons.phone_iphone_rounded),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'These IDs identify the app; they are not secrets. You can also bake them in at build time with --dart-define=GOOGLE_SERVER_CLIENT_ID=... and --dart-define=GOOGLE_CLIENT_ID=...',
            style: context.texts.bodySmall?.copyWith(
              color: palette.textMuted,
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
