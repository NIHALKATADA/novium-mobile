import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/novium_card.dart';
import '../../widgets/novium_toast.dart';
import '../../widgets/sheet_scaffold.dart';

enum GoogleDrivePanelVariant { account, settings }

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

  Future<void> _connectDrive() async {
    if (_busy) return;
    final store = StoreScope.of(context);
    if (!store.isDriveConfigured) {
      showNoviumToast(
        context,
        'Google Drive sign-in is not configured in this build yet.',
        error: true,
      );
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
                subtitle:
                    'Keeps local games and adds anything new or updated from Drive.',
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
    if (_busy) return;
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
    setState(() => _busy = true);
    try {
      await store.disconnectDrive();
      if (!mounted) return;
      showNoviumToast(context, 'Disconnected from Google Drive.');
    } catch (error) {
      if (!mounted) return;
      showNoviumToast(context, store.describeError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final palette = context.palette;
    final settings = store.settings;
    final connected = store.driveConnected;
    final needsReconnect = store.driveNeedsReconnect;
    final configured = store.isDriveConfigured;
    final isAccount = widget.variant == GoogleDrivePanelVariant.account;
    final statusColor = needsReconnect
        ? palette.warning
        : (connected ? palette.success : palette.accent);
    final lastSyncAt = settings.lastDriveSyncAt;
    final lowerMsg = settings.lastDriveSyncMessage.toLowerCase();
    final msgIsError =
        needsReconnect ||
        lowerMsg.contains('failed') ||
        lowerMsg.contains('expired') ||
        lowerMsg.contains('could not');

    return NoviumCard(
      padding: const EdgeInsets.all(15),
      borderRadius: 14,
      borderColor: needsReconnect
          ? palette.warning.withValues(alpha: 0.45)
          : (connected
                ? palette.success.withValues(alpha: 0.25)
                : palette.border),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: needsReconnect
                      ? palette.warning.withValues(alpha: 0.14)
                      : (connected
                            ? palette.success.withValues(alpha: 0.12)
                            : palette.surfaceHigh),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: needsReconnect
                        ? palette.warning.withValues(alpha: 0.4)
                        : (connected
                              ? palette.success.withValues(alpha: 0.3)
                              : palette.border),
                  ),
                ),
                child: Icon(
                  needsReconnect
                      ? Icons.sync_problem_rounded
                      : (connected
                            ? Icons.cloud_done_rounded
                            : Icons.cloud_outlined),
                  color: statusColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Google Drive',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.titleMedium,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: needsReconnect
                                ? palette.warning.withValues(alpha: 0.14)
                                : (connected
                                      ? palette.success.withValues(alpha: 0.12)
                                      : palette.surfaceHigh),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            needsReconnect
                                ? 'Reconnect needed'
                                : (connected ? 'Connected' : 'Not connected'),
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: needsReconnect
                                  ? palette.warning
                                  : (connected
                                        ? palette.success
                                        : palette.textMuted),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      connected
                          ? (settings.driveEmail ?? 'Google account')
                          : (isAccount
                                ? 'Sign in with Google to sync Novium'
                                : 'Private app folder sync for your snapshots'),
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
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: msgIsError
                    ? palette.warning.withValues(alpha: 0.08)
                    : palette.surfaceHigh,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: msgIsError
                      ? palette.warning.withValues(alpha: 0.35)
                      : palette.border,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      msgIsError
                          ? Icons.warning_amber_rounded
                          : Icons.sync_rounded,
                      size: 13.5,
                      color: msgIsError ? palette.warning : palette.textMuted,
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
                            color: msgIsError
                                ? palette.textPrimary
                                : palette.textSecondary,
                            fontSize: 11.5,
                            height: 1.3,
                          ),
                        ),
                        if (connected && lastSyncAt != null)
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
                    label: needsReconnect ? 'Reconnect' : 'Sync now',
                    icon: needsReconnect
                        ? Icons.login_rounded
                        : Icons.cloud_upload_outlined,
                    compact: true,
                    loading: _busy,
                    onPressed: _busy
                        ? null
                        : (needsReconnect ? _connectDrive : _pushDrive),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NoviumButton(
                    label: 'Restore',
                    icon: Icons.cloud_download_outlined,
                    compact: true,
                    loading: _busy,
                    variant: NoviumButtonVariant.secondary,
                    onPressed: _busy ? null : _pullDrive,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: _busy ? null : _disconnectDrive,
              icon: const Icon(Icons.link_off_rounded, size: 15),
              label: const Text('Disconnect'),
              style: TextButton.styleFrom(
                foregroundColor: palette.textMuted,
                textStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ] else ...[
            NoviumButton(
              label: isAccount ? 'Sign in with Google' : 'Connect Google Drive',
              icon: Icons.login_rounded,
              compact: true,
              loading: _busy,
              onPressed: _busy ? null : _connectDrive,
            ),
            if (!configured) ...[
              const SizedBox(height: 6),
              Text(
                'Cloud sync requires a release build with Google OAuth configured.',
                style: context.texts.bodySmall?.copyWith(
                  color: palette.warning,
                  fontSize: 11,
                ),
              ),
            ],
            const SizedBox(height: 9),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 13.5,
                  color: palette.textMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Uses drive.appdata — only Novium\'s hidden app folder is accessible.',
                    style: context.texts.bodySmall?.copyWith(
                      color: palette.textMuted,
                      fontSize: 11,
                      height: 1.35,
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
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: palette.surfaceHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: accent, size: 18),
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
