import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/game.dart';
import '../utils/json_utils.dart';
import 'novium_api_exception.dart';

class SteamProfile {
  const SteamProfile({
    required this.steamId,
    required this.personaName,
    this.avatarUrl,
    this.profileUrl,
  });

  final String steamId;
  final String personaName;
  final String? avatarUrl;
  final String? profileUrl;
}

class SteamOwnedGame {
  const SteamOwnedGame({
    required this.appId,
    required this.name,
    required this.playtimeMinutes,
    this.playtime2WeeksMinutes = 0,
    required this.coverUrl,
    this.iconUrl,
  });

  final String appId;
  final String name;
  final int playtimeMinutes;
  final int playtime2WeeksMinutes;
  final String coverUrl;
  final String? iconUrl;
}

class SteamGameAchievements {
  const SteamGameAchievements({required this.achievements});
  final List<Achievement> achievements;
}

class SteamService {
  SteamService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const String _base = 'https://api.steampowered.com';

  Future<SteamProfile> fetchProfile({
    required String apiKey,
    required String steamId,
  }) async {
    final json = await _getJson(
      Uri.parse('$_base/ISteamUser/GetPlayerSummaries/v2/').replace(
        queryParameters: {
          'key': apiKey.trim(),
          'steamids': steamId.trim(),
          'format': 'json',
        },
      ),
    );
    final response = json['response'];
    final players = response is Map ? response['players'] : null;
    if (players is! List || players.isEmpty) {
      throw NoviumApiException(
        'No Steam profile found for that SteamID64. Double-check your 17-digit SteamID64.',
        statusCode: 404,
      );
    }
    final firstPlayer = players.first;
    if (firstPlayer is! Map) {
      throw NoviumApiException(
        'Steam returned an unexpected profile response.',
      );
    }
    final player = Map<String, dynamic>.from(firstPlayer);
    final id = pickString(player, ['steamid'], steamId.trim());
    final rawProfileUrl = pickString(player, ['profileurl']);
    return SteamProfile(
      steamId: id,
      personaName: pickString(player, ['personaname'], 'Steam player'),
      avatarUrl: safeImageUrl(
        pickString(player, ['avatarfull', 'avatarmedium']),
      ),
      profileUrl:
          safeImageUrl(rawProfileUrl) ??
          'https://steamcommunity.com/profiles/$id',
    );
  }

  Future<List<SteamOwnedGame>> fetchOwnedGames({
    required String apiKey,
    required String steamId,
  }) async {
    final json = await _getJson(
      Uri.parse('$_base/IPlayerService/GetOwnedGames/v1/').replace(
        queryParameters: {
          'key': apiKey.trim(),
          'steamid': steamId.trim(),
          'include_appinfo': '1',
          'include_played_free_games': '1',
          'format': 'json',
        },
      ),
    );
    final response = json['response'];
    if (response is! Map) {
      throw NoviumApiException(
        'Steam returned an unexpected library response.',
      );
    }
    if (response['games'] == null) {
      final count = response['game_count'];
      if (count == 0) return const [];
      throw NoviumApiException(
        'Steam did not return a library for this profile. Make sure "Game details" are public in Steam privacy settings.',
      );
    }
    final rawGames = response['games'];
    if (rawGames is! List) return const [];
    final games = <SteamOwnedGame>[];
    for (final raw in rawGames) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final appId = pickInt(map, ['appid']);
      if (appId <= 0) continue;
      final iconHash = pickString(map, ['img_icon_url']);
      games.add(
        SteamOwnedGame(
          appId: appId.toString(),
          name: pickString(map, ['name'], 'Steam App $appId'),
          playtimeMinutes: pickInt(map, ['playtime_forever']),
          playtime2WeeksMinutes: pickInt(map, ['playtime_2weeks']),
          coverUrl: coverUrlForApp(appId),
          iconUrl: iconHash.isEmpty
              ? null
              : 'https://media.steampowered.com/steamcommunity/public/images/apps/$appId/$iconHash.jpg',
        ),
      );
    }
    games.sort((a, b) {
      final byPlaytime = b.playtimeMinutes.compareTo(a.playtimeMinutes);
      if (byPlaytime != 0) return byPlaytime;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return games;
  }

  Future<SteamGameAchievements> fetchGameAchievements({
    required String apiKey,
    required String steamId,
    required String appId,
  }) async {
    final schemaJson = await _getJson(
      Uri.parse('$_base/ISteamUserStats/GetSchemaForGame/v2/').replace(
        queryParameters: {
          'key': apiKey.trim(),
          'appid': appId.trim(),
          'l': 'english',
          'format': 'json',
        },
      ),
    );
    final game = schemaJson['game'];
    final stats = game is Map ? game['availableGameStats'] : null;
    final rawSchema = stats is Map ? stats['achievements'] : null;
    if (rawSchema is! List || rawSchema.isEmpty) {
      return const SteamGameAchievements(achievements: []);
    }

    final schemaByName = <String, Map<String, dynamic>>{};
    final schemaOrder = <String>[];
    for (final raw in rawSchema) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final apiName = pickString(map, ['name']);
      if (apiName.isEmpty) continue;
      schemaByName[apiName] = map;
      schemaOrder.add(apiName);
    }
    if (schemaOrder.isEmpty) {
      return const SteamGameAchievements(achievements: []);
    }

    final playerJson = await _getJson(
      Uri.parse('$_base/ISteamUserStats/GetPlayerAchievements/v1/').replace(
        queryParameters: {
          'key': apiKey.trim(),
          'steamid': steamId.trim(),
          'appid': appId.trim(),
          'l': 'english',
          'format': 'json',
        },
      ),
    );
    final playerStats = playerJson['playerstats'];
    if (playerStats is! Map) {
      throw NoviumApiException(
        'Steam did not return achievement progress for this game. Check your Steam privacy settings.',
      );
    }
    final rawPlayer = playerStats['achievements'];
    final playerByName = <String, Map<String, dynamic>>{};
    if (rawPlayer is List) {
      for (final raw in rawPlayer) {
        if (raw is! Map) continue;
        final map = Map<String, dynamic>.from(raw);
        final apiName = pickString(map, ['apiname', 'name']);
        if (apiName.isNotEmpty) playerByName[apiName] = map;
      }
    }

    final percentages = await _fetchGlobalPercentages(appId);

    final achievements = <Achievement>[];
    for (final apiName in schemaOrder) {
      final schema = schemaByName[apiName]!;
      final player = playerByName[apiName];
      final achieved = player != null && pickInt(player, ['achieved']) == 1;
      final unlockTime = player == null ? 0 : pickInt(player, ['unlocktime']);
      final hidden = pickInt(schema, ['hidden']) == 1;
      final displayName = pickString(schema, ['displayName', 'name'], apiName);
      final description = pickString(schema, ['description']);
      final icon = achieved
          ? pickString(schema, ['icon', 'icongray'])
          : pickString(schema, ['icongray', 'icon']);
      achievements.add(
        Achievement(
          id: apiName,
          name: displayName,
          description: description,
          unlocked: achieved,
          unlockedAt: achieved && unlockTime > 0
              ? parseDate(unlockTime)
              : null,
          rarityPercent: percentages[apiName],
          iconUrl: safeImageUrl(icon),
          hidden: hidden,
        ),
      );
    }
    return SteamGameAchievements(achievements: achievements);
  }

  Future<Map<String, double>> _fetchGlobalPercentages(String appId) async {
    try {
      final json = await _getJson(
        Uri.parse(
          '$_base/ISteamUserStats/GetGlobalAchievementPercentagesForApp/v2/',
        ).replace(queryParameters: {'gameid': appId.trim(), 'format': 'json'}),
      );
      final container = json['achievementpercentages'];
      final raw = container is Map ? container['achievements'] : null;
      if (raw is! List) return const {};
      final result = <String, double>{};
      for (final entry in raw) {
        if (entry is! Map) continue;
        final map = Map<String, dynamic>.from(entry);
        final name = pickString(map, ['name']);
        final percent = pickDouble(map, ['percent']);
        if (name.isNotEmpty && percent != null) result[name] = percent;
      }
      return result;
    } catch (_) {
      return const {};
    }
  }

  static String coverUrlForApp(int appId) =>
      'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$appId/library_600x900.jpg';

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    http.Response response;
    try {
      response = await _client.get(uri).timeout(const Duration(seconds: 25));
    } on TimeoutException {
      throw NoviumApiException(
        'Steam took too long to respond. Check your connection and try again.',
      );
    } on http.ClientException {
      throw NoviumApiException(
        'Could not reach Steam. Check your internet connection.',
      );
    } catch (_) {
      throw NoviumApiException(
        'Could not reach Steam. Check your internet connection.',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw NoviumApiException(
        'Steam rejected the API key. Check your Steam Web API key in Account settings.',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode == 429) {
      throw NoviumApiException(
        'Steam rate limit reached. Wait a moment and try again.',
        statusCode: 429,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw NoviumApiException(
        'Steam API request failed (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      throw const FormatException();
    } catch (_) {
      throw NoviumApiException('Steam returned an unreadable response.');
    }
  }
}
