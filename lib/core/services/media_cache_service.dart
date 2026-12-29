import 'media_cache_stub.dart'
    if (dart.library.io) 'media_cache_io.dart' as impl;

class MediaCacheStats {
  const MediaCacheStats({
    this.mediaBytes = 0,
    this.networkBytes = 0,
    this.fileCount = 0,
  });

  final int mediaBytes;
  final int networkBytes;
  final int fileCount;

  int get totalBytes => mediaBytes + networkBytes;
}

/// Persistent on-disk media cache for both:
/// 1. Externalized `data:image/...` URIs synced from desktop Novium (stored as
///    compact `novium-media://<hash>.<ext>` references so library JSON stays
///    tiny and never blocks the UI isolate decoding base64).
/// 2. Downloaded `https://` Steam/cover/achievement icons so the library works
///    offline after first view.
///
/// On Web and in unit tests without a backing directory, this gracefully acts
/// as a no-op pass-through.
abstract class MediaCacheService {
  static const String schemePrefix = 'novium-media://';

  static MediaCacheService _instance = impl.createNoopMediaCache();

  static MediaCacheService get instance => _instance;

  static Future<MediaCacheService> initializeDefault() async {
    _instance = await impl.createPlatformMediaCache();
    return _instance;
  }

  static void resetForTesting([MediaCacheService? override]) {
    _instance = override ?? impl.createNoopMediaCache();
  }

  bool get isSupported;

  /// Writes a `data:image/...` URI to disk and returns a compact
  /// `novium-media://<hash>.<ext>` reference. Returns the original [ref] if
  /// not a data URI or when disk caching is unavailable.
  Future<String?> externalizeDataUri(String? ref);

  /// Synchronously resolves a `novium-media://...` reference to an existing
  /// local file path, or `null` if unavailable.
  String? resolveMediaFilePath(String ref);

  /// Synchronously returns a cached local file path for an `https://` image
  /// URL if already downloaded to disk.
  String? resolveCachedNetworkPath(String url);

  /// Downloads and caches an `https://` image URL to disk, returning the local
  /// file path or `null` on failure. Deduplicates concurrent requests per URL.
  Future<String?> fetchAndCacheNetworkImage(String url);

  /// Re-encodes a `novium-media://...` reference back into a `data:image/...`
  /// URI when exporting snapshots or uploading covers back to Drive.
  Future<String?> inlineMediaRef(String? ref);

  /// Best-effort cache pruning to keep disk usage bounded.
  Future<void> pruneIfNeeded();

  /// Returns current on-disk media and network image cache usage.
  Future<MediaCacheStats> getStats();

  /// Deletes cached `https://` images so they can be freshly re-fetched.
  Future<void> clearNetworkCache();

  /// Deletes both cached network images and externalized local media files.
  Future<void> clearAllCache();

  /// Removes `novium-media://` files that are no longer referenced by any game.
  Future<void> pruneUnreferencedMedia(Set<String> activeMediaRefs);
}
