import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:novium_mobile/core/services/google_drive_service.dart';
import 'package:novium_mobile/core/services/novium_api_exception.dart';
import 'package:novium_mobile/core/services/retroachievements_service.dart';
import 'package:novium_mobile/core/services/steam_service.dart';

void main() {
  group('SteamService', () {
    test('fetches owned games sorted by playtime', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/IPlayerService/GetOwnedGames/v1/');
        return http.Response(
          jsonEncode({
            'response': {
              'game_count': 2,
              'games': [
                {
                  'appid': 367520,
                  'name': 'Hollow Knight',
                  'playtime_forever': 600,
                  'img_icon_url': 'abc',
                },
                {
                  'appid': 1145360,
                  'name': 'Hades',
                  'playtime_forever': 1400,
                  'img_icon_url': 'def',
                },
              ],
            },
          }),
          200,
        );
      });
      final service = SteamService(client: client);
      final games = await service.fetchOwnedGames(
        apiKey: 'key',
        steamId: '76561198000000000',
      );
      expect(games.map((g) => g.name).toList(), ['Hades', 'Hollow Knight']);
      expect(games.first.playtimeMinutes, 1400);
      expect(games.first.coverUrl, contains('1145360'));
      expect(games.first.iconUrl, contains('/1145360/def.jpg'));
    });

    test('merges schema, player unlocks and global percentages', () async {
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path.contains('GetSchemaForGame')) {
          return http.Response(
            jsonEncode({
              'game': {
                'availableGameStats': {
                  'achievements': [
                    {
                      'name': 'ACH_ESCAPE',
                      'displayName': 'Escaped the Underworld',
                      'description': 'Clear an escape attempt.',
                      'hidden': 0,
                      'icon': 'https://example.com/icon.png',
                    },
                    {
                      'name': 'ACH_SECRET',
                      'displayName': 'Secret Ending',
                      'description': 'Find the secret.',
                      'hidden': 1,
                    },
                  ],
                },
              },
            }),
            200,
          );
        }
        if (path.contains('GetPlayerAchievements')) {
          return http.Response(
            jsonEncode({
              'playerstats': {
                'success': true,
                'achievements': [
                  {
                    'apiname': 'ACH_ESCAPE',
                    'achieved': 1,
                    'unlocktime': 1767225600,
                  },
                  {'apiname': 'ACH_SECRET', 'achieved': 0, 'unlocktime': 0},
                ],
              },
            }),
            200,
          );
        }
        if (path.contains('GetGlobalAchievementPercentagesForApp')) {
          return http.Response(
            jsonEncode({
              'achievementpercentages': {
                'achievements': [
                  {'name': 'ACH_ESCAPE', 'percent': 64.2},
                ],
              },
            }),
            200,
          );
        }
        if (path.contains('GetPlayerSummaries')) {
          return http.Response(
            jsonEncode({
              'response': {
                'players': [
                  {
                    'steamid': '76561198000000000',
                    'personaname': 'Nihal',
                    'avatarfull': 'https://example.com/avatar.jpg',
                    'profileurl': 'https://steamcommunity.com/id/nihal',
                  },
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });
      final service = SteamService(client: client);
      final profile = await service.fetchProfile(
        apiKey: 'key',
        steamId: '76561198000000000',
      );
      expect(profile.personaName, 'Nihal');
      final result = await service.fetchGameAchievements(
        apiKey: 'key',
        steamId: '76561198000000000',
        appId: '1145360',
      );
      expect(result.achievements.length, 2);
      expect(result.achievements.first.unlocked, isTrue);
      expect(result.achievements.first.unlockedAt, DateTime.utc(2026, 1, 1));
      expect(result.achievements.first.rarityPercent, 64.2);
      expect(result.achievements.last.hidden, isTrue);
      expect(result.achievements.last.unlocked, isFalse);
    });

    test('maps rejected keys to a friendly error', () async {
      final client = MockClient(
        (request) async => http.Response('Forbidden', 403),
      );
      final service = SteamService(client: client);
      await expectLater(
        service.fetchOwnedGames(apiKey: 'bad', steamId: '76561198000000000'),
        throwsA(
          isA<NoviumApiException>().having(
            (e) => e.message,
            'message',
            contains('rejected the API key'),
          ),
        ),
      );
    });
  });

  group('RetroAchievementsService', () {
    test(
      'fetches completion progress and detailed achievement progress',
      () async {
        final client = MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('API_GetUserCompletionProgress.php')) {
            return http.Response(
              jsonEncode({
                'Count': 1,
                'Total': 1,
                'Results': [
                  {
                    'GameID': 1067,
                    'Title': 'Chrono Trigger',
                    'ConsoleID': 6,
                    'ConsoleName': 'SNES',
                    'ImageIcon': '/Images/000001.png',
                    'ImageBoxArt': '/Images/000002.png',
                    'MaxPossible': 6,
                    'NumAwarded': 2,
                    'NumAwardedHardcore': 1,
                    'MostRecentAwardedDate': '2026-01-01T00:00:00+00:00',
                  },
                ],
              }),
              200,
            );
          }
          if (path.endsWith('API_GetGameInfoAndUserProgress.php')) {
            return http.Response(
              jsonEncode({
                'ID': 1067,
                'Title': 'Chrono Trigger',
                'ConsoleName': 'SNES',
                'ImageBoxArt': '/Images/000002.png',
                'NumDistinctPlayersCasual': 1000,
                'UserTotalPlaytime': 90,
                'Achievements': {
                  '1': {
                    'ID': 1,
                    'Title': 'Beyond Time',
                    'Description': 'Reach the Lavos Core.',
                    'Points': 25,
                    'BadgeName': '12345',
                    'DisplayOrder': 1,
                    'NumAwarded': 400,
                    'DateEarned': '2026-01-01 12:00:00',
                  },
                  '2': {
                    'ID': 2,
                    'Title': 'Dream Team',
                    'Description':
                        'Finish the game with every character at level 99.',
                    'Points': 100,
                    'BadgeName': '67890',
                    'DisplayOrder': 2,
                    'NumAwarded': 20,
                  },
                },
              }),
              200,
            );
          }
          if (path.endsWith('API_GetUserProfile.php')) {
            return http.Response(
              jsonEncode({
                'User': 'Nihal',
                'UserPic': '/Images/pic.png',
                'TotalPoints': 1234,
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });
        final service = RetroAchievementsService(client: client);

        final profile = await service.fetchProfile(
          username: 'Nihal',
          apiKey: 'key',
        );
        expect(profile.username, 'Nihal');
        expect(
          profile.avatarUrl,
          'https://retroachievements.org/Images/pic.png',
        );

        final progress = await service.fetchCompletionProgress(
          username: 'Nihal',
          apiKey: 'key',
        );
        expect(progress.single.title, 'Chrono Trigger');
        expect(progress.single.maxPossible, 6);
        expect(progress.single.numAwarded, 2);
        expect(
          progress.single.imageBoxArt,
          'https://retroachievements.org/Images/000002.png',
        );

        final detail = await service.fetchGameProgress(
          username: 'Nihal',
          apiKey: 'key',
          gameId: '1067',
        );
        expect(detail.playtimeMinutes, 90);
        expect(detail.achievements.length, 2);
        expect(detail.achievements.first.unlocked, isTrue);
        expect(detail.achievements.first.rarityPercent, closeTo(40, 0.001));
        expect(detail.achievements.last.unlocked, isFalse);
        expect(detail.achievements.first.iconUrl, contains('12345.png'));
      },
    );

    test('maps invalid credentials to a readable error', () async {
      final client = MockClient(
        (request) async => http.Response('Unauthorized', 401),
      );
      final service = RetroAchievementsService(client: client);
      await expectLater(
        service.fetchCompletionProgress(username: 'Nihal', apiKey: 'bad'),
        throwsA(
          isA<NoviumApiException>().having(
            (e) => e.message,
            'message',
            contains('rejected your API key'),
          ),
        ),
      );
    });
  });

  group('GoogleDriveService', () {
    test(
      'uploads and downloads novium-sync.json from the app folder',
      () async {
        var storedJson = '';
        final client = MockClient((request) async {
          final path = request.url.path;
          if (path == '/drive/v3/files' && request.method == 'GET') {
            if (storedJson.isEmpty) {
              return http.Response(jsonEncode({'files': []}), 200);
            }
            return http.Response(
              jsonEncode({
                'files': [
                  {
                    'id': 'file-123',
                    'name': 'novium-sync.json',
                    'modifiedTime': '2026-12-27T10:00:00.000Z',
                    'size': '${storedJson.length}',
                  },
                ],
              }),
              200,
            );
          }
          if (path == '/drive/v3/files' && request.method == 'POST') {
            return http.Response(
              jsonEncode({'id': 'file-123', 'name': 'novium-sync.json'}),
              200,
            );
          }
          if (path == '/upload/drive/v3/files/file-123' &&
              request.method == 'PATCH') {
            storedJson = utf8.decode(request.bodyBytes);
            return http.Response(
              jsonEncode({
                'id': 'file-123',
                'name': 'novium-sync.json',
                'modifiedTime': '2026-12-27T10:00:00.000Z',
              }),
              200,
            );
          }
          if (path == '/drive/v3/files/file-123' && request.method == 'GET') {
            return http.Response(storedJson, 200);
          }
          return http.Response('not found', 404);
        });

        final service = GoogleDriveService(
          client: client,
          authHeadersProvider: ({required bool interactive}) async => {
            'Authorization': 'Bearer test-token',
          },
          accountProvider: ({required bool interactive}) async =>
              const DriveAccountInfo(email: 'test@example.com'),
        );

        final upload = await service.uploadSnapshot('{"games":[]}');
        expect(upload.fileId, 'file-123');
        expect(storedJson, '{"games":[]}');

        final download = await service.downloadSnapshot();
        expect(download, isNotNull);
        expect(download!.json, '{"games":[]}');
        expect(download.fileId, 'file-123');
      },
    );

    test('fails clearly when OAuth is not configured', () async {
      final service = GoogleDriveService(
        client: MockClient((_) async => http.Response('{}', 200)),
      );
      await expectLater(
        service.uploadSnapshot('{}'),
        throwsA(isA<DriveNotConfiguredException>()),
      );
    });
  });
}
