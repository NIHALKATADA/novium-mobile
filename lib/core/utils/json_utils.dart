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

int pickInt(Map<String, dynamic> map, List<String> keys, [int fallback = 0]) {
  final value = pickValue(map, keys);
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

double? pickDouble(Map<String, dynamic> map, List<String> keys) {
  final value = pickValue(map, keys);
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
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
    if (value <= 0) return null;
    final millis = value > 100000000000
        ? value.round()
        : (value * 1000).round();
    return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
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
    return DateTime.tryParse(withZone) ?? DateTime.tryParse(trimmed);
  }
  return null;
}

String? dateToJson(DateTime? value) => value?.toUtc().toIso8601String();

String normalizeTitleKey(String value) {
  final lower = value.toLowerCase();
  final cleaned = lower.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  return cleaned;
}
