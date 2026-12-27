import '../utils/json_utils.dart';

enum AccountProvider {
  steam('steam', 'Steam', true),
  retroAchievements('retroachievements', 'RetroAchievements', true),
  epic('epic', 'Epic Games', false),
  playStation('playstation', 'PlayStation', false),
  xbox('xbox', 'Xbox', false);

  const AccountProvider(this.id, this.label, this.supportsLiveSync);

  final String id;
  final String label;
  final bool supportsLiveSync;

  static AccountProvider fromId(String? id) {
    final normalized = (id ?? '').toLowerCase().trim();
    for (final provider in values) {
      if (provider.id == normalized) return provider;
    }
    if (normalized.contains('retro')) return AccountProvider.retroAchievements;
    if (normalized.contains('playstation') || normalized == 'psn') {
      return AccountProvider.playStation;
    }
    if (normalized.contains('epic')) return AccountProvider.epic;
    if (normalized.contains('xbox')) return AccountProvider.xbox;
    return AccountProvider.steam;
  }
}

class Account {
  const Account({
    required this.id,
    required this.provider,
    this.label = '',
    this.handle = '',
    this.externalId = '',
    this.credential = '',
    this.profileUrl = '',
    this.note = '',
    this.lastSyncedAt,
    this.lastSyncMessage = '',
    this.autoSync = true,
  });

  final String id;
  final AccountProvider provider;

  /// Friendly display name shown in the accounts list.
  final String label;

  /// Public handle, e.g. Steam persona or RetroAchievements username.
  final String handle;

  /// Provider-specific identifier: SteamID64, RA username/ULID, etc.
  final String externalId;

  /// API key. Stored on-device and omitted from exported snapshots.
  final String credential;
  final String profileUrl;
  final String note;
  final DateTime? lastSyncedAt;
  final String lastSyncMessage;
  final bool autoSync;

  String get displayName {
    if (label.trim().isNotEmpty) return label.trim();
    if (handle.trim().isNotEmpty) return handle.trim();
    if (externalId.trim().isNotEmpty) return externalId.trim();
    return provider.label;
  }

  String get identifier =>
      externalId.trim().isNotEmpty ? externalId.trim() : handle.trim();

  bool get isConfiguredForLiveSync {
    if (!provider.supportsLiveSync) return false;
    if (credential.trim().isEmpty) return false;
    return identifier.isNotEmpty;
  }

  Account copyWith({
    String? id,
    AccountProvider? provider,
    String? label,
    String? handle,
    String? externalId,
    String? credential,
    String? profileUrl,
    String? note,
    Object? lastSyncedAt = _unset,
    String? lastSyncMessage,
    bool? autoSync,
  }) {
    return Account(
      id: id ?? this.id,
      provider: provider ?? this.provider,
      label: label ?? this.label,
      handle: handle ?? this.handle,
      externalId: externalId ?? this.externalId,
      credential: credential ?? this.credential,
      profileUrl: profileUrl ?? this.profileUrl,
      note: note ?? this.note,
      lastSyncedAt: identical(lastSyncedAt, _unset)
          ? this.lastSyncedAt
          : lastSyncedAt as DateTime?,
      lastSyncMessage: lastSyncMessage ?? this.lastSyncMessage,
      autoSync: autoSync ?? this.autoSync,
    );
  }

  /// Serializes the account. API keys are only included for local storage.
  Map<String, dynamic> toJson({bool includeSecrets = true}) {
    return {
      'id': id,
      'provider': provider.id,
      if (label.isNotEmpty) 'label': label,
      if (handle.isNotEmpty) 'handle': handle,
      if (externalId.isNotEmpty) 'externalId': externalId,
      if (includeSecrets && credential.isNotEmpty) 'credential': credential,
      if (profileUrl.isNotEmpty) 'profileUrl': profileUrl,
      if (note.isNotEmpty) 'note': note,
      if (lastSyncedAt != null) 'lastSyncedAt': dateToJson(lastSyncedAt),
      if (lastSyncMessage.isNotEmpty) 'lastSyncMessage': lastSyncMessage,
      'autoSync': autoSync,
    };
  }

  factory Account.fromJson(Map<String, dynamic> json) {
    return Account(
      id: pickString(json, [
        'id',
        'ID',
      ], 'acc_${DateTime.now().microsecondsSinceEpoch}'),
      provider: AccountProvider.fromId(
        pickString(json, ['provider', 'platform', 'type']),
      ),
      label: pickString(json, ['label', 'displayName', 'name']),
      handle: pickString(json, ['handle', 'username', 'personaName']),
      externalId: pickString(json, [
        'externalId',
        'external_id',
        'steamId',
        'steamId64',
      ]),
      credential: pickString(json, ['credential', 'apiKey', 'api_key']),
      profileUrl: pickString(json, ['profileUrl', 'profile_url', 'url']),
      note: pickString(json, ['note', 'notes']),
      lastSyncedAt: parseDate(
        pickValue(json, ['lastSyncedAt', 'last_synced_at']),
      ),
      lastSyncMessage: pickString(json, [
        'lastSyncMessage',
        'last_sync_message',
      ]),
      autoSync: pickBool(json, ['autoSync', 'auto_sync'], true),
    );
  }

  static const Object _unset = Object();
}
