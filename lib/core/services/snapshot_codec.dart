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
    this.warnings = const [],
  });

  final List<Game> games;
  final List<Account> accounts;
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

  String encode({
    required List<Game> games,
    required List<Account> accounts,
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
      'dashboardSummary': {'entries': summaryEntries},
    };
  }

  SnapshotImportData decode(String raw) {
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
      return _decodeDesktopBundle({'configs': decoded});
    }
    if (decoded is! Map) {
      throw SnapshotFormatException(
        'Unrecognized snapshot. Expected a JSON object.',
      );
    }
    final root = Map<String, dynamic>.from(decoded);

    if (root['games'] is List) {
      final games = _parseGamesList(root['games'] as List);
      final accounts = _parseAccounts(root['accounts']);
      return SnapshotImportData(
        games: games.items,
        accounts: accounts,
        warnings: games.warnings,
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

  _ParsedGames _parseGamesList(List<dynamic> rawGames) {
    final games = <Game>[];
    final warnings = <String>[];
    for (var i = 0; i < rawGames.length; i++) {
      final entry = rawGames[i];
      if (entry is! Map) {
        warnings.add('Skipped game #${i + 1}: not an object.');
        continue;
      }
      try {
        games.add(Game.fromJson(Map<String, dynamic>.from(entry)));
      } catch (error) {
        warnings.add('Skipped game #${i + 1}: $error');
      }
    }
    return _ParsedGames(games, warnings);
  }

  List<Account> _parseAccounts(Object? rawAccounts) {
    if (rawAccounts is! List) return const [];
    final accounts = <Account>[];
    for (final entry in rawAccounts) {
      if (entry is Map) {
        accounts.add(Account.fromJson(Map<String, dynamic>.from(entry)));
      }
    }
    return accounts;
  }

  SnapshotImportData _decodeDesktopBundle(Map<String, dynamic> root) {
    final warnings = <String>[];

    final summaryRoot =
        _firstMap(root, ['dashboardSummary', 'dashboard_summary']) ??
        (root['entries'] != null ? root : null);
    var summaryEntries = <String, dynamic>{};
    if (summaryRoot != null && summaryRoot['entries'] is Map) {
      summaryEntries = Map<String, dynamic>.from(summaryRoot['entries'] as Map);
    }

    final rawConfigs = root['configs'] ?? root['configurations'] ?? const [];
    final configs = <Map<String, dynamic>>[];
    if (rawConfigs is List) {
      for (final entry in rawConfigs) {
        if (entry is Map) configs.add(Map<String, dynamic>.from(entry));
      }
    } else if (rawConfigs is Map) {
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
          playtimeByTitle[key.toString()] = value.round();
        } else if (value is Map) {
          final map = Map<String, dynamic>.from(value);
          playtimeByTitle[key.toString()] = pickInt(map, [
            'minutes',
            'total',
            'seconds',
          ], 0);
        }
      });
    }

    final configsByTitle = <String, Map<String, dynamic>>{};
    for (final config in configs) {
      final title = pickString(config, ['displayName', 'name', 'title']).trim();
      if (title.isNotEmpty) configsByTitle[normalizeTitleKey(title)] = config;
    }

    final gamesByKey = <String, Game>{};

    void addFromConfig(
      Map<String, dynamic> config,
      Map<String, dynamic>? summary,
    ) {
      final title = pickString(config, ['displayName', 'name', 'title']).trim();
      if (title.isEmpty) return;
      final titleKey = normalizeTitleKey(title);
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
      final cacheMap = _findCacheFor(caches, title, titleKey, appId);

      final achievements = <Achievement>[];
      if (cacheMap != null) {
        cacheMap.forEach((achKey, value) {
          bool unlocked = false;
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
              id: achKey,
              name: _humanizeAchievementId(achKey),
              unlocked: unlocked,
              unlockedAt: unlockedAt,
            ),
          );
        });
      }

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
        status: achievements.isNotEmpty && achievements.every((a) => a.unlocked)
            ? GameStatus.completed
            : (summaryUnlocked > 0 || (playtimeByTitle[title] ?? 0) > 0
                  ? GameStatus.playing
                  : GameStatus.backlog),
        coverUrl:
            pickString(config, [
              'coverUrl',
              'cover_url',
              'custom_cover_path',
            ]).isEmpty
            ? null
            : pickString(config, [
                'coverUrl',
                'cover_url',
                'custom_cover_path',
              ]),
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

    for (final config in configs) {
      final title = pickString(config, ['displayName', 'name', 'title']).trim();
      if (title.isEmpty) continue;
      final titleKey = normalizeTitleKey(title);
      final summaryEntry = _findSummaryEntry(summaryEntries, title, titleKey);
      addFromConfig(config, summaryEntry);
    }

    for (final entry in summaryEntries.entries) {
      final title = entry.key.toString();
      final titleKey = normalizeTitleKey(title);
      if (gamesByKey.containsKey(titleKey)) continue;
      final summary = entry.value is Map
          ? Map<String, dynamic>.from(entry.value as Map)
          : <String, dynamic>{};
      final platform = GamePlatform.fromId(pickString(summary, ['platform']));
      final cacheMap = _findCacheFor(caches, title, titleKey, '');
      final achievements = <Achievement>[];
      if (cacheMap != null) {
        cacheMap.forEach((achKey, value) {
          bool unlocked = false;
          DateTime? unlockedAt;
          if (value is Map) {
            final map = Map<String, dynamic>.from(value);
            unlocked = pickBool(map, ['earned', 'unlocked', 'achieved']);
            unlockedAt = parseDate(
              pickValue(map, ['earned_time', 'earnedTime']),
            );
          } else if (value is bool) {
            unlocked = value;
          }
          achievements.add(
            Achievement(
              id: achKey,
              name: _humanizeAchievementId(achKey),
              unlocked: unlocked,
              unlockedAt: unlockedAt,
            ),
          );
        });
      }
      final total = pickInt(summary, ['total']);
      final unlocked = pickInt(summary, ['unlocked']);
      final updated =
          parseDate(pickValue(summary, ['updated', 'updatedAt'])) ??
          DateTime.now().toUtc();
      gamesByKey[titleKey] = Game(
        id: 'desktop_${titleKey.replaceAll(' ', '_')}',
        title: title,
        platform: platform,
        status: total > 0 && unlocked >= total
            ? GameStatus.completed
            : GameStatus.backlog,
        playtimeMinutes: playtimeByTitle[title] ?? 0,
        addedAt: updated,
        updatedAt: updated,
        achievements: achievements,
        summaryTotal: achievements.isNotEmpty ? achievements.length : total,
        summaryUnlocked: achievements.isNotEmpty
            ? achievements.where((a) => a.unlocked).length
            : unlocked,
      );
    }

    if (configs.isEmpty && summaryEntries.isEmpty) {
      throw SnapshotFormatException(
        'No games found in the desktop export. Include configs and/or dashboard-summary data.',
      );
    }

    final accounts = _parseAccounts(root['accounts']);
    return SnapshotImportData(
      games: gamesByKey.values.toList(),
      accounts: accounts,
      warnings: warnings,
    );
  }

  Map<String, dynamic>? _findCacheFor(
    Map<String, Map<String, dynamic>> caches,
    String title,
    String titleKey,
    String appId,
  ) {
    if (caches.isEmpty) return null;
    for (final entry in caches.entries) {
      final key = entry.key;
      final baseName = key.split('/').last.split('\\').last;
      final normalizedBase = normalizeTitleKey(
        baseName.replaceAll('_achievements_cache.json', ''),
      );
      final normalizedKey = normalizeTitleKey(key);
      if (normalizedBase == titleKey ||
          normalizedKey == titleKey ||
          normalizedBase.startsWith(titleKey) ||
          normalizedKey.contains(titleKey) ||
          (appId.isNotEmpty && normalizedBase.contains(appId.toLowerCase()))) {
        return entry.value;
      }
    }
    return null;
  }

  Map<String, dynamic>? _findSummaryEntry(
    Map<String, dynamic> summary,
    String title,
    String titleKey,
  ) {
    for (final entry in summary.entries) {
      if (entry.key.toString() == title ||
          normalizeTitleKey(entry.key.toString()) == titleKey) {
        if (entry.value is Map) {
          return Map<String, dynamic>.from(entry.value as Map);
        }
      }
    }
    for (final entry in summary.entries) {
      if (normalizeTitleKey(entry.key.toString()).startsWith(titleKey)) {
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
