import 'package:material_ui/material_ui.dart';

import '../../../core/models/account.dart';
import '../../../core/state/store_scope.dart';
import '../../../core/theme/novium_theme.dart';
import '../../../core/theme/platform_style.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/pressable_scale.dart';
import '../../widgets/sheet_scaffold.dart';

Future<String?> showAddAccountSheet(
  BuildContext context, {
  Account? account,
  AccountProvider? initialProvider,
}) {
  return showNoviumSheet<String>(
    context,
    builder: (_) =>
        _AddAccountSheet(account: account, initialProvider: initialProvider),
  );
}

class _AddAccountSheet extends StatefulWidget {
  const _AddAccountSheet({this.account, this.initialProvider});

  final Account? account;
  final AccountProvider? initialProvider;

  @override
  State<_AddAccountSheet> createState() => _AddAccountSheetState();
}

class _AddAccountSheetState extends State<_AddAccountSheet> {
  late AccountProvider? _provider;
  late final TextEditingController _labelController;
  late final TextEditingController _identifierController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _profileUrlController;
  late final TextEditingController _noteController;
  bool _obscureKey = true;
  bool _saving = false;
  String? _identifierError;

  bool get _isEditing => widget.account != null;

  @override
  void initState() {
    super.initState();
    final account = widget.account;
    _provider = account?.provider ?? widget.initialProvider;
    _labelController = TextEditingController(text: account?.label ?? '');
    final identifier = account == null
        ? ''
        : (account.provider == AccountProvider.steam
              ? account.externalId
              : (account.externalId.isNotEmpty
                    ? account.externalId
                    : account.handle));
    _identifierController = TextEditingController(text: identifier);
    _apiKeyController = TextEditingController(text: account?.credential ?? '');
    _profileUrlController = TextEditingController(
      text: account?.profileUrl ?? '',
    );
    _noteController = TextEditingController(text: account?.note ?? '');
  }

  @override
  void dispose() {
    _labelController.dispose();
    _identifierController.dispose();
    _apiKeyController.dispose();
    _profileUrlController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final provider = _provider;
    if (provider == null) return;
    final identifier = _identifierController.text.trim();
    if (identifier.isEmpty) {
      setState(() => _identifierError = 'Add your ${provider.handleLabel}.');
      return;
    }
    if (provider == AccountProvider.steam &&
        !RegExp(r'^\d{17}$').hasMatch(identifier)) {
      setState(() => _identifierError = 'SteamID64 must be a 17-digit number.');
      return;
    }
    final store = StoreScope.of(context);
    final now = DateTime.now().toUtc();
    final account = Account(
      id: widget.account?.id ?? 'acc_${now.microsecondsSinceEpoch}',
      provider: provider,
      label: _labelController.text.trim(),
      handle: provider == AccountProvider.steam
          ? (widget.account?.handle ?? '')
          : identifier,
      externalId: identifier,
      credential: provider.supportsLiveSync
          ? _apiKeyController.text.trim()
          : '',
      profileUrl: _profileUrlController.text.trim(),
      note: _noteController.text.trim(),
      lastSyncedAt: widget.account?.lastSyncedAt,
      lastSyncMessage: widget.account?.lastSyncMessage ?? '',
      autoSync: widget.account?.autoSync ?? true,
    );

    setState(() {
      _saving = true;
      _identifierError = null;
    });
    try {
      if (widget.account != null) {
        await store.updateAccount(account);
      } else {
        await store.addAccount(account);
      }
      if (mounted) Navigator.of(context).pop(account.id);
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        setState(() => _identifierError = store.describeError(error));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final provider = _provider;
    if (provider == null) {
      return NoviumSheet(
        title: 'Link an account',
        subtitle: 'Choose a platform to import or link your profile.',
        heightFactor: 0.78,
        child: Column(
          children: [
            for (final option in AccountProvider.values) ...[
              _ProviderOptionTile(
                provider: option,
                onTap: () => setState(() => _provider = option),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      );
    }

    final isLive = provider.supportsLiveSync;
    final keyLabel = provider == AccountProvider.steam
        ? 'Steam Web API Key'
        : 'Web API Key';
    final keyHint = provider == AccountProvider.steam
        ? 'Get one at steamcommunity.com/dev/apikey. Stored on this device only.'
        : 'Found on retroachievements.org/settings. Stored on this device only.';

    return NoviumSheet(
      title: _isEditing ? 'Edit ${provider.label}' : 'Link ${provider.label}',
      subtitle: provider.description,
      heightFactor: 0.86,
      footer: Row(
        children: [
          Expanded(
            child: NoviumButton(
              label: 'Back',
              variant: NoviumButtonVariant.secondary,
              onPressed: _saving
                  ? null
                  : () {
                      if (_isEditing) {
                        Navigator.of(context).maybePop();
                      } else {
                        setState(() => _provider = null);
                      }
                    },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: NoviumButton(
              label: isLive && _apiKeyController.text.trim().isNotEmpty
                  ? 'Save & sync'
                  : 'Save account',
              icon: isLive ? Icons.sync_rounded : Icons.link_rounded,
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
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: provider.color.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: provider.color.withValues(alpha: 0.24)),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: provider.color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(provider.icon, color: provider.color, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isLive ? 'Live sync available' : 'Manual profile link',
                        style: context.texts.titleSmall?.copyWith(
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isLive
                            ? 'Imports library, progress and achievements from the official API.'
                            : 'Links your profile for reference; add games manually to track achievements.',
                        style: context.texts.bodySmall?.copyWith(
                          color: palette.textSecondary,
                          height: 1.35,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SheetLabel('Display name (optional)', top: 18),
          TextField(
            key: const ValueKey('account-name'),
            controller: _labelController,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              hintText: _isEditing
                  ? 'How this account appears in Novium'
                  : 'e.g. Main Steam account',
              prefixIcon: const Icon(Icons.badge_rounded),
            ),
          ),
          SheetLabel(provider.handleLabel),
          TextField(
            key: const ValueKey('account-identifier'),
            controller: _identifierController,
            keyboardType: provider == AccountProvider.steam
                ? TextInputType.number
                : TextInputType.text,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_identifierError != null) {
                setState(() => _identifierError = null);
              }
            },
            decoration: InputDecoration(
              hintText: _handleHint(provider),
              errorText: _identifierError,
              prefixIcon: Icon(provider.icon),
            ),
          ),
          if (isLive) ...[
            SheetLabel(keyLabel),
            TextField(
              key: const ValueKey('account-api-key'),
              controller: _apiKeyController,
              obscureText: _obscureKey,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Paste your API key',
                helperText: keyHint,
                helperMaxLines: 2,
                prefixIcon: const Icon(Icons.key_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscureKey ? 'Show API key' : 'Hide API key',
                  icon: Icon(
                    _obscureKey
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded,
                    size: 19,
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
            ),
          ],
          SheetLabel('Profile URL (optional)'),
          TextField(
            controller: _profileUrlController,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              hintText: 'https://...',
              prefixIcon: Icon(Icons.link_rounded),
            ),
          ),
          SheetLabel('Note (optional)'),
          TextField(
            controller: _noteController,
            maxLines: 2,
            minLines: 1,
            decoration: const InputDecoration(
              hintText: 'Region, secondary profile, reminders...',
              prefixIcon: Icon(Icons.notes_rounded),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 15,
                color: palette.textMuted,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'API keys are stored locally on this device and are never included in exported or Google Drive snapshots.',
                  style: context.texts.bodySmall?.copyWith(
                    color: palette.textMuted,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _handleHint(AccountProvider provider) {
    switch (provider) {
      case AccountProvider.steam:
        return '7656119...';
      case AccountProvider.retroAchievements:
        return 'RetroAchievements username';
      case AccountProvider.epic:
        return 'Epic display name';
      case AccountProvider.playStation:
        return 'PSN ID';
      case AccountProvider.xbox:
        return 'Xbox gamertag';
    }
  }
}

class _ProviderOptionTile extends StatelessWidget {
  const _ProviderOptionTile({required this.provider, required this.onTap});

  final AccountProvider provider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return PressableScale(
      onTap: onTap,
      scale: 0.985,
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
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: provider.color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: provider.color.withValues(alpha: 0.22),
                ),
              ),
              child: Icon(provider.icon, color: provider.color, size: 22),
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
                          provider.label,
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
                          color: provider.supportsLiveSync
                              ? palette.success.withValues(alpha: 0.13)
                              : palette.surfaceHigh,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          provider.supportsLiveSync ? 'LIVE SYNC' : 'MANUAL',
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                            color: provider.supportsLiveSync
                                ? palette.success
                                : palette.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    provider.description,
                    maxLines: 2,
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
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded, color: palette.textMuted),
          ],
        ),
      ),
    );
  }
}
