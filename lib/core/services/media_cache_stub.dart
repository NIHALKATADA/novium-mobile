import 'media_cache_service.dart';

class NoopMediaCacheService implements MediaCacheService {
  @override
  bool get isSupported => false;

  @override
  Future<String?> externalizeDataUri(String? ref) async => ref;

  @override
  String? resolveMediaFilePath(String ref) => null;

  @override
  String? resolveCachedNetworkPath(String url) => null;

  @override
  Future<String?> fetchAndCacheNetworkImage(String url) async => null;

  @override
  Future<String?> inlineMediaRef(String? ref) async => ref;

  @override
  Future<void> pruneIfNeeded() async {}
}

MediaCacheService createNoopMediaCache() => NoopMediaCacheService();

Future<MediaCacheService> createPlatformMediaCache() async =>
    NoopMediaCacheService();
