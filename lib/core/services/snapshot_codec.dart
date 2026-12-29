import 'dart:convert';

import '../models/account.dart';
import '../models/game.dart';
import '../utils/json_utils.dart';

class SnapshotFormatException implements Exception {
  SnapshotFormatException(this.message);
  final String message;

  @override
  String toString() => message;
}

class SnapshotImportData {
  const SnapshotImportData({
    required this.games,
    required this.accounts,
    this.blacklistedGameIds = const [],
    this.finishedGameIds = const [],
    this.warnings = const [],
  });

  final List<Game> games;
  final List<Account> accounts;
  final List<String> blacklistedGameIds;
  final List<String> finishedGameIds;
  final List<String> warnings;
}

/// Encodes and decodes Novium snapshots.
///
/// The primary shape (`novium.sync.v1`) is shared by mobile devices and is
/// designed to be readable by desktop Novium. It also includes a `desktop`
/// block with config/achievement-cache/dashboard-summary data so the same file
/// can seed a desktop Novium data folder.
///
/// [decode] also understands a single desktop `dashboard-summary.json` or a
/// combined desktop export bundle (`dashboardSummary`, `configs`,
/// `achievementCaches`).
class SnapshotCodec {
  static const String schema = 'novium.sync.v1';
  static const String appName = 'Novium';
  static const int maxSnapshotBytes = 16 * 1024 * 1024;
  static const int maxGames = 10000;
  static const int maxAccounts = 200;

  String encode({
    required List<Game> games,
    required List<Account> accounts,
    List<String> blacklistedGameIds = const [],
    DateTime? exportedAt,
  }) {
    final timestamp = (exportedAt ?? DateTime.now()).toUtc();
    final sortedGames = [...games]
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    final snapshot = <String, dynamic>{
      'app': appName,
      'schema': schema,
      'version': 1,
      'exportedAt': timestamp.toIso8601String(),
      'games': sortedGames.map((game) => game.toJson()).toList(),
      'accounts': accounts
          .map((account) => account.toJson(includeSecrets: false))
          .toList(),
      if (blacklistedGameIds.isNotEmpty)
        'blacklistedGameIds': blacklistedGameIds,
      'finishedGameIds': sortedGames
          .where((g) => g.status == GameStatus.completed)
          .map((g) => g.id)
          .toList(),
      'desktop': _buildDesktopBlock(sortedGames),
    };
    return const JsonEncoder.withIndent('  ').convert(snapshot);
  }

  Map<String, dynamic> _buildDesktopBlock(List<Game> games) {
    final configs = <Map<String, dynamic>>[];
    final achievementCaches = <String, dynamic>{};
    final playtimeTotals = <String, dynamic>{};
    final summaryEntries = <String, dynamic>{};

    for (final game in games) {
      final configKey = game.sourceGameId?.isNotEmpty == true
          ? game.sourceGameId!
          : game.id;
      configs.add({
        'name': game.title,
        'displayName': game.title,
        'platform': game.platform.toDesktopPlatform(),
        'appid': configKey,
        'addedAt': dateToJson(game.addedAt),
        if (game.developer.isNotEmpty) 'developer': game.developer,
        if (game.platformDetail.isNotEmpty)
          'platform_detail': game.platformDetail,
        if (game.coverUrl != null && game.coverUrl!.isNotEmpty)
          'coverUrl': game.coverUrl,
      });

      if (game.achievements.isNotEmpty) {
        achievementCaches[game.title] = {
          for (final achievement in game.achievements)
            achievement.id: {
              'earned': achievement.unlocked,
              'earned_time': achievement.unlockedAt == null
                  ? 0
                  : achievement.unlockedAt!.toUtc().millisecondsSinceEpoch ~/
                        1000,
            },
        };
      }

      if (game.playtimeMinutes > 0) {
        playtimeTotals[game.title] = game.playtimeMinutes;
      }

      summaryEntries[game.title] = {
        'pct': game.completionPercent,
        'platform': game.platform.toDesktopPlatform(),
        'total': game.totalAchievements,
        'unlocked': game.unlockedAchievements,
        'updated': game.updatedAt.toUtc().millisecondsSinceEpoch,
        'verified': true,
      };
    }

    return {
      'configFormat': 'novium-desktop-configs-v1',
      'configs': configs,
      'achievementCaches': achievementCaches,
      'playtimeTotals': playtimeTotals,
      'finishedGames': games
          .where((g) => g.status == GameStatus.completed)
          .map((g) => g.title)
          .toList(),
      'dashboardSummary': {'entries': summaryEntries},
    };
  }

  SnapshotImportData decode(String raw) {
    if (utf8.encode(raw).length > maxSnapshotBytes) {
      throw SnapshotFormatException(
        'This snapshot is too large (limit ${maxSnapshotBytes ~/ (1024 * 1024)} MB).',
      );
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw SnapshotFormatException('The snapshot is empty.');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      throw SnapshotFormatException(
        'That is not valid JSON. Paste a Novium snapshot file.',
      );
    }

    if (decoded is List) {
      if (decoded.length > maxGames) {
        throw SnapshotFormatException(
          'This snapshot contains too many entries (limit $maxGames).',
        );
      }
      return _decodeDesktopBundle({'configs': decoded});
    }
    if (decoded is! Map) {
      throw SnapshotFormatException(
        'Unrecognized snapshot. Expected a JSON object.',
      );
    }
    final root = Map<String, dynamic>.from(decoded);

    if (root['games'] is List) {
      _validateSyncEnvelope(root);
      final rawGames = root['games'] as List;
      if (rawGames.length > maxGames) {
        throw SnapshotFormatException(
          'This snapshot contains too many games (limit $maxGames).',
        );
      }
      final games = _parseGamesList(rawGames);
      if (rawGames.isNotEmpty && games.items.isEmpty) {
        throw SnapshotFormatException(
          'No valid games could be read from this snapshot.',
        );
      }
      final accounts = _parseAccounts(root['accounts']);
      final rawBlacklisted = root['blacklistedGameIds'];
      final blacklistedGameIds = <String>[];
      final seenBlacklisted = <String>{};
      if (rawBlacklisted is List) {
        for (final item in rawBlacklisted) {
          final id = item.toString().trim();
          if (id.isEmpty || !seenBlacklisted.add(id)) continue;
          blacklistedGameIds.add(id);
          if (blacklistedGameIds.length >= maxGames) break;
        }
      }
      final rawFinished = root['finishedGameIds'];
      final finishedGameIds = <String>[];
      final seenFinished = <String>{};
      if (rawFinished is List) {
        for (final item in rawFinished) {
          final id = item.toString().trim();
          if (id.isEmpty || !seenFinished.add(id)) continue;
          finishedGameIds.add(id);
          if (finishedGameIds.length >= maxGames) break;
        }
      }
      final finishedIdSet = finishedGameIds
          .map((id) => id.toLowerCase())
          .toSet();
      final resolvedGames = finishedIdSet.isEmpty
          ? games.items
          : games.items
                .map(
                  (g) => finishedIdSet.contains(g.id.trim().toLowerCase())
                      ? g.copyWith(status: GameStatus.completed)
                      : g,
                )
                .toList();
      return SnapshotImportData(
        games: resolvedGames,
        accounts: accounts.items,
        blacklistedGameIds: blacklistedGameIds,
        finishedGameIds: finishedGameIds,
        warnings: [...games.warnings, ...accounts.warnings],
      );
    }

    if (root['configs'] != null ||
        root['configurations'] != null ||
        root['dashboardSummary'] != null ||
        root['dashboard_summary'] != null ||
        root['entries'] != null) {
      return _decodeDesktopBundle(root);
    }

    throw SnapshotFormatException(
      'Unrecognized snapshot format. Expected "games" (Novium sync snapshot) or desktop Novium export data.',
    );
  }

  void _validateSyncEnvelope(Map<String, dynamic> root) {
    final app = root['app'];
    if (app != null && app.toString().trim() != appName) {
      throw SnapshotFormatException(
        'Unsupported snapshot app "${app.toString()}". Expected $appName.',
      );
    }
    final rawSchema = root['schema'];
    if (rawSchema != null && rawSchema.toString().trim() != schema) {
      throw SnapshotFormatException(
        'Unsupported snapshot schema "${rawSchema.toString()}". Expected $schema.',
      );
    }
    final rawVersion = root['version'];
    if (rawVersion != null) {
      final int? version;
      if (rawVersion is int) {
        version = rawVersion;
      } else if (rawVersion is num &&
          rawVersion.isFinite &&
          rawVersion == rawVersion.truncateToDouble()) {
        version = rawVersion.toInt();
      } else if (rawVersion is String) {
        version = int.tryParse(rawVersion.trim());
      } else {
        version = null;
      }
      if (version == null || version < 1 || version > 1) {
        throw SnapshotFormatException(
          'This snapshot uses an unsupported version (${rawVersion.toString()}).',
        );
      }
    }
  }

  _ParsedGames _parseGamesList(List<dynamic> rawGames) {
    final games = <Game>[];
    final warnings = <String>[];
    final seenIds = <String>{};
    for (var i = 0; i < rawGames.length; i++) {
      final entry = rawGames[i];
      if (entry is! Map) {
        warnings.add('Skipped game #${i + 1}: not an object.');
        continue;
      }
      try {
        final game = Game.fromJson(Map<String, dynamic>.from(entry));
        final id = game.id.trim();
        if (id.isEmpty) {
          warnings.add('Skipped game #${i + 1}: missing id.');
          continue;
        }
        if (!seenIds.add(id)) {
          warnings.add('Skipped game #${i + 1}: duplicate id "$id".');
          continue;
        }
        games.add(game);
      } catch (error) {
        warnings.add('Skipped game #${i + 1}: $error');
      }
      if (games.length >= maxGames) {
        if (i < rawGames.length - 1) {
          warnings.add('Skipped extra games beyond the limit of $maxGames.');
        }
        break;
      }
    }
    return _ParsedGames(games, warnings);
  }

  _ParsedAccounts _parseAccounts(Object? rawAccounts) {
    if (rawAccounts == null) return const _ParsedAccounts([], []);
    if (rawAccounts is! List) {
      return const _ParsedAccounts([], ['Ignored accounts: expected a list.']);
    }
    final accounts = <Account>[];
    final warnings = <String>[];
    final seenIds = <String>{};
    for (var i = 0; i < rawAccounts.length; i++) {
      final entry = rawAccounts[i];
      if (entry is! Map) {
        warnings.add('Skipped account #${i + 1}: not an object.');
        continue;
      }
      try {
        final account = Account.fromSnapshotJson(
          Map<String, dynamic>.from(entry),
        );
        if (!seenIds.add(account.id)) {
          warnings.add('Skipped duplicate account id "${account.id}".');
          continue;
        }
        accounts.add(account);
      } catch (error) {
        warnings.add('Skipped account #${i + 1}: $error');
      }
      if (accounts.length >= maxAccounts) {
        if (i < rawAccounts.length - 1) {
          warnings.add(
            'Skipped extra accounts beyond the limit of $maxAccounts.',
          );
        }
        break;
      }
    }
    return _ParsedAccounts(accounts, warnings);
  }

  SnapshotImportData _decodeDesktopBundle(Map<String, dynamic> root) {
    final warnings = <String>[];

    final summaryRoot =
        _firstMap(root, ['dashboardSummary', 'dashboard_summary']) ??
        (root['entries'] != null ? root : null);
    var summaryEntries = <String, dynamic>{};
    if (summaryRoot != null && summaryRoot['entries'] is Map) {
      summaryEntries = Map<String, dynamic>.from(summaryRoot['entries'] as Map);
      if (summaryEntries.length > maxGames) {
        throw SnapshotFormatException(
          'This snapshot contains too many entries (limit $maxGames).',
        );
      }
    }

    final rawConfigs = root['configs'] ?? root['configurations'] ?? const [];
    final configs = <Map<String, dynamic>>[];
    if (rawConfigs is List) {
      if (rawConfigs.length > maxGames) {
        throw SnapshotFormatException(
          'This snapshot contains too many configs (limit $maxGames).',
        );
      }
      for (final entry in rawConfigs) {
        if (entry is Map) configs.add(Map<String, dynamic>.from(entry));
      }
    } else if (rawConfigs is Map) {
      if (rawConfigs.length > maxGames) {
        throw SnapshotFormatException(
          'This snapshot contains too many configs (limit $maxGames).',
        );
      }
      for (final entry in rawConfigs.values) {
        if (entry is Map) configs.add(Map<String, dynamic>.from(entry));
      }
    }

    final cacheRoot = _firstMap(root, [
      'achievementCaches',
      'achievement_caches',
      'ach_cache',
    ]);
    final caches = <String, Map<String, dynamic>>{};
    if (cacheRoot != null) {
      cacheRoot.forEach((key, value) {
        if (value is Map) {
          caches[key.toString()] = Map<String, dynamic>.from(value);
        }
      });
    }

    final playtimeRoot = _firstMap(root, ['playtimeTotals', 'playtime_totals']);
    final playtimeByTitle = <String, int>{};
    if (playtimeRoot != null) {
      playtimeRoot.forEach((key, value) {
        if (value is num) {
          if (value.isFinite && value >= 0) {
            playtimeByTitle[key.toString()] = value.round().clamp(
              0,
              100000000,
            );
          }
        } else if (value is Map) {
          final map = Map<String, dynamic>.from(value);
          final minutes = pickInt(map, ['minutes', 'total', 'seconds'], 0);
          playtimeByTitle[key.toString()] = minutes.clamp(0, 100000000);
        }
      });
    }

    List<Achievement> parseCache(Map<String, dynamic>? cacheMap) {
      if (cacheMap == null || cacheMap.isEmpty) return const [];
      final achievements = <Achievement>[];
      final seen = <String>{};
      for (final entry in cacheMap.entries) {
        final id = entry.key.toString().trim();
        if (id.isEmpty || !seen.add(id)) continue;
        if (achievements.length >= Game.maxAchievementsPerGame) {
          throw SnapshotFormatException(
            'A game in this snapshot exceeds the maximum supported achievement limit (${Game.maxAchievementsPerGame}).',
          );
        }
        final value = entry.value;
        var unlocked = false;
        DateTime? unlockedAt;
        if (value is Map) {
          final map = Map<String, dynamic>.from(value);
          unlocked = pickBool(map, ['earned', 'unlocked', 'achieved']);
          unlockedAt = parseDate(
            pickValue(map, ['earned_time', 'earnedTime', 'unlockedAt']),
          );
        } else if (value is bool) {
          unlocked = value;
        }
        achievements.add(
          Achievement(
            id: id,
            name: _humanizeAchievementId(id),
            unlocked: unlocked,
            unlockedAt: unlockedAt,
          ),
        );
      }
      return achievements;
    }

    final rawFinishedNames =
        root['finishedGames'] ?? root['finished_games'] ?? const [];
    final finishedTitleKeys = <String>{};
    if (rawFinishedNames is List) {
      for (final entry in rawFinishedNames) {
        final key = normalizeTitleKey(entry.toString());
        if (key.isNotEmpty) finishedTitleKeys.add(key);
      }
    }

    final gamesByKey = <String, Game>{};

    void addFromConfig(
      Map<String, dynamic> config,
      Map<String, dynamic>? summary,
    ) {
      final title = pickString(config, ['displayName', 'name', 'title']).trim();
      if (title.isEmpty) return;
      final titleKey = normalizeTitleKey(title);
      if (titleKey.isEmpty) return;
      final platform = GamePlatform.fromId(
        pickString(config, ['platform', 'Platform', 'platform_id']),
      );
      final appId = pickString(config, [
        'appid',
        'steamAppId',
        'steam_app_id',
        'id',
      ]).trim();
      final addedAt = parseDate(pickValue(config, ['addedAt', 'added_at']));
      final updatedAt = summary == null
          ? addedAt ?? DateTime.now().toUtc()
          : parseDate(pickValue(summary, ['updated', 'updatedAt']));
      final rawNameKey = normalizeTitleKey(pickString(config, ['name']));
      final isFinished =
          pickBool(config, ['finished', 'isFinished']) ||
          finishedTitleKeys.contains(titleKey) ||
          (rawNameKey.isNotEmpty && finishedTitleKeys.contains(rawNameKey));
      final cacheKeys = <String>{
        titleKey,
        rawNameKey,
      }..removeWhere((key) => key.isEmpty);
      final cacheMap = _findCacheFor(caches, cacheKeys, appId);
      final achievements = parseCache(cacheMap);

      final summaryTotal = summary == null
          ? 0
          : pickInt(summary, ['total', 'totalAchievements']);
      final summaryUnlocked = summary == null
          ? (achievements.isNotEmpty
                ? achievements.where((a) => a.unlocked).length
                : pickInt(cacheMap ?? const {}, ['unlocked', 'earned'], 0))
          : pickInt(summary, ['unlocked', 'unlockedAchievements']);

      final game = Game(
        id: 'desktop_${titleKey.replaceAll(' ', '_')}',
        title: title,
        platform: platform,
        platformDetail: pickString(config, ['platform_detail', 'consoleName']),
        status:
            isFinished ||
                (achievements.isNotEmpty &&
                    achievements.every((a) => a.unlocked))
            ? GameStatus.completed
            : (summaryUnlocked > 0 || (playtimeByTitle[title] ?? 0) > 0
                  ? GameStatus.playing
                  : GameStatus.backlog),
        coverUrl: safeCoverImageRef(
          pickString(config, [
            'coverUrl',
            'cover_url',
            'custom_cover_path',
          ]),
        ),
        playtimeMinutes: playtimeByTitle[title] ?? 0,
        notes: pickString(config, ['notes']),
        tags: const [],
        addedAt: addedAt ?? updatedAt ?? DateTime.now().toUtc(),
        updatedAt: updatedAt ?? DateTime.now().toUtc(),
        sourceGameId: appId.isEmpty ? null : appId,
        developer: pickString(config, ['developer', 'publisher']),
        achievements: achievements,
        summaryTotal: achievements.isNotEmpty
            ? achievements.length
            : summaryTotal,
        summaryUnlocked: achievements.isNotEmpty
            ? achievements.where((a) => a.unlocked).length
            : summaryUnlocked,
      );
      gamesByKey[titleKey] = game;
    }

    for (var i = 0; i < configs.length; i++) {
      final config = configs[i];
      try {
        final title = pickString(config, [
          'displayName',
          'name',
          'title',
        ]).trim();
        if (title.isEmpty) continue;
        final titleKey = normalizeTitleKey(title);
        final summaryEntry = _findSummaryEntry(summaryEntries, title, titleKey);
        addFromConfig(config, summaryEntry);
      } catch (error) {
        warnings.add('Skipped desktop config #${i + 1}: $error');
      }
    }

    for (final entry in summaryEntries.entries) {
      try {
        final title = entry.key.toString().trim();
        final titleKey = normalizeTitleKey(title);
        if (title.isEmpty || titleKey.isEmpty) continue;
        if (gamesByKey.containsKey(titleKey)) continue;
        final summary = entry.value is Map
            ? Map<String, dynamic>.from(entry.value as Map)
            : <String, dynamic>{};
        final platform = GamePlatform.fromId(pickString(summary, ['platform']));
        final cacheMap = _findCacheFor(caches, {titleKey}, '');
        final achievements = parseCache(cacheMap);
        final total = pickInt(summary, ['total']);
        final unlocked = pickInt(summary, ['unlocked']);
        final updated =
            parseDate(pickValue(summary, ['updated', 'updatedAt'])) ??
            DateTime.now().toUtc();
        gamesByKey[titleKey] = Game(
          id: 'desktop_${titleKey.replaceAll(' ', '_')}',
          title: title,
          platform: platform,
          status:
              finishedTitleKeys.contains(titleKey) ||
                  (total > 0 && unlocked >= total)
              ? GameStatus.completed
              : (unlocked > 0 || (playtimeByTitle[title] ?? 0) > 0
                    ? GameStatus.playing
                    : GameStatus.backlog),
          playtimeMinutes: playtimeByTitle[title] ?? 0,
          addedAt: updated,
          updatedAt: updated,
          achievements: achievements,
          summaryTotal: achievements.isNotEmpty ? achievements.length : total,
          summaryUnlocked: achievements.isNotEmpty
              ? achievements.where((a) => a.unlocked).length
              : unlocked,
        );
      } catch (error) {
        warnings.add('Skipped desktop summary entry "${entry.key}": $error');
      }
    }

    if (configs.isEmpty && summaryEntries.isEmpty) {
      throw SnapshotFormatException(
        'No games found in the desktop export. Include configs and/or dashboard-summary data.',
      );
    }

    if (gamesByKey.length > maxGames) {
      throw SnapshotFormatException(
        'This snapshot contains too many games (limit $maxGames).',
      );
    }

    final parsedAccounts = _parseAccounts(root['accounts']);
    warnings.addAll(parsedAccounts.warnings);
    return SnapshotImportData(
      games: gamesByKey.values.toList(),
      accounts: parsedAccounts.items,
      warnings: warnings,
    );
  }

  static const _platformSuffixes = {
    'steam',
    'epic',
    'epicofficial',
    'gog',
    'psn',
    'playstation',
    'xbox',
    'nintendo',
    'switch',
    'retroachievements',
    'ra',
  };

  /// Matches desktop cache filenames such as
  /// `Black Myth Wukong_steam_achievements_cache.json` against the config's
  /// display name and internal name without fuzzy substring matches.
  Map<String, dynamic>? _findCacheFor(
    Map<String, Map<String, dynamic>> caches,
    Set<String> titleKeys,
    String appId,
  ) {
    if (caches.isEmpty || titleKeys.isEmpty) return null;
    final idLower = appId.trim().toLowerCase();
    Map<String, dynamic>? byAppId;
    for (final entry in caches.entries) {
      final key = entry.key;
      final baseName = key.split('/').last.split('\\').last;
      final normalizedBase = normalizeTitleKey(
        baseName.replaceAll('_achievements_cache.json', ''),
      );
      if (normalizedBase.isEmpty) continue;
      final normalizedKey = normalizeTitleKey(key);
      if (titleKeys.contains(normalizedBase) ||
          titleKeys.contains(normalizedKey)) {
        return entry.value;
      }
      for (final titleKey in titleKeys) {
        if (normalizedBase.startsWith('$titleKey ')) {
          final suffix = normalizedBase
              .substring(titleKey.length + 1)
              .replaceAll(' ', '');
          if (_platformSuffixes.contains(suffix)) return entry.value;
        }
      }
      if (byAppId == null &&
          idLower.isNotEmpty &&
          (normalizedBase == idLower || normalizedBase.endsWith(' $idLower'))) {
        byAppId = entry.value;
      }
    }
    return byAppId;
  }

  Map<String, dynamic>? _findSummaryEntry(
    Map<String, dynamic> summary,
    String title,
    String titleKey,
  ) {
    for (final entry in summary.entries) {
      final key = entry.key.toString();
      if (key == title || normalizeTitleKey(key) == titleKey) {
        if (entry.value is Map) {
          return Map<String, dynamic>.from(entry.value as Map);
        }
      }
    }
    return null;
  }

  Map<String, dynamic>? _firstMap(
    Map<String, dynamic> root,
    List<String> keys,
  ) {
    for (final key in keys) {
      final value = root[key];
      if (value is Map) return Map<String, dynamic>.from(value);
    }
    return null;
  }

  String _humanizeAchievementId(String id) {
    final spaced = id
        .replaceAll(RegExp(r'[_\-.]+'), ' ')
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (match) => '${match.group(1)} ${match.group(2)}',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (spaced.isEmpty) return id;
    return spaced[0].toUpperCase() + spaced.substring(1);
  }
}

class _ParsedGames {
  const _ParsedGames(this.items, this.warnings);
  final List<Game> items;
  final List<String> warnings;
}

class _ParsedAccounts {
  const _ParsedAccounts(this.items, this.warnings);
  final List<Account> items;
  final List<String> warnings;
}
