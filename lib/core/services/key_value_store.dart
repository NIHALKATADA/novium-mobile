import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_store_stub.dart'
    if (dart.library.io) 'file_store_io.dart' as file_impl;

abstract class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

class SharedPreferencesStore implements KeyValueStore {
  SharedPreferencesStore(this._prefs);

  final SharedPreferences _prefs;

  @override
  Future<String?> read(String key) async => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) async {
    await _prefs.setString(key, value);
  }

  @override
  Future<void> remove(String key) async {
    await _prefs.remove(key);
  }
}

/// Hybrid native store: keeps small settings in `SharedPreferences` and moves
/// large library/account JSON payloads to atomic files in app documents
/// storage, seamlessly migrating any legacy `SharedPreferences` blobs on first
/// read so Android never rewrites multi-megabyte SharedPreferences XML files.
class HybridFileKeyValueStore implements KeyValueStore {
  HybridFileKeyValueStore._(this._prefs, this._fileStore);

  static const Set<String> _fileBackedPrefixes = {
    'novium.games.',
    'novium.accounts.',
  };

  final SharedPreferences _prefs;
  final KeyValueStore? _fileStore;

  static Future<KeyValueStore> create(SharedPreferences prefs) async {
    if (kIsWeb) return SharedPreferencesStore(prefs);
    final fileStore = await file_impl.createDocumentFileStore();
    if (fileStore == null) return SharedPreferencesStore(prefs);
    return HybridFileKeyValueStore._(prefs, fileStore);
  }

  bool _isFileKey(String key) =>
      _fileStore != null &&
      _fileBackedPrefixes.any((prefix) => key.startsWith(prefix));

  @override
  Future<String?> read(String key) async {
    if (!_isFileKey(key)) return _prefs.getString(key);
    final fromFile = await _fileStore!.read(key);
    if (fromFile != null) return fromFile;
    // One-time transparent migration from legacy SharedPreferences blob.
    final legacy = _prefs.getString(key);
    if (legacy != null && legacy.isNotEmpty) {
      await _fileStore.write(key, legacy);
      await _prefs.remove(key);
      return legacy;
    }
    return null;
  }

  @override
  Future<void> write(String key, String value) async {
    if (!_isFileKey(key)) {
      await _prefs.setString(key, value);
      return;
    }
    await _fileStore!.write(key, value);
    if (_prefs.containsKey(key)) {
      await _prefs.remove(key);
    }
  }

  @override
  Future<void> remove(String key) async {
    if (_isFileKey(key)) {
      await _fileStore!.remove(key);
    }
    if (_prefs.containsKey(key)) {
      await _prefs.remove(key);
    }
  }
}

class MemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _values.remove(key);
  }
}

/// Encrypted credential storage (Android Keystore / iOS Keychain) for API keys.
abstract class SecretStore {
  Future<String?> readSecret(String key);
  Future<void> writeSecret(String key, String value);
  Future<void> deleteSecret(String key);
}

class SecureSecretStore implements SecretStore {
  SecureSecretStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readSecret(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeSecret(String key, String value) async {
    if (value.isEmpty) {
      await deleteSecret(key);
      return;
    }
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {}
  }

  @override
  Future<void> deleteSecret(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }
}

class MemorySecretStore implements SecretStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> readSecret(String key) async => _values[key];

  @override
  Future<void> writeSecret(String key, String value) async {
    if (value.isEmpty) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
  }

  @override
  Future<void> deleteSecret(String key) async {
    _values.remove(key);
  }
}
