import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native file save/pick bridge backed by Android's Storage Access Framework
/// (`ACTION_CREATE_DOCUMENT` / `ACTION_OPEN_DOCUMENT`) so multi-MB Novium
/// snapshots can be exported and imported cleanly without clipboard limits.
class SnapshotFileService {
  const SnapshotFileService._();

  static const MethodChannel _channel = MethodChannel(
    'com.novium.novium_mobile/files',
  );

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Opens the native save-file sheet and writes [content] as UTF-8 JSON.
  /// Returns `true` if saved, `false` if the user cancelled.
  static Future<bool> saveJsonFile({
    required String fileName,
    required String content,
  }) async {
    if (!isSupported) return false;
    final saved = await _channel.invokeMethod<bool>('saveJsonFile', {
      'fileName': fileName,
      'content': content,
    });
    return saved == true;
  }

  /// Opens the native document picker and returns the chosen UTF-8 JSON text,
  /// or `null` if cancelled.
  static Future<String?> pickJsonFile() async {
    if (!isSupported) return null;
    return _channel.invokeMethod<String>('pickJsonFile');
  }
}
