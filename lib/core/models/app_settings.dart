import '../utils/json_utils.dart';

class AppSettings {
  const AppSettings({
    this.accentId = 'mono',
    this.oledBlack = true,
    this.libraryGridView = true,
    this.driveEmail,
    this.driveClientId = '',
    this.driveServerClientId = '',
    this.lastDriveSyncAt,
    this.lastDriveSyncMessage = '',
    this.lastDriveRemoteFingerprint = '',
    this.defaultPlatformId = 'steam',
  });

  final String accentId;
  final bool oledBlack;
  final bool libraryGridView;
  final String? driveEmail;
  final String driveClientId;
  final String driveServerClientId;
  final DateTime? lastDriveSyncAt;
  final String lastDriveSyncMessage;
  final String lastDriveRemoteFingerprint;
  final String defaultPlatformId;

  static const AppSettings defaults = AppSettings();

  bool get hasDriveAccount =>
      driveEmail != null && driveEmail!.trim().isNotEmpty;

  AppSettings copyWith({
    String? accentId,
    bool? oledBlack,
    bool? libraryGridView,
    Object? driveEmail = _unset,
    String? driveClientId,
    String? driveServerClientId,
    Object? lastDriveSyncAt = _unset,
    String? lastDriveSyncMessage,
    String? lastDriveRemoteFingerprint,
    String? defaultPlatformId,
  }) {
    return AppSettings(
      accentId: accentId ?? this.accentId,
      oledBlack: oledBlack ?? this.oledBlack,
      libraryGridView: libraryGridView ?? this.libraryGridView,
      driveEmail: identical(driveEmail, _unset)
          ? this.driveEmail
          : driveEmail as String?,
      driveClientId: driveClientId ?? this.driveClientId,
      driveServerClientId: driveServerClientId ?? this.driveServerClientId,
      lastDriveSyncAt: identical(lastDriveSyncAt, _unset)
          ? this.lastDriveSyncAt
          : lastDriveSyncAt as DateTime?,
      lastDriveSyncMessage: lastDriveSyncMessage ?? this.lastDriveSyncMessage,
      lastDriveRemoteFingerprint:
          lastDriveRemoteFingerprint ?? this.lastDriveRemoteFingerprint,
      defaultPlatformId: defaultPlatformId ?? this.defaultPlatformId,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'accentId': accentId,
      'oledBlack': oledBlack,
      'libraryGridView': libraryGridView,
      if (driveEmail != null) 'driveEmail': driveEmail,
      if (driveClientId.isNotEmpty) 'driveClientId': driveClientId,
      if (driveServerClientId.isNotEmpty)
        'driveServerClientId': driveServerClientId,
      if (lastDriveSyncAt != null)
        'lastDriveSyncAt': dateToJson(lastDriveSyncAt),
      if (lastDriveSyncMessage.isNotEmpty)
        'lastDriveSyncMessage': lastDriveSyncMessage,
      if (lastDriveRemoteFingerprint.isNotEmpty)
        'lastDriveRemoteFingerprint': lastDriveRemoteFingerprint,
      'defaultPlatformId': defaultPlatformId,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final rawAccent = pickString(json, ['accentId', 'accent'], 'mono');
    final accentId = rawAccent == 'violet'
        ? 'mono'
        : (rawAccent == 'cyan' ? 'steel' : rawAccent);
    return AppSettings(
      accentId: accentId,
      oledBlack: pickBool(json, ['oledBlack', 'oled_black'], true),
      libraryGridView: pickBool(json, [
        'libraryGridView',
        'library_grid_view',
      ], true),
      driveEmail: pickString(json, ['driveEmail']).isEmpty
          ? null
          : pickString(json, ['driveEmail']),
      driveClientId: pickString(json, ['driveClientId']),
      driveServerClientId: pickString(json, ['driveServerClientId']),
      lastDriveSyncAt: parseDate(pickValue(json, ['lastDriveSyncAt'])),
      lastDriveSyncMessage: pickString(json, ['lastDriveSyncMessage']),
      lastDriveRemoteFingerprint: pickString(json, [
        'lastDriveRemoteFingerprint',
      ]),
      defaultPlatformId: pickString(json, ['defaultPlatformId'], 'steam'),
    );
  }

  static const Object _unset = Object();
}
