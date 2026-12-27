import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../utils/json_utils.dart';

class DriveSyncException implements Exception {
  DriveSyncException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class DriveNotConfiguredException extends DriveSyncException {
  DriveNotConfiguredException(super.message);
}

class DriveAccountInfo {
  const DriveAccountInfo({required this.email, this.displayName});
  final String email;
  final String? displayName;
}

class DriveRemoteSnapshot {
  const DriveRemoteSnapshot({
    required this.json,
    required this.fileId,
    this.modifiedTime,
  });

  final String json;
  final String fileId;
  final DateTime? modifiedTime;
}

class DriveUploadResult {
  const DriveUploadResult({required this.fileId, this.modifiedTime});
  final String fileId;
  final DateTime? modifiedTime;
}

class DriveFileMetadata {
  const DriveFileMetadata({
    required this.fileId,
    this.modifiedTime,
    this.size,
  });

  final String fileId;
  final DateTime? modifiedTime;
  final int? size;
}

typedef DriveAuthHeadersProvider = Future<Map<String, String>> Function({
  required bool interactive,
});
typedef DriveAccountProvider = Future<DriveAccountInfo> Function({
  required bool interactive,
});

/// Syncs a single `novium-sync.json` snapshot in the user's private Google
/// Drive `appDataFolder`.
///
/// Google Sign-In requires a Google Cloud OAuth client. Configure it with
/// `--dart-define=GOOGLE_CLIENT_ID=...` / `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`
/// or enter it under Settings -> Cloud sync. The appDataFolder scope only
/// grants access to this app's hidden configuration folder, not the rest of
/// the user's Drive.
class GoogleDriveService {
  GoogleDriveService({
    http.Client? client,
    GoogleSignIn? signIn,
    this.authHeadersProvider,
    this.accountProvider,
  }) : _client = client ?? http.Client(),
       _signIn = signIn ?? GoogleSignIn.instance;

  final http.Client _client;
  final GoogleSignIn _signIn;
  final DriveAuthHeadersProvider? authHeadersProvider;
  final DriveAccountProvider? accountProvider;

  static const String scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const String fileName = 'novium-sync.json';
  static const String _driveApi = 'https://www.googleapis.com/drive/v3/files';
  static const String _uploadApi =
      'https://www.googleapis.com/upload/drive/v3/files';

  String? _initKey;
  GoogleSignInAccount? _account;

  static const String envClientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
  static const String envServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  bool isConfigured({String clientId = '', String serverClientId = ''}) {
    return _resolveClientId(clientId).isNotEmpty ||
        _resolveServerClientId(serverClientId).isNotEmpty;
  }

  String _resolveClientId(String clientId) =>
      clientId.trim().isNotEmpty ? clientId.trim() : envClientId.trim();

  String _resolveServerClientId(String serverClientId) =>
      serverClientId.trim().isNotEmpty
      ? serverClientId.trim()
      : envServerClientId.trim();

  Future<DriveAccountInfo> signIn({
    String clientId = '',
    String serverClientId = '',
  }) async {
    if (accountProvider != null) {
      return accountProvider!(interactive: true);
    }
    final account = await _ensureAccount(
      clientId: clientId,
      serverClientId: serverClientId,
      interactive: true,
    );
    return DriveAccountInfo(
      email: account.email,
      displayName: account.displayName,
    );
  }

  Future<DriveAccountInfo?> currentAccount({
    String clientId = '',
    String serverClientId = '',
  }) async {
    if (accountProvider != null) return null;
    try {
      final account = await _ensureAccount(
        clientId: clientId,
        serverClientId: serverClientId,
        interactive: false,
      );
      return DriveAccountInfo(
        email: account.email,
        displayName: account.displayName,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> signOut() async {
    _account = null;
    if (accountProvider != null || authHeadersProvider != null) return;
    try {
      await _signIn.signOut();
    } catch (_) {
      // Already signed out or plugin unavailable.
    }
  }

  Future<void> disconnect() async {
    _account = null;
    if (accountProvider != null || authHeadersProvider != null) return;
    try {
      await _signIn.disconnect();
    } catch (_) {
      try {
        await _signIn.signOut();
      } catch (_) {}
    }
  }

  Future<DriveUploadResult> uploadSnapshot(
    String json, {
    String clientId = '',
    String serverClientId = '',
    bool interactive = true,
  }) async {
    final headers = await _headers(
      clientId: clientId,
      serverClientId: serverClientId,
      interactive: interactive,
    );
    final existing = await _findSyncFile(headers);
    final uploadHeaders = {
      ...headers,
      'Content-Type': 'application/json; charset=utf-8',
    };
    http.Response response;
    if (existing != null) {
      response = await _request(
        () => _client.patch(
          Uri.parse(
            '$_uploadApi/${existing.id}?uploadType=media&fields=id,name,modifiedTime,size',
          ),
          headers: uploadHeaders,
          body: utf8.encode(json),
        ),
      );
    } else {
      final create = await _request(
        () => _client.post(
          Uri.parse('$_driveApi?fields=id,name,modifiedTime,size'),
          headers: uploadHeaders,
          body: utf8.encode(
            jsonEncode({
              'name': fileName,
              'parents': ['appDataFolder'],
              'mimeType': 'application/json',
            }),
          ),
        ),
      );
      _ensureOk(create, action: 'create the sync file');
      final created = _decodeMap(create.body);
      final fileId = pickString(created, ['id']);
      if (fileId.isEmpty) {
        throw DriveSyncException('Google Drive did not return a file id.');
      }
      response = await _request(
        () => _client.patch(
          Uri.parse(
            '$_uploadApi/$fileId?uploadType=media&fields=id,name,modifiedTime,size',
          ),
          headers: uploadHeaders,
          body: utf8.encode(json),
        ),
      );
    }
    _ensureOk(response, action: 'upload your snapshot');
    final updated = _decodeMap(response.body);
    return DriveUploadResult(
      fileId: pickString(updated, ['id'], existing?.id ?? ''),
      modifiedTime: parseDate(pickValue(updated, ['modifiedTime'])),
    );
  }

  Future<DriveFileMetadata?> fetchRemoteMetadata({
    String clientId = '',
    String serverClientId = '',
    bool interactive = false,
  }) async {
    final headers = await _headers(
      clientId: clientId,
      serverClientId: serverClientId,
      interactive: interactive,
    );
    final existing = await _findSyncFile(headers);
    if (existing == null) return null;
    final rawSize = existing.raw['size'];
    final size = rawSize is num
        ? rawSize.toInt()
        : int.tryParse(rawSize?.toString() ?? '');
    return DriveFileMetadata(
      fileId: existing.id,
      modifiedTime: parseDate(pickValue(existing.raw, ['modifiedTime'])),
      size: size,
    );
  }

  Future<DriveRemoteSnapshot?> downloadSnapshot({
    String clientId = '',
    String serverClientId = '',
    bool interactive = true,
  }) async {
    final headers = await _headers(
      clientId: clientId,
      serverClientId: serverClientId,
      interactive: interactive,
    );
    final existing = await _findSyncFile(headers);
    if (existing == null) return null;
    final response = await _request(
      () => _client.get(
        Uri.parse('$_driveApi/${existing.id}?alt=media'),
        headers: headers,
      ),
    );
    _ensureOk(response, action: 'download your snapshot');
    return DriveRemoteSnapshot(
      json: utf8.decode(response.bodyBytes),
      fileId: existing.id,
      modifiedTime: parseDate(pickValue(existing.raw, ['modifiedTime'])),
    );
  }

  Future<_DriveFile?> _findSyncFile(Map<String, String> headers) async {
    final uri = Uri.parse(_driveApi).replace(
      queryParameters: {
        'spaces': 'appDataFolder',
        'q': "name = '$fileName' and trashed = false",
        'fields': 'files(id,name,modifiedTime,size)',
        'pageSize': '10',
      },
    );
    final response = await _request(() => _client.get(uri, headers: headers));
    _ensureOk(response, action: 'look up your sync file');
    final decoded = _decodeMap(response.body);
    final files = decoded['files'];
    if (files is! List || files.isEmpty) return null;
    final first = files.first;
    if (first is! Map) return null;
    final map = Map<String, dynamic>.from(first);
    final id = pickString(map, ['id']);
    if (id.isEmpty) return null;
    return _DriveFile(id, map);
  }

  Future<Map<String, String>> _headers({
    required String clientId,
    required String serverClientId,
    required bool interactive,
  }) async {
    if (authHeadersProvider != null) {
      try {
        return await authHeadersProvider!(interactive: interactive);
      } catch (error) {
        throw DriveSyncException(_describeError(error));
      }
    }
    final account = await _ensureAccount(
      clientId: clientId,
      serverClientId: serverClientId,
      interactive: interactive,
    );
    try {
      final headers = await account.authorizationClient.authorizationHeaders(
        const [scope],
        promptIfNecessary: interactive,
      );
      if (headers != null) return headers;
      throw DriveSyncException(
        'Google Drive access was not granted. Reconnect and allow Drive access.',
      );
    } on GoogleSignInException catch (error) {
      throw DriveSyncException(_describeGoogleSignInError(error));
    }
  }

  Future<GoogleSignInAccount> _ensureAccount({
    required String clientId,
    required String serverClientId,
    required bool interactive,
  }) async {
    if (_account != null) return _account!;
    final resolvedClient = _resolveClientId(clientId);
    final resolvedServer = _resolveServerClientId(serverClientId);
    if (resolvedClient.isEmpty && resolvedServer.isEmpty) {
      throw DriveNotConfiguredException(
        'Google Drive sign-in is not configured in this build yet.',
      );
    }
    final initKey = '$resolvedClient|$resolvedServer';
    if (_initKey != initKey) {
      try {
        await _signIn.initialize(
          clientId: resolvedClient.isEmpty ? null : resolvedClient,
          serverClientId: resolvedServer.isEmpty ? null : resolvedServer,
        );
        _initKey = initKey;
      } catch (error) {
        throw DriveSyncException(
          'Google Sign-In could not start on this platform. Check the OAuth client configuration.',
          statusCode: 0,
        );
      }
    }
    try {
      final lightweight = _signIn.attemptLightweightAuthentication();
      if (lightweight != null) {
        final account = await lightweight;
        if (account != null) {
          _account = account;
          return account;
        }
      }
    } catch (_) {
      // Fall through to interactive sign-in or a clear error.
    }
    if (!interactive) {
      throw DriveSyncException('Connect Google Drive first.', statusCode: 401);
    }
    if (!_signIn.supportsAuthenticate()) {
      throw DriveSyncException(
        kIsWeb
            ? 'Interactive Google sign-in is not available in the web preview. Use the Android or iOS app, or export/import a JSON snapshot.'
            : 'Google sign-in is not available on this device.',
      );
    }
    try {
      final account = await _signIn.authenticate(scopeHint: const [scope]);
      _account = account;
      return account;
    } on GoogleSignInException catch (error) {
      throw DriveSyncException(_describeGoogleSignInError(error));
    }
  }

  String _describeGoogleSignInError(GoogleSignInException error) {
    switch (error.code) {
      case GoogleSignInExceptionCode.canceled:
        return 'Google sign-in was canceled.';
      case GoogleSignInExceptionCode.interrupted:
        return 'Google sign-in was interrupted. Try again.';
      case GoogleSignInExceptionCode.uiUnavailable:
        return 'Google sign-in UI is unavailable right now. Try again in a moment.';
      case GoogleSignInExceptionCode.clientConfigurationError:
        return 'Google Sign-In is not configured for this build. Check the OAuth client ID and app signing certificate.';
      default:
        final detail = error.description?.trim();
        return detail == null || detail.isEmpty
            ? 'Google sign-in failed. Please try again.'
            : 'Google sign-in failed: $detail';
    }
  }

  String _describeError(Object error) {
    if (error is DriveSyncException) return error.message;
    return 'Google sign-in failed. Please try again.';
  }

  Future<http.Response> _request(Future<http.Response> Function() send) async {
    try {
      return await send().timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw DriveSyncException(
        'Google Drive took too long to respond. Check your connection.',
      );
    } on http.ClientException {
      throw DriveSyncException(
        'Could not reach Google Drive. Check your internet connection.',
      );
    } catch (error) {
      if (error is DriveSyncException) rethrow;
      throw DriveSyncException(
        'Could not reach Google Drive. Check your internet connection.',
      );
    }
  }

  void _ensureOk(http.Response response, {required String action}) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    if (response.statusCode == 401) {
      throw DriveSyncException(
        'Google Drive session expired. Reconnect your Google account and try again.',
        statusCode: 401,
      );
    }
    if (response.statusCode == 403) {
      throw DriveSyncException(
        'Google Drive denied access. Make sure Drive access is enabled for Novium.',
        statusCode: 403,
      );
    }
    throw DriveSyncException(
      'Could not $action (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }

  Map<String, dynamic> _decodeMap(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }
}

class _DriveFile {
  const _DriveFile(this.id, this.raw);
  final String id;
  final Map<String, dynamic> raw;
}
