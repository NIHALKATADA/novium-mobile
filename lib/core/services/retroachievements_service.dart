import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/game.dart';
import '../utils/json_utils.dart';
import 'novium_api_exception.dart';

class RaProfile {
  const RaProfile({
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.profileUrl,
    this.points = 0,
  });

  final String username;
  final String displayName;
  final String? avatarUrl;
  final String? profileUrl;
  final int points;
}

class RaProgressGame {
  const RaProgressGame({
    required this.gameId,
    required this.title,
    required this.consoleName,
    required this.imageBoxArt,
    required this.imageIcon,
    required this.maxPossible,
    required this.numAwarded,
    required this.numAwardedHardcore,
    this.mostRecentAwardedDate,
  });

  final String gameId;
  final String title;
  final String consoleName;
  final String? imageBoxArt;
  final String? imageIcon;
  final int maxPossible;
  final int numAwarded;
  final int numAwardedHardcore;
  final DateTime? mostRecentAwardedDate;
}

class RaGameDetail {
  const RaGameDetail({
    required this.gameId,
    required this.title,
    required this.consoleName,
    required this.imageBoxArt,
    required this.imageIcon,
    required this.playtimeMinutes,
    required this.achievements,
  });

  final String gameId;
  final String title;
  final String consoleName;
  final String? imageBoxArt;
  final String? imageIcon;
  final int playtimeMinutes;
  final List<Achievement> achievements;
}

class RetroAchievementsService {
  RetroAchievementsService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;
  static const String _base = 'https://retroachievements.org/API';

  Future<RaProfile> fetchProfile({
    required String username,
    required String apiKey,
  }) async {
    final json = await _getJson(
      _endpoint('API_GetUserProfile.php', username: username, apiKey: apiKey),
    );
    final user = pickString(json, ['User', 'user'], username.trim());
    if (user.isEmpty) {
      throw NoviumApiException(
        'No RetroAchievements profile found for that username.',
        statusCode: 404,
      );
    }
    final avatar = pickString(json, ['UserPic', 'userPic']);
    return RaProfile(
      username: user,
      displayName: user,
      avatarUrl: avatar.isEmpty ? null : resolveImageUrl(avatar),
      profileUrl: 'https://retroachievements.org/user/$user',
      points: pickInt(json, ['TotalPoints', 'Points', 'totalPoints']),
    );
  }

  Future<List<RaProgressGame>> fetchCompletionProgress({
    required String username,
    required String apiKey,
  }) async {
    const pageSize = 500;
    final games = <RaProgressGame>[];
    var offset = 0;
    for (var page = 0; page < 12; page++) {
      final json = await _getJson(
        _endpoint(
          'API_GetUserCompletionProgress.php',
          username: username,
          apiKey: apiKey,
          extra: {'c': '$pageSize', 'o': '$offset'},
        ),
      );
      final rawResults = pickValue(json, ['Results', 'results']);
      if (rawResults is! List) break;
      for (final raw in rawResults) {
        if (raw is! Map) continue;
        final map = Map<String, dynamic>.from(raw);
        final gameId = pickString(map, ['GameID', 'gameId', 'ID']);
        if (gameId.isEmpty) continue;
        games.add(
          RaProgressGame(
            gameId: gameId,
            title: pickString(map, [
              'Title',
              'title',
            ], 'RetroAchievements Game $gameId'),
            consoleName: pickString(map, ['ConsoleName', 'consoleName']),
            imageBoxArt: _nullableImage(
              pickString(map, ['ImageBoxArt', 'imageBoxArt']),
            ),
            imageIcon: _nullableImage(
              pickString(map, ['ImageIcon', 'imageIcon']),
            ),
            maxPossible: pickInt(map, ['MaxPossible', 'maxPossible']),
            numAwarded: pickInt(map, ['NumAwarded', 'numAwarded']),
            numAwardedHardcore: pickInt(map, [
              'NumAwardedHardcore',
              'numAwardedHardcore',
            ]),
            mostRecentAwardedDate: parseDate(
              pickValue(map, [
                'MostRecentAwardedDate',
                'mostRecentAwardedDate',
              ]),
            ),
          ),
        );
      }
      final total = pickInt(json, ['Total', 'total'], games.length);
      offset += rawResults.length;
      if (rawResults.isEmpty || games.length >= total || offset >= total) break;
    }
    games.sort((a, b) {
      final aDate = a.mostRecentAwardedDate;
      final bDate = b.mostRecentAwardedDate;
      if (aDate != null && bDate != null) {
        final byDate = bDate.compareTo(aDate);
        if (byDate != 0) return byDate;
      } else if (aDate != null) {
        return -1;
      } else if (bDate != null) {
        return 1;
      }
      final byAwarded = b.numAwarded.compareTo(a.numAwarded);
      if (byAwarded != 0) return byAwarded;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    return games;
  }

  Future<RaGameDetail> fetchGameProgress({
    required String username,
    required String apiKey,
    required String gameId,
  }) async {
    final json = await _getJson(
      _endpoint(
        'API_GetGameInfoAndUserProgress.php',
        username: username,
        apiKey: apiKey,
        extra: {'g': gameId.trim(), 'a': '1'},
      ),
    );
    final rawAchievements = pickValue(json, ['Achievements', 'achievements']);
    final numDistinctPlayers = pickInt(json, [
      'NumDistinctPlayersCasual',
      'numDistinctPlayersCasual',
      'NumDistinctPlayers',
    ]);
    final parsed = <_OrderedAchievement>[];
    if (rawAchievements is Map) {
      rawAchievements.forEach((key, value) {
        if (value is! Map) return;
        final map = Map<String, dynamic>.from(value);
        final id = pickString(map, ['ID', 'id'], key.toString());
        final earnedHardcore = parseDate(
          pickValue(map, ['DateEarnedHardcore', 'dateEarnedHardcore']),
        );
        final earned = parseDate(pickValue(map, ['DateEarned', 'dateEarned']));
        final unlockedAt = earnedHardcore ?? earned;
        final unlocked = unlockedAt != null;
        final badgeName = pickString(map, ['BadgeName', 'badgeName']);
        final awarded = pickInt(map, ['NumAwarded', 'numAwarded']);
        final rarity = numDistinctPlayers > 0 && awarded > 0
            ? (awarded / numDistinctPlayers) * 100
            : null;
        parsed.add(
          _OrderedAchievement(
            order: pickInt(map, ['DisplayOrder', 'displayOrder'], 999999),
            achievement: Achievement(
              id: id,
              name: pickString(map, ['Title', 'title'], 'Achievement $id'),
              description: pickString(map, ['Description', 'description']),
              unlocked: unlocked,
              unlockedAt: unlockedAt,
              rarityPercent: rarity,
              iconUrl: badgeName.isEmpty
                  ? null
                  : 'https://media.retroachievements.org/Badge/$badgeName.png',
              points: pickInt(map, ['Points', 'points']),
            ),
          ),
        );
      });
    }
    parsed.sort((a, b) {
      final byOrder = a.order.compareTo(b.order);
      if (byOrder != 0) return byOrder;
      return a.achievement.id.compareTo(b.achievement.id);
    });

    return RaGameDetail(
      gameId: gameId,
      title: pickString(json, [
        'Title',
        'title',
      ], 'RetroAchievements Game $gameId'),
      consoleName: pickString(json, ['ConsoleName', 'consoleName']),
      imageBoxArt: _nullableImage(
        pickString(json, ['ImageBoxArt', 'imageBoxArt']),
      ),
      imageIcon: _nullableImage(pickString(json, ['ImageIcon', 'imageIcon'])),
      playtimeMinutes: pickInt(json, [
        'UserTotalPlaytime',
        'userTotalPlaytime',
      ]),
      achievements: parsed.map((entry) => entry.achievement).toList(),
    );
  }

  static String? resolveImageUrl(String? path) {
    final trimmed = path?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final String candidate;
    if (trimmed.startsWith('https://')) {
      candidate = trimmed;
    } else if (trimmed.startsWith('http://')) {
      candidate = 'https://${trimmed.substring('http://'.length)}';
    } else if (trimmed.startsWith('//')) {
      candidate = 'https:$trimmed';
    } else if (trimmed.startsWith('/')) {
      candidate = 'https://retroachievements.org$trimmed';
    } else {
      candidate = 'https://retroachievements.org/$trimmed';
    }
    return safeImageUrl(candidate);
  }

  static String? _nullableImage(String path) => resolveImageUrl(path);

  Uri _endpoint(
    String endpoint, {
    required String username,
    required String apiKey,
    Map<String, String> extra = const {},
  }) {
    return Uri.parse('$_base/$endpoint').replace(
      queryParameters: {
        'z': username.trim(),
        'u': username.trim(),
        'y': apiKey.trim(),
        ...extra,
      },
    );
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    http.Response response;
    try {
      response = await _client.get(uri).timeout(const Duration(seconds: 25));
    } on TimeoutException {
      throw NoviumApiException(
        'RetroAchievements took too long to respond. Check your connection and try again.',
      );
    } on http.ClientException {
      throw NoviumApiException(
        'Could not reach RetroAchievements. Check your internet connection.',
      );
    } catch (_) {
      throw NoviumApiException(
        'Could not reach RetroAchievements. Check your internet connection.',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw NoviumApiException(
        'RetroAchievements rejected your API key. Check the Web API Key in Account settings.',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode == 429) {
      throw NoviumApiException(
        'RetroAchievements rate limit reached. Try again shortly.',
        statusCode: 429,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw NoviumApiException(
        'RetroAchievements API request failed (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      throw const FormatException();
    } catch (_) {
      throw NoviumApiException(
        'RetroAchievements returned an unreadable response.',
      );
    }
  }
}

class _OrderedAchievement {
  const _OrderedAchievement({required this.order, required this.achievement});
  final int order;
  final Achievement achievement;
}
