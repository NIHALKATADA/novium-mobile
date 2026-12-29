import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'key_value_store.dart';

/// Atomic file-backed [KeyValueStore] inside the app's private documents folder.
class DocumentFileKeyValueStore implements KeyValueStore {
  DocumentFileKeyValueStore(this._dir);

  final Directory _dir;

  File _fileFor(String key) {
    final safe = key.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
    return File('${_dir.path}${Platform.pathSeparator}$safe.json');
  }

  @override
  Future<String?> read(String key) async {
    final file = _fileFor(key);
    try {
      if (!await file.exists()) return null;
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    final file = _fileFor(key);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(value, flush: true);
    if (await file.exists()) {
      try {
        await tmp.rename(file.path);
        return;
      } catch (_) {
        // Windows rename-over-existing fallback.
        await file.delete();
      }
    }
    await tmp.rename(file.path);
  }

  @override
  Future<void> remove(String key) async {
    final file = _fileFor(key);
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}

Future<KeyValueStore?> createDocumentFileStore() async {
  if (kIsWeb) return null;
  try {
    final docs = await getApplicationDocumentsDirectory();
    final storeDir = Directory(
      '${docs.path}${Platform.pathSeparator}novium_store',
    );
    await storeDir.create(recursive: true);
    return DocumentFileKeyValueStore(storeDir);
  } catch (_) {
    return null;
  }
}
