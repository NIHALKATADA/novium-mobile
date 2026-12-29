import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../utils/json_utils.dart';
import 'media_cache_service.dart';
import 'media_cache_stub.dart';

class IoMediaCacheService implements MediaCacheService {
  IoMediaCacheService._(
    this._mediaDir,
    this._networkDir, {
    http.Client? client,
  }) : _client = client ?? http.Client();

  static const int _maxNetworkCacheBytes = 80 * 1024 * 1024;
  static const int _maxNetworkFileBytes = 4 * 1024 * 1024;
  static const int _maxNetworkFiles = 5000;
  static const int _maxConcurrentFetches = 4;

  final Directory _mediaDir;
  final Directory _networkDir;
  final http.Client _client;
  final Map<String, Future<String?>> _inFlight = {};
  final Map<String, String> _networkFileNameCache = {};
  final Set<String> _knownMediaFiles = {};
  final Set<String> _knownNetworkFiles = {};
  int _activeFetches = 0;
  final List<Completer<void>> _fetchWaiters = [];

  static Future<IoMediaCacheService> create({
    Directory? baseSupportDir,
    Directory? baseCacheDir,
    http.Client? client,
  }) async {
    final support = baseSupportDir ?? await getApplicationSupportDirectory();
    final cache = baseCacheDir ?? await getTemporaryDirectory();
    final mediaDir = Directory('${support.path}${Platform.pathSeparator}novium_media');
    final networkDir = Directory('${cache.path}${Platform.pathSeparator}novium_net_cache');
    await mediaDir.create(recursive: true);
    await networkDir.create(recursive: true);
    final service = IoMediaCacheService._(
      mediaDir,
      networkDir,
      client: client,
    );
    await service._warmIndexes();
    return service;
  }

  Future<void> _warmIndexes() async {
    try {
      await for (final entity in _mediaDir.list(followLinks: false)) {
        if (entity is File) {
          _knownMediaFiles.add(_basename(entity.path));
        }
      }
    } catch (_) {}
    try {
      await for (final entity in _networkDir.list(followLinks: false)) {
        if (entity is File) {
          _knownNetworkFiles.add(_basename(entity.path));
        }
      }
    } catch (_) {}
  }

  @override
  bool get isSupported => true;

  @override
  Future<String?> externalizeDataUri(String? ref) async {
    final trimmed = ref?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (!trimmed.startsWith('data:image/')) return trimmed;
    final safe = safeImageDataUri(trimmed);
    if (safe == null) return null;

    final comma = safe.indexOf(',');
    if (comma < 0 || comma + 1 >= safe.length) return null;
    final header = safe.substring(0, comma).toLowerCase();
    final ext = header.contains('image/png')
        ? 'png'
        : (header.contains('image/webp') ? 'webp' : 'jpg');
    final b64 = safe.substring(comma + 1);
    final hash = sha256.convert(utf8.encode(b64)).toString().substring(0, 24);
    final fileName = '$hash.$ext';
    final file = File('${_mediaDir.path}${Platform.pathSeparator}$fileName');

    if (!_knownMediaFiles.contains(fileName) || !(await file.exists())) {
      try {
        final bytes = base64Decode(b64);
        if (bytes.isEmpty) return null;
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsBytes(bytes, flush: false);
        await tmp.rename(file.path);
        _knownMediaFiles.add(fileName);
      } catch (_) {
        return trimmed;
      }
    }
    return '${MediaCacheService.schemePrefix}$fileName';
  }

  @override
  String? resolveMediaFilePath(String ref) {
    final trimmed = ref.trim();
    if (!trimmed.startsWith(MediaCacheService.schemePrefix)) return null;
    final fileName = trimmed.substring(MediaCacheService.schemePrefix.length);
    if (!RegExp(r'^[a-f0-9]{16,64}\.(?:jpg|jpeg|png|webp)$').hasMatch(fileName)) {
      return null;
    }
    if (!_knownMediaFiles.contains(fileName)) return null;
    return '${_mediaDir.path}${Platform.pathSeparator}$fileName';
  }

  String _networkFileName(String url) {
    return _networkFileNameCache.putIfAbsent(url, () {
      final hash = sha256.convert(utf8.encode(url)).toString().substring(0, 24);
      return '$hash.img';
    });
  }

  @override
  String? resolveCachedNetworkPath(String url) {
    final safe = safeImageUrl(url);
    if (safe == null) return null;
    final fileName = _networkFileName(safe);
    if (!_knownNetworkFiles.contains(fileName)) return null;
    return '${_networkDir.path}${Platform.pathSeparator}$fileName';
  }

  Future<void> _acquireFetchSlot() async {
    if (_activeFetches < _maxConcurrentFetches) {
      _activeFetches++;
      return;
    }
    final waiter = Completer<void>();
    _fetchWaiters.add(waiter);
    await waiter.future;
  }

  void _releaseFetchSlot() {
    if (_fetchWaiters.isNotEmpty) {
      _fetchWaiters.removeAt(0).complete();
    } else if (_activeFetches > 0) {
      _activeFetches--;
    }
  }

  @override
  Future<String?> fetchAndCacheNetworkImage(String url) {
    final safe = safeImageUrl(url);
    if (safe == null) return Future.value(null);
    final existing = resolveCachedNetworkPath(safe);
    if (existing != null) return Future.value(existing);

    return _inFlight.putIfAbsent(safe, () async {
      await _acquireFetchSlot();
      try {
        final response = await _client
            .get(Uri.parse(safe))
            .timeout(const Duration(seconds: 15));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          return null;
        }
        final bytes = response.bodyBytes;
        if (bytes.isEmpty || bytes.length > _maxNetworkFileBytes) return null;
        final fileName = _networkFileName(safe);
        final file = File(
          '${_networkDir.path}${Platform.pathSeparator}$fileName',
        );
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsBytes(bytes, flush: false);
        await tmp.rename(file.path);
        _knownNetworkFiles.add(fileName);
        return file.path;
      } catch (_) {
        return null;
      } finally {
        _releaseFetchSlot();
        _inFlight.remove(safe);
      }
    });
  }

  @override
  Future<String?> inlineMediaRef(String? ref) async {
    final trimmed = ref?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (!trimmed.startsWith(MediaCacheService.schemePrefix)) return trimmed;
    final path = resolveMediaFilePath(trimmed);
    if (path == null) return null;
    try {
      final bytes = await File(path).readAsBytes();
      if (bytes.isEmpty) return null;
      final lower = path.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : (lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
      return 'data:$mime;base64,${base64Encode(bytes)}';
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> pruneIfNeeded() async {
    try {
      final entries = <({File file, DateTime modified, int size})>[];
      var totalBytes = 0;
      await for (final entity in _networkDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final stat = await entity.stat();
        totalBytes += stat.size;
        entries.add((file: entity, modified: stat.modified, size: stat.size));
      }
      if (totalBytes <= _maxNetworkCacheBytes &&
          entries.length <= _maxNetworkFiles) {
        return;
      }
      entries.sort((a, b) => a.modified.compareTo(b.modified));
      var count = entries.length;
      for (final entry in entries) {
        if (totalBytes <= (_maxNetworkCacheBytes * 0.8).round() &&
            count <= (_maxNetworkFiles * 0.8).round()) {
          break;
        }
        try {
          await entry.file.delete();
          _knownNetworkFiles.remove(_basename(entry.file.path));
          totalBytes -= entry.size;
          count--;
        } catch (_) {}
      }
    } catch (_) {}
  }

  @override
  Future<MediaCacheStats> getStats() async {
    var mediaBytes = 0;
    var networkBytes = 0;
    var count = 0;
    try {
      await for (final entity in _mediaDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final stat = await entity.stat();
        mediaBytes += stat.size;
        count++;
      }
    } catch (_) {}
    try {
      await for (final entity in _networkDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final stat = await entity.stat();
        networkBytes += stat.size;
        count++;
      }
    } catch (_) {}
    return MediaCacheStats(
      mediaBytes: mediaBytes,
      networkBytes: networkBytes,
      fileCount: count,
    );
  }

  @override
  Future<void> clearNetworkCache() async {
    try {
      await for (final entity in _networkDir.list(followLinks: false)) {
        if (entity is! File) continue;
        try {
          await entity.delete();
        } catch (_) {}
      }
    } catch (_) {}
    _knownNetworkFiles.clear();
  }

  @override
  Future<void> clearAllCache() async {
    await clearNetworkCache();
    try {
      await for (final entity in _mediaDir.list(followLinks: false)) {
        if (entity is! File) continue;
        try {
          await entity.delete();
        } catch (_) {}
      }
    } catch (_) {}
    _knownMediaFiles.clear();
  }

  @override
  Future<void> pruneUnreferencedMedia(Set<String> activeMediaRefs) async {
    final keepNames = <String>{};
    for (final ref in activeMediaRefs) {
      final trimmed = ref.trim();
      if (trimmed.startsWith(MediaCacheService.schemePrefix)) {
        keepNames.add(trimmed.substring(MediaCacheService.schemePrefix.length));
      }
    }
    try {
      await for (final entity in _mediaDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = _basename(entity.path);
        if (!keepNames.contains(name)) {
          try {
            await entity.delete();
            _knownMediaFiles.remove(name);
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  String _basename(String path) {
    final idx = path.lastIndexOf(Platform.pathSeparator);
    return idx < 0 ? path : path.substring(idx + 1);
  }
}

MediaCacheService createNoopMediaCache() => NoopMediaCacheService();

Future<MediaCacheService> createPlatformMediaCache() async {
  if (kIsWeb) return NoopMediaCacheService();
  try {
    return await IoMediaCacheService.create();
  } catch (_) {
    return NoopMediaCacheService();
  }
}
