import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/models/account.dart';
import '../../../core/state/app_store.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../../core/theme/platform_style.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/novium_card.dart';
import '../../widgets/novium_toast.dart';
import '../../widgets/page_heading.dart';
import '../../widgets/pressable_scale.dart';
import 'add_account_sheet.dart';

class AccountsPage extends StatelessWidget {
  const AccountsPage({super.key});

  Future<void> _addAccount(
    BuildContext context, {
    AccountProvider? provider,
    Account? existing,
  }) async {
    final store = StoreScope.of(context);
    final id = await showAddAccountSheet(
      context,
      account: existing,
      initialProvider: provider,
    );
    if (id == null || !context.mounted) return;
    final account = store.accountById(id);
    if (account == null) return;
    if (existing != null) {
      showNoviumToast(context, 'Account updated.', success: true);
      return;
    }
    if (account.provider.supportsLiveSync && account.isConfiguredForLiveSync) {
      await _syncAccount(context, account);
    } else if (account.provider.supportsLiveSync) {
      showNoviumToast(
        context,
        '${account.provider.label} saved. Add an API key to enable live sync.',
        success: true,
      );
    } else {
      showNoviumToast(
        context,
        '${account.provider.label} profile linked.',
        success: true,
      );
    }
  }

  Future<void> _syncAccount(BuildContext context, Account account) async {
    final store = StoreScope.of(context);
    try {
      final result = await store.syncAccount(account.id);
      if (!context.mounted) return;
      final warning = result.warnings.isEmpty
          ? ''
          : ' (${result.warnings.length} warnings)';
      showNoviumToast(context, '${result.message}$warning', success: true);
    } catch (error) {
      if (!context.mounted) return;
      showNoviumToast(context, store.describeError(error), error: true);
    }
  }

  Future<void> _syncAll(BuildContext context) async {
    final store = StoreScope.of(context);
    final message = await store.syncAllAccounts();
    if (!context.mounted) return;
    final failed =
        message.contains(' - ') ||
        message.contains('Link a') ||
        message.contains('Add an API');
    showNoviumToast(context, message, error: failed);
  }

  Future<void> _deleteAccount(BuildContext context, Account account) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unlink account?'),
        content: Text(
          'Remove ${account.displayName} (${account.provider.label})? Imported games stay in your library.',
          style: dialogContext.texts.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          NoviumButton(
            label: 'Unlink',
            icon: Icons.link_off_rounded,
            compact: true,
            variant: NoviumButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final store = StoreScope.of(context);
    await store.deleteAccount(account.id);
    if (!context.mounted) return;
    showNoviumToast(context, '${account.provider.label} unlinked.');
  }

  Future<void> _openProfile(BuildContext context, Account account) async {
    final raw = account.profileUrl.trim();
    if (raw.isEmpty) {
      showNoviumToast(
        context,
        'Add a profile URL by editing this account.',
        error: true,
      );
      return;
    }
    final uri = Uri.tryParse(raw.contains('://') ? raw : 'https://$raw');
    if (uri == null) {
      showNoviumToast(context, 'That profile URL is not valid.', error: true);
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) {
        showNoviumToast(
          context,
          'Could not open the profile link.',
          error: true,
        );
      }
    } catch (_) {
      if (context.mounted) {
        showNoviumToast(
          context,
          'Could not open the profile link.',
          error: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final palette = context.palette;
    final accounts = store.accounts;
    final liveConfigured = accounts
        .where(
          (account) =>
              account.provider.supportsLiveSync &&
              account.isConfiguredForLiveSync,
        )
        .toList();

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
                  PageHeading(
                    eyebrow: 'Sync',
                    title: 'Accounts',
                    subtitle:
                        'Bring your PC and console libraries into one place',
                    trailing: CircleIconButton(
                      icon: Icons.add_link_rounded,
                      tooltip: 'Link account',
                      active: true,
                      onTap: () => _addAccount(context),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _SyncAllCard(
                    syncing: store.isSyncingAll,
                    message: store.syncAllMessage,
                    enabled: liveConfigured.isNotEmpty && !store.isSyncingAll,
                    liveCount: liveConfigured.length,
                    onSync: () => _syncAll(context),
                  ),
                  const SizedBox(height: 24),
                  SectionHeader(
                    title: 'Linked accounts',
                    subtitle: accounts.isEmpty
                        ? 'No profiles linked yet'
                        : '${accounts.length} profile${accounts.length == 1 ? '' : 's'}',
                  ),
                  if (accounts.isEmpty)
                    EmptyState(
                      icon: Icons.link_rounded,
                      title: 'Connect your first account',
                      message: 'Steam and RetroAchievements sync automatically. Epic, PlayStation and Xbox can be linked as manual profiles.',
                      compact: true,
                      actions: [
                        NoviumButton(
                          label: 'Link account',
                          icon: Icons.add_link_rounded,
                          compact: true,
                          onPressed: () => _addAccount(context),
                        ),
                      ],
                    )
                  else
                    for (final account in accounts) ...[
                      _AccountCard(
                        account: account,
                        store: store,
                        onSync: () => _syncAccount(context, account),
                        onEdit: () => _addAccount(context, existing: account),
                        onDelete: () => _deleteAccount(context, account),
                        onOpenProfile: () => _openProfile(context, account),
                      ),
                      const SizedBox(height: 11),
                    ],
                  const SizedBox(height: 26),
                  const SectionHeader(
                    title: 'Link a platform',
                    subtitle: 'Steam and RetroAchievements use official APIs',
                  ),
                  for (final provider in AccountProvider.values) ...[
                    _ProviderTile(
                      provider: provider,
                      onTap: () => _addAccount(context, provider: provider),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 12),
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
                          'API keys stay on this device and are never included in JSON snapshots or Google Drive backups. Epic, PlayStation and Xbox do not expose public achievement APIs, so those accounts are manual profile links.',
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

class _SyncAllCard extends StatelessWidget {
  const _SyncAllCard({
    required this.syncing,
    required this.message,
    required this.enabled,
    required this.liveCount,
    required this.onSync,
  });

  final bool syncing;
  final String message;
  final bool enabled;
  final int liveCount;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(palette.surface, palette.accent, 0.17)!,
            palette.surface,
            Color.lerp(palette.surface, palette.accent2, 0.08)!,
          ],
        ),
        border: Border.all(color: palette.accent.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: palette.accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.accent.withValues(alpha: 0.25)),
            ),
            child: syncing
                ? Padding(
                    padding: const EdgeInsets.all(13),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: palette.accent,
                    ),
                  )
                : Icon(
                    Icons.cloud_sync_rounded,
                    color: palette.accent,
                    size: 23,
                  ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sync all live accounts',
                  style: context.texts.titleMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  message.isNotEmpty
                      ? message
                      : liveCount == 0
                      ? 'Add Steam or RetroAchievements credentials to enable sync.'
                      : '$liveCount account${liveCount == 1 ? '' : 's'} ready to sync.',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.bodySmall?.copyWith(
                    color: palette.textSecondary,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          NoviumButton(
            label: syncing ? 'Syncing' : 'Sync',
            icon: Icons.sync_rounded,
            compact: true,
            loading: syncing,
            onPressed: enabled ? onSync : null,
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.account,
    required this.store,
    required this.onSync,
    required this.onEdit,
    required this.onDelete,
    required this.onOpenProfile,
  });

  final Account account;
  final AppStore store;
  final VoidCallback onSync;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final syncing = store.isSyncingAccount(account.id);
    final progress = store.syncProgressFor(account.id);
    final live = account.provider.supportsLiveSync;
    final configured = account.isConfiguredForLiveSync;

    String statusLine;
    if (syncing && progress.isNotEmpty) {
      statusLine = progress;
    } else if (account.lastSyncMessage.isNotEmpty) {
      statusLine = account.lastSyncMessage;
    } else if (live && !configured) {
      statusLine = 'Add an API key to enable sync';
    } else if (live) {
      statusLine = 'Ready to sync';
    } else {
      statusLine = account.profileUrl.isNotEmpty
          ? 'Profile linked'
          : 'Manual profile link';
    }

    return NoviumCard(
      padding: const EdgeInsets.all(14),
      borderRadius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: account.provider.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: account.provider.color.withValues(alpha: 0.24),
                  ),
                ),
                child: Icon(
                  account.provider.icon,
                  color: account.provider.color,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            account.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: live
                                ? (configured
                                      ? palette.success.withValues(alpha: 0.13)
                                      : palette.warning.withValues(alpha: 0.13))
                                : palette.surfaceHigh,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            live
                                ? (configured ? 'LIVE' : 'NEEDS KEY')
                                : 'MANUAL',
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.65,
                              color: live
                                  ? (configured
                                        ? palette.success
                                        : palette.warning)
                                  : palette.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${account.provider.label}${account.handle.isNotEmpty && account.handle != account.displayName ? ' · ${account.handle}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.bodySmall?.copyWith(
                        color: palette.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (syncing)
                          SizedBox(
                            width: 11,
                            height: 11,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.7,
                              color: palette.accent,
                            ),
                          )
                        else
                          Icon(
                            account.lastSyncMessage.toLowerCase().contains(
                                  'failed',
                                )
                                ? Icons.error_outline_rounded
                                : (live && configured
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.info_outline_rounded),
                            size: 12,
                            color:
                                account.lastSyncMessage.toLowerCase().contains(
                                  'failed',
                                )
                                ? palette.danger
                                : palette.textMuted,
                          ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            statusLine,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.bodySmall?.copyWith(
                              color:
                                  account.lastSyncMessage
                                      .toLowerCase()
                                      .contains('failed')
                                  ? palette.danger
                                  : palette.textSecondary,
                              fontSize: 11.5,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Account options',
                color: palette.surfaceHigh,
                icon: Icon(
                  Icons.more_horiz_rounded,
                  color: palette.textMuted,
                  size: 20,
                ),
                onSelected: (value) {
                  if (value == 'edit') onEdit();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(
                          Icons.edit_outlined,
                          size: 17,
                          color: palette.textSecondary,
                        ),
                        const SizedBox(width: 9),
                        const Text('Edit account'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.link_off_rounded,
                          size: 17,
                          color: palette.danger,
                        ),
                        const SizedBox(width: 9),
                        Text('Unlink', style: TextStyle(color: palette.danger)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              if (live)
                Expanded(
                  child: NoviumButton(
                    label: syncing
                        ? 'Syncing...'
                        : (configured ? 'Sync now' : 'Add API key to sync'),
                    icon: Icons.sync_rounded,
                    compact: true,
                    loading: syncing,
                    variant: configured
                        ? NoviumButtonVariant.primary
                        : NoviumButtonVariant.secondary,
                    onPressed: syncing ? null : (configured ? onSync : onEdit),
                  ),
                )
              else
                Expanded(
                  child: NoviumButton(
                    label: 'Open profile',
                    icon: Icons.open_in_new_rounded,
                    compact: true,
                    variant: NoviumButtonVariant.secondary,
                    onPressed: onOpenProfile,
                  ),
                ),
              const SizedBox(width: 8),
              CircleIconButton(
                icon: Icons.edit_outlined,
                tooltip: 'Edit account',
                size: 36,
                iconSize: 16,
                onTap: onEdit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({required this.provider, required this.onTap});

  final AccountProvider provider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return PressableScale(
      onTap: onTap,
      scale: 0.985,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: palette.surface.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: provider.color.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: provider.color.withValues(alpha: 0.22),
                ),
              ),
              child: Icon(provider.icon, color: provider.color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    provider.label,
                    style: context.texts.titleSmall?.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    provider.description,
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
            Icon(Icons.add_rounded, color: palette.accent, size: 20),
          ],
        ),
      ),
    );
  }
}
