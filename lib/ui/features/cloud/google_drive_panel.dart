import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/app_settings.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/novium_card.dart';
import '../../widgets/novium_toast.dart';
import '../../widgets/sheet_scaffold.dart';

enum GoogleDrivePanelVariant { account, settings }

/// Opens the one-time Google OAuth client setup sheet.
///
/// Resolves to `true` when new client IDs were saved.
Future<bool?> showOAuthSetupSheet(BuildContext context) {
  return showNoviumSheet<bool>(
    context,
    builder: (sheetContext) {
      final store = StoreScope.of(sheetContext);
      return OAuthSetupSheet(
        initialClientId: store.settings.driveClientId,
        initialServerClientId: store.settings.driveServerClientId,
      );
    },
  );
}

/// Google sign-in and Google Drive sync controls shared by the Account tab
/// and Settings → Cloud sync.
class GoogleDrivePanel extends StatefulWidget {
  const GoogleDrivePanel({
    super.key,
    this.variant = GoogleDrivePanelVariant.settings,
  });

  final GoogleDrivePanelVariant variant;

  @override
  State<GoogleDrivePanel> createState() => _GoogleDrivePanelState();
}

class _GoogleDrivePanelState extends State<GoogleDrivePanel> {
  bool _busy = false;

  Future<void> _openDriveSetup({bool connectAfter = false}) async {
    final saved = await showOAuthSetupSheet(context);
    if (saved == true && connectAfter && mounted) {
      await _connectDrive();
    }
  }

  Future<void> _connectDrive() async {
    if (_busy) return;
    final store = StoreScope.of(context);
    if (!store.isDriveConfigured) {
      await _openDriveSetup(connectAfter: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final info = await store.connectDrive();
      if (!mounted) return;
      final message = store.settings.lastDriveSyncMessage;
      showNoviumToast(
        context,
        message.isNotEmpty
            ? message
            : 'Connected Google Drive for ${info.email}.',
        success: true,
      );
    } catch (error) {
      if (!mounted) return;
      showNoviumToast(context, store.describeError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pushDrive() async {
    if (_busy) return;
    final store = StoreScope.of(context);
    setState(() => _busy = true);
    try {
      final message = await store.pushToDrive();
      if (!mounted) return;
      showNoviumToast(context, message, success: true);
    } catch (error) {
      if (!mounted) return;
      showNoviumToast(context, store.describeError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pullDrive() async {
    if (_busy) return;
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
                subtitle: 'Replaces this library with the Drive snapshot.',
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
    setState(() => _busy = true);
    try {
      final summary = await store.pullFromDrive(merge: merge);
      if (!mounted) return;
      showNoviumToast(context, summary.description, success: true);
    } catch (error) {
      if (!mounted) return;
      showNoviumToast(context, store.describeError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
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

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final palette = context.palette;
    final settings = store.settings;
    final connected = store.driveConnected;
    final configured = store.isDriveConfigured;
    final isAccount = widget.variant == GoogleDrivePanelVariant.account;
    final statusColor = connected ? palette.success : palette.accent;
    final lastSyncAt = settings.lastDriveSyncAt;

    return NoviumCard(
      padding: EdgeInsets.all(isAccount ? 18 : 16),
      borderRadius: isAccount ? 26 : 24,
      borderColor: connected
          ? palette.success.withValues(alpha: 0.22)
          : (isAccount
                ? palette.accent.withValues(alpha: 0.2)
                : palette.border),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: isAccount ? 52 : 44,
                height: isAccount ? 52 : 44,
                decoration: BoxDecoration(
                  color: isAccount && !connected
                      ? null
                      : statusColor.withValues(alpha: 0.13),
                  gradient: isAccount && !connected
                      ? palette.accentGradient
                      : null,
                  borderRadius: BorderRadius.circular(isAccount ? 16 : 13),
                  border: Border.all(
                    color: isAccount && !connected
                        ? Colors.transparent
                        : statusColor.withValues(alpha: 0.24),
                  ),
                ),
                child: Icon(
                  connected ? Icons.cloud_done_rounded : Icons.cloud_outlined,
                  color: isAccount && !connected
                      ? inkOn(palette.accent)
                      : statusColor,
                  size: isAccount ? 26 : 22,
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
                            style: context.texts.titleMedium?.copyWith(
                              fontSize: isAccount ? 15.5 : null,
                            ),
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
                          : (isAccount
                                ? 'Sign in with Google to sync Novium'
                                : 'Private app folder sync for your JSON snapshots'),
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
          if (settings.lastDriveSyncMessage.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: palette.surfaceHigh.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.sync_rounded,
                      size: 14,
                      color: palette.textMuted,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          settings.lastDriveSyncMessage,
                          style: context.texts.bodySmall?.copyWith(
                            color: palette.textSecondary,
                            fontSize: 11.5,
                            height: 1.3,
                          ),
                        ),
                        if (isAccount && connected && lastSyncAt != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              'Last sync · ${DateFormat('MMM d, h:mm a').format(lastSyncAt.toLocal())}',
                              style: context.texts.bodySmall?.copyWith(
                                color: palette.textMuted,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (connected) ...[
            Row(
              children: [
                Expanded(
                  child: NoviumButton(
                    label: 'Sync now',
                    icon: Icons.cloud_upload_outlined,
                    compact: true,
                    loading: _busy,
                    onPressed: _busy ? null : _pushDrive,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NoviumButton(
                    label: 'Restore',
                    icon: Icons.cloud_download_outlined,
                    compact: true,
                    variant: NoviumButtonVariant.secondary,
                    onPressed: _busy ? null : _pullDrive,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    onPressed: _busy ? null : () => _openDriveSetup(),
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
                    onPressed: _busy ? null : _disconnectDrive,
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
                  ? (isAccount ? 'Sign in with Google' : 'Connect Google Drive')
                  : 'Set up Google Drive',
              icon: configured ? Icons.login_rounded : Icons.settings_outlined,
              compact: true,
              loading: _busy,
              onPressed: _busy
                  ? null
                  : (configured
                        ? _connectDrive
                        : () => _openDriveSetup(connectAfter: true)),
            ),
            const SizedBox(height: 10),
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
              const SizedBox(height: 2),
              TextButton(
                onPressed: _busy ? null : () => _openDriveSetup(),
                child: const Text('Edit OAuth client IDs'),
              ),
            ],
          ],
        ],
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

/// One-time Google Cloud OAuth client setup for Google Sign-In.
class OAuthSetupSheet extends StatefulWidget {
  const OAuthSetupSheet({
    super.key,
    required this.initialClientId,
    required this.initialServerClientId,
  });

  final String initialClientId;
  final String initialServerClientId;

  @override
  State<OAuthSetupSheet> createState() => _OAuthSetupSheetState();
}

class _OAuthSetupSheetState extends State<OAuthSetupSheet> {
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
            key: const ValueKey('oauth-server-client-id'),
            controller: _serverClientIdController,
            autocorrect: false,
            decoration: const InputDecoration(
              hintText: '1234567890-xxxx.apps.googleusercontent.com',
              prefixIcon: Icon(Icons.key_rounded),
            ),
          ),
          const SheetLabel('iOS / Native OAuth Client ID (optional)'),
          TextField(
            key: const ValueKey('oauth-client-id'),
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
