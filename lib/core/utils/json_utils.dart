/// Small helpers for parsing loosely-shaped JSON (camelCase, PascalCase,
/// or desktop Novium's snake_case) without throwing on missing fields.
Object? pickValue(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    if (map.containsKey(key) && map[key] != null) {
      return map[key];
    }
  }
  return null;
}

String pickString(
  Map<String, dynamic> map,
  List<String> keys, [
  String fallback = '',
]) {
  final value = pickValue(map, keys);
  if (value == null) return fallback;
  return value.toString();
}

const double _maxSafeIntegerAsDouble = 9007199254740991.0;
const int _maxDateMillis = 8640000000000000;

int pickInt(Map<String, dynamic> map, List<String> keys, [int fallback = 0]) {
  final value = pickValue(map, keys);
  if (value is int) return value;
  if (value is num) {
    if (!value.isFinite || value.abs() > _maxSafeIntegerAsDouble) {
      return fallback;
    }
    return value.round();
  }
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

double? pickDouble(Map<String, dynamic> map, List<String> keys) {
  final value = pickValue(map, keys);
  if (value is num) {
    final asDouble = value.toDouble();
    return asDouble.isFinite ? asDouble : null;
  }
  if (value is String) {
    final parsed = double.tryParse(value.trim());
    return parsed != null && parsed.isFinite ? parsed : null;
  }
  return null;
}

bool pickBool(
  Map<String, dynamic> map,
  List<String> keys, [
  bool fallback = false,
]) {
  final value = pickValue(map, keys);
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.toLowerCase().trim();
    if (normalized == 'true' || normalized == '1') return true;
    if (normalized == 'false' || normalized == '0') return false;
  }
  return fallback;
}

DateTime? parseDate(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is num) {
    if (!value.isFinite || value <= 0) return null;
    final millisDouble = value > 1e11 ? value : value * 1000;
    if (!millisDouble.isFinite ||
        millisDouble > _maxDateMillis ||
        millisDouble < -_maxDateMillis) {
      return null;
    }
    try {
      return DateTime.fromMillisecondsSinceEpoch(
        millisDouble.round(),
        isUtc: true,
      );
    } on ArgumentError {
      return null;
    } on UnsupportedError {
      return null;
    }
  }
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final asInt = int.tryParse(trimmed);
    if (asInt != null) return parseDate(asInt);
    // RetroAchievements timestamps look like "2022-08-23 22:56:38" in UTC.
    final normalized = trimmed.contains('T')
        ? trimmed
        : trimmed.replaceFirst(' ', 'T');
    final withZone = RegExp(r'([zZ]|[+-]\d\d:?\d\d)$').hasMatch(normalized)
        ? normalized
        : '${normalized}Z';
    try {
      return DateTime.tryParse(withZone) ?? DateTime.tryParse(trimmed);
    } on FormatException {
      return null;
    }
  }
  return null;
}

String? dateToJson(DateTime? value) => value?.toUtc().toIso8601String();

String normalizeTitleKey(String value) {
  final lower = value.toLowerCase();
  final cleaned = lower.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  return cleaned;
}

const int maxImageUrlLength = 2048;
const int maxImageDataUriLength = 96 * 1024;

final RegExp _safeRasterDataUri = RegExp(
  r'^data:image/(?:jpeg|png|webp);base64,[A-Za-z0-9+/=]+$',
);

/// Returns a sanitized image URL or `null` when [raw] is not an https URL.
///
/// Only https URLs without embedded credentials are allowed so snapshots
/// cannot inject `file:`, `data:`, `javascript:` or cleartext `http:` fetches.
String? safeImageUrl(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty || trimmed.length > maxImageUrlLength) return null;
  if (RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(trimmed)) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  if (uri.scheme.toLowerCase() != 'https') return null;
  if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  return uri.toString();
}

/// Returns a validated raster `data:image/(jpeg|png|webp);base64,...` URI
/// synced from desktop Novium, or `null` if invalid/oversized/non-raster.
String? safeImageDataUri(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty || trimmed.length > maxImageDataUriLength) return null;
  if (!trimmed.startsWith('data:image/')) return null;
  if (!_safeRasterDataUri.hasMatch(trimmed)) return null;
  return trimmed;
}

final RegExp _safeMediaRef = RegExp(
  r'^novium-media://[a-f0-9]{16,64}\.(?:jpg|jpeg|png|webp)$',
);

/// Returns a validated on-disk media reference (`novium-media://<hash>.<ext>`),
/// or `null` if invalid or containing path traversal characters.
String? safeMediaRef(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty || trimmed.length > 128) return null;
  if (!_safeMediaRef.hasMatch(trimmed)) return null;
  return trimmed;
}

/// Accepts an https cover URL, a validated raster data URI, or a local
/// externalized `novium-media://` cache reference.
String? safeCoverImageRef(String? raw) =>
    safeImageUrl(raw) ?? safeImageDataUri(raw) ?? safeMediaRef(raw);

/// Returns a non-empty trimmed id or falls back to [fallback].
String pickId(
  Map<String, dynamic> map,
  List<String> keys,
  String fallback,
) {
  final value = pickString(map, keys).trim();
  return value.isEmpty ? fallback : value;
}
