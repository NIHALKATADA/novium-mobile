import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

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
  static const int maxSnapshotBytes = 16 * 1024 * 1024;
  static const String _driveApi = 'https://www.googleapis.com/drive/v3/files';
  static const String _uploadApi =
      'https://www.googleapis.com/upload/drive/v3/files';

  String? _initKey;
  GoogleSignInAccount? _account;
  String? _cachedFileId;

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
    _cachedFileId = null;
    if (accountProvider != null || authHeadersProvider != null) return;
    try {
      await _signIn.signOut();
    } catch (_) {
      // Already signed out or plugin unavailable.
    }
  }

  Future<void> disconnect() async {
    _account = null;
    _cachedFileId = null;
    if (accountProvider != null || authHeadersProvider != null) return;
    try {
      await _signIn.disconnect();
      return;
    } catch (_) {
      // Fall back to a local sign-out so the device no longer reconnects
      // automatically; surface an error if Google could not be reached at all.
    }
    try {
      await _signIn.signOut();
    } catch (_) {
      throw DriveSyncException(
        'Could not disconnect Google Drive. Check your connection and try again.',
      );
    }
  }

  Future<DriveUploadResult> uploadSnapshot(
    String json, {
    String clientId = '',
    String serverClientId = '',
    bool interactive = true,
  }) async {
    final payloadBytes = utf8.encode(json);
    if (payloadBytes.length > maxSnapshotBytes) {
      throw DriveSyncException(
        'This snapshot is too large to upload safely (limit ${maxSnapshotBytes ~/ (1024 * 1024)} MB).',
      );
    }
    final headers = await _headers(
      clientId: clientId,
      serverClientId: serverClientId,
      interactive: interactive,
    );
    final uploadHeaders = {
      ...headers,
      'Content-Type': 'application/json; charset=utf-8',
    };
    final cachedId = _cachedFileId;
    if (cachedId != null && cachedId.isNotEmpty) {
      final fastRes = await _request(
        () => _client.patch(
          Uri.parse(
            '$_uploadApi/$cachedId?uploadType=media&fields=id,name,modifiedTime,size',
          ),
          headers: uploadHeaders,
          body: payloadBytes,
        ),
      );
      if (fastRes.statusCode >= 200 && fastRes.statusCode < 300) {
        final updated = _decodeMap(fastRes.body);
        final resultFileId = pickString(updated, ['id'], cachedId);
        if (resultFileId.isNotEmpty) _cachedFileId = resultFileId;
        return DriveUploadResult(
          fileId: resultFileId,
          modifiedTime: parseDate(pickValue(updated, ['modifiedTime'])),
        );
      }
      if (fastRes.statusCode == 404) {
        _cachedFileId = null;
      } else {
        _ensureOk(fastRes, action: 'upload your snapshot');
      }
    }
    final existing = await _findSyncFile(headers);
    http.Response response;
    if (existing != null) {
      response = await _request(
        () => _client.patch(
          Uri.parse(
            '$_uploadApi/${existing.id}?uploadType=media&fields=id,name,modifiedTime,size',
          ),
          headers: uploadHeaders,
          body: payloadBytes,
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
      try {
        response = await _request(
          () => _client.patch(
            Uri.parse(
              '$_uploadApi/$fileId?uploadType=media&fields=id,name,modifiedTime,size',
            ),
            headers: uploadHeaders,
            body: payloadBytes,
          ),
        );
        _ensureOk(response, action: 'upload your snapshot');
      } catch (_) {
        // Do not leave an empty/partial sync file behind if the content
        // upload fails right after creating the metadata entry.
        try {
          await _client
              .delete(Uri.parse('$_driveApi/$fileId'), headers: headers)
              .timeout(const Duration(seconds: 15));
        } catch (_) {}
        rethrow;
      }
    }
    _ensureOk(response, action: 'upload your snapshot');
    final updated = _decodeMap(response.body);
    final resultFileId = pickString(updated, ['id'], existing?.id ?? '');
    if (resultFileId.isNotEmpty) _cachedFileId = resultFileId;
    return DriveUploadResult(
      fileId: resultFileId,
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
    return DriveFileMetadata(
      fileId: existing.id,
      modifiedTime: parseDate(pickValue(existing.raw, ['modifiedTime'])),
      size: _sizeOf(existing.raw),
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
    final size = _sizeOf(existing.raw);
    if (size != null && size > maxSnapshotBytes) {
      throw DriveSyncException(
        'The Google Drive snapshot is too large to download safely (limit ${maxSnapshotBytes ~/ (1024 * 1024)} MB).',
      );
    }
    if (size == 0) return null;
    final bytes = await _downloadLimitedBytes(
      Uri.parse('$_driveApi/${existing.id}?alt=media'),
      headers,
    );
    String json;
    try {
      json = utf8.decode(bytes);
    } on FormatException {
      throw DriveSyncException(
        'The Google Drive snapshot is not valid UTF-8 text.',
      );
    }
    return DriveRemoteSnapshot(
      json: json,
      fileId: existing.id,
      modifiedTime: parseDate(pickValue(existing.raw, ['modifiedTime'])),
    );
  }

  Future<List<int>> _downloadLimitedBytes(
    Uri uri,
    Map<String, String> headers,
  ) async {
    const overallLimit = Duration(seconds: 90);
    final deadline = DateTime.now().add(overallLimit);
    final request = http.Request('GET', uri)..headers.addAll(headers);
    try {
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final sub = response.stream.listen((_) {}, onError: (_) {});
        await sub.cancel();
        _throwForStatus(response.statusCode, action: 'download your snapshot');
      }
      final declaredLength = response.contentLength;
      if (declaredLength != null && declaredLength > maxSnapshotBytes) {
        final sub = response.stream.listen((_) {}, onError: (_) {});
        await sub.cancel();
        throw DriveSyncException(
          'The Google Drive snapshot is too large to download safely (limit ${maxSnapshotBytes ~/ (1024 * 1024)} MB).',
        );
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        if (DateTime.now().isAfter(deadline)) {
          throw TimeoutException('Download exceeded overall deadline');
        }
        if (builder.length + chunk.length > maxSnapshotBytes) {
          throw DriveSyncException(
            'The Google Drive snapshot is too large to download safely (limit ${maxSnapshotBytes ~/ (1024 * 1024)} MB).',
          );
        }
        builder.add(chunk);
      }
      return builder.takeBytes();
    } on TimeoutException {
      throw DriveSyncException(
        'Google Drive took too long to respond. Check your connection.',
      );
    } on http.ClientException {
      throw DriveSyncException(
        'Could not reach Google Drive. Check your internet connection.',
      );
    } on DriveSyncException {
      rethrow;
    } catch (_) {
      throw DriveSyncException(
        'Could not reach Google Drive. Check your internet connection.',
      );
    }
  }

  int? _sizeOf(Map<String, dynamic> map) {
    final rawSize = map['size'];
    if (rawSize is num) {
      if (!rawSize.isFinite || rawSize < 0) return null;
      return rawSize.toInt();
    }
    final parsed = int.tryParse(rawSize?.toString() ?? '');
    return parsed == null || parsed < 0 ? null : parsed;
  }

  Future<_DriveFile?> _findSyncFile(Map<String, String> headers) async {
    final uri = Uri.parse(_driveApi).replace(
      queryParameters: {
        'spaces': 'appDataFolder',
        'q': "name = '$fileName' and trashed = false",
        'fields': 'files(id,name,modifiedTime,size)',
        'orderBy': 'modifiedTime desc',
        'pageSize': '10',
      },
    );
    final response = await _request(() => _client.get(uri, headers: headers));
    _ensureOk(response, action: 'look up your sync file');
    final decoded = _decodeMap(response.body);
    final files = decoded['files'];
    if (files is! List || files.isEmpty) {
      _cachedFileId = null;
      return null;
    }
    final candidates = <Map<String, dynamic>>[];
    for (final raw in files) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      if (pickString(map, ['id']).trim().isEmpty) continue;
      candidates.add(map);
    }
    if (candidates.isEmpty) {
      _cachedFileId = null;
      return null;
    }
    // Prefer the newest file even if the server ignores orderBy.
    candidates.sort((a, b) {
      final dateA = parseDate(pickValue(a, ['modifiedTime']));
      final dateB = parseDate(pickValue(b, ['modifiedTime']));
      if (dateA == null && dateB == null) return 0;
      if (dateA == null) return 1;
      if (dateB == null) return -1;
      return dateB.compareTo(dateA);
    });
    final map = candidates.first;
    final foundId = pickString(map, ['id']).trim();
    _cachedFileId = foundId;
    return _DriveFile(foundId, map);
  }

  Future<void> _ensureInitialized({
    required String clientId,
    required String serverClientId,
  }) async {
    final resolvedClient = _resolveClientId(clientId);
    final resolvedServer = _resolveServerClientId(serverClientId);
    if (resolvedClient.isEmpty && resolvedServer.isEmpty) {
      throw DriveNotConfiguredException(
        'Google Drive sign-in is not configured in this build yet.',
      );
    }
    final initKey = '$resolvedClient|$resolvedServer';
    if (_initKey != null && _initKey != initKey) {
      throw DriveSyncException(
        'Google Sign-In client configuration changed. Restart Novium to apply the updated OAuth client IDs.',
        statusCode: 0,
      );
    }
    if (_initKey == null) {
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
  }

  Future<Map<String, String>> _headers({
    required String clientId,
    required String serverClientId,
    required bool interactive,
  }) async {
    if (authHeadersProvider != null) {
      try {
        return await authHeadersProvider!(interactive: interactive);
      } on DriveSyncException {
        rethrow;
      } catch (error) {
        throw DriveSyncException(_describeError(error));
      }
    }
    await _ensureInitialized(
      clientId: clientId,
      serverClientId: serverClientId,
    );
    // First try a completely silent Play Services / platform OAuth token fetch
    // without triggering Credential Manager / One Tap sign-in UI on app open.
    try {
      final silentClient =
          _account?.authorizationClient ?? _signIn.authorizationClient;
      final silentHeaders = await silentClient.authorizationHeaders(
        const [scope],
        promptIfNecessary: false,
      );
      if (silentHeaders != null) return silentHeaders;
    } on GoogleSignInException {
      // Fall through to interactive auth when permitted.
    } catch (_) {
      // Fall through to interactive auth when permitted.
    }
    if (!interactive) {
      throw DriveSyncException(
        'Google Drive session needs reconnect.',
        statusCode: 401,
      );
    }
    final account = await _ensureAccount(
      clientId: clientId,
      serverClientId: serverClientId,
      interactive: true,
    );
    try {
      final headers = await account.authorizationClient.authorizationHeaders(
        const [scope],
        promptIfNecessary: true,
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
    await _ensureInitialized(
      clientId: clientId,
      serverClientId: serverClientId,
    );
    if (_account != null) return _account!;
    if (!interactive) {
      throw DriveSyncException('Connect Google Drive first.', statusCode: 401);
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
      // Fall through to interactive sign-in.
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
    const delays = [Duration(milliseconds: 400), Duration(milliseconds: 1200)];
    for (var attempt = 0; attempt <= delays.length; attempt++) {
      try {
        final response = await send().timeout(const Duration(seconds: 30));
        final retryable =
            response.statusCode == 429 ||
            response.statusCode == 500 ||
            response.statusCode == 502 ||
            response.statusCode == 503 ||
            response.statusCode == 504;
        if (retryable && attempt < delays.length) {
          await Future<void>.delayed(delays[attempt]);
          continue;
        }
        return response;
      } on TimeoutException {
        if (attempt < delays.length) {
          await Future<void>.delayed(delays[attempt]);
          continue;
        }
        throw DriveSyncException(
          'Google Drive took too long to respond. Check your connection.',
        );
      } on http.ClientException {
        if (attempt < delays.length) {
          await Future<void>.delayed(delays[attempt]);
          continue;
        }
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
    throw DriveSyncException(
      'Could not reach Google Drive. Check your internet connection.',
    );
  }

  void _ensureOk(http.Response response, {required String action}) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    _throwForStatus(response.statusCode, action: action);
  }

  Never _throwForStatus(int statusCode, {required String action}) {
    if (statusCode == 401) {
      _account = null;
      throw DriveSyncException(
        'Google Drive session expired. Reconnect your Google account and try again.',
        statusCode: 401,
      );
    }
    if (statusCode == 403) {
      throw DriveSyncException(
        'Google Drive denied access. Make sure Drive access is enabled for Novium.',
        statusCode: 403,
      );
    }
    throw DriveSyncException(
      'Could not $action (HTTP $statusCode).',
      statusCode: statusCode,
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
