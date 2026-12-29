import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:novium_mobile/core/models/account.dart';
import 'package:novium_mobile/core/models/app_settings.dart';
import 'package:novium_mobile/core/models/game.dart';
import 'package:novium_mobile/core/services/google_drive_service.dart';
import 'package:novium_mobile/core/services/key_value_store.dart';
import 'package:novium_mobile/core/services/snapshot_codec.dart';
import 'package:novium_mobile/core/services/steam_service.dart';
import 'package:novium_mobile/core/state/app_store.dart';

MockClient _steamMock() {
  return MockClient((request) async {
    final path = request.url.path;
    if (path.contains('GetPlayerSummaries')) {
      return http.Response(
        jsonEncode({
          'response': {
            'players': [
              {
                'steamid': '76561198000000000',
                'personaname': 'Nihal',
                'profileurl': 'https://steamcommunity.com/id/nihal',
              },
            ],
          },
        }),
        200,
      );
    }
    if (path.contains('GetOwnedGames')) {
      return http.Response(
        jsonEncode({
          'response': {
            'game_count': 2,
            'games': [
              {'appid': 1145360, 'name': 'Hades', 'playtime_forever': 120},
              {'appid': 367520, 'name': 'Hollow Knight', 'playtime_forever': 0},
            ],
          },
        }),
        200,
      );
    }
    if (path.contains('GetSchemaForGame')) {
      return http.Response(
        jsonEncode({
          'game': {
            'availableGameStats': {
              'achievements': [
                {
                  'name': 'ACH_1',
                  'displayName': 'Escape',
                  'description': 'Clear a run',
                  'hidden': 0,
                },
                {
                  'name': 'ACH_2',
                  'displayName': 'Epilogue',
                  'description': 'Finish the story',
                  'hidden': 0,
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
            'achievements': [
              {'apiname': 'ACH_1', 'achieved': 1, 'unlocktime': 1767225600},
              {'apiname': 'ACH_2', 'achieved': 0, 'unlocktime': 0},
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
              {'name': 'ACH_1', 'percent': 55.5},
            ],
          },
        }),
        200,
      );
    }
    return http.Response('{}', 404);
  });
}

void main() {
  test('local mutations update stats and persist across restarts', () async {
    final storage = MemoryKeyValueStore();
    final store = AppStore(
      storage: storage,
      steam: SteamService(client: _steamMock()),
    );
    await store.init();
    expect(store.hydrated, isTrue);
    expect(store.games, isEmpty);

    final now = DateTime.utc(2026, 1, 1);
    final game = Game(
      id: 'g1',
      title: 'Hades',
      platform: GamePlatform.steam,
      status: GameStatus.backlog,
      addedAt: now,
      updatedAt: now,
      achievements: const [
        Achievement(id: 'a1', name: 'Escape'),
        Achievement(id: 'a2', name: 'Epilogue'),
      ],
    );
    await store.addGame(game);
    expect(store.totalGames, 1);
    expect(store.unlockedAchievements, 0);

    await store.logPlaytime('g1', 90);
    expect(store.gameById('g1')!.playtimeMinutes, 90);
    expect(store.gameById('g1')!.status, GameStatus.playing);

    await store.toggleAchievement('g1', 'a1');
    expect(store.gameById('g1')!.unlockedAchievements, 1);
    expect(store.gameById('g1')!.completionPercent, 50);
    expect(store.gameById('g1')!.achievements.first.unlockedAt, isNotNull);

    await store.toggleAchievement('g1', 'a2');
    expect(store.gameById('g1')!.isPerfect, isTrue);
    expect(store.gameById('g1')!.status, GameStatus.completed);

    await store.setGameRating('g1', 4.5);
    expect(store.gameById('g1')!.rating, 4.5);

    await store.toggleAchievement('g1', 'a2');
    expect(store.gameById('g1')!.unlockedAchievements, 1);
    expect(store.gameById('g1')!.achievements.last.unlockedAt, isNull);
    expect(store.gameById('g1')!.status, GameStatus.playing);

    await store.addAchievement(
      'g1',
      const Achievement(id: 'a3', name: 'Heat 16'),
    );
    expect(store.gameById('g1')!.totalAchievements, 3);

    final reloaded = AppStore(
      storage: storage,
      steam: SteamService(client: _steamMock()),
    );
    await reloaded.init();
    expect(reloaded.games.length, 1);
    expect(reloaded.games.single.playtimeMinutes, 90);
    expect(reloaded.games.single.achievements.length, 3);
    expect(reloaded.games.single.achievements.last.name, 'Heat 16');
    expect(reloaded.games.single.rating, 4.5);

    await reloaded.deleteGame('g1');
    expect(reloaded.games, isEmpty);
  });

  test('demo library provides rich stats and can be cleared', () async {
    final store = AppStore(
      storage: MemoryKeyValueStore(),
      steam: SteamService(client: _steamMock()),
    );
    await store.init();
    await store.loadDemoData();
    expect(store.totalGames, greaterThanOrEqualTo(8));
    expect(store.unlockedAchievements, greaterThan(0));
    expect(store.totalAchievements, greaterThan(store.unlockedAchievements));
    expect(store.platformCounts.keys.length, greaterThanOrEqualTo(5));
    expect(store.recentUnlocks, isNotEmpty);
    expect(store.almostComplete, isNotEmpty);
    expect(store.continuePlaying, isNotEmpty);
    expect(
      store.platformCounts.values.reduce((a, b) => a + b),
      store.totalGames,
    );

    // Loading twice should replace demo entries instead of duplicating them.
    final before = store.totalGames;
    await store.loadDemoData();
    expect(store.totalGames, before);

    await store.clearLibrary();
    expect(store.games, isEmpty);
    expect(store.accounts, isEmpty);
  });

  test(
    'snapshot import merges games and accounts without losing local data',
    () async {
      final store = AppStore(
        storage: MemoryKeyValueStore(),
        steam: SteamService(client: _steamMock()),
      );
      await store.init();
      final now = DateTime.utc(2026, 1, 1);
      await store.addGame(
        Game(
          id: 'local_1',
          title: 'Hades',
          platform: GamePlatform.steam,
          notes: 'My local notes',
          playtimeMinutes: 100,
          addedAt: now,
          updatedAt: now,
          achievements: const [
            Achievement(id: 'a1', name: 'Escape', unlocked: false),
            Achievement(id: 'a2', name: 'Epilogue', unlocked: false),
          ],
        ),
      );
      await store.addAccount(
        const Account(
          id: 'acc1',
          provider: AccountProvider.steam,
          externalId: '76561198000000000',
          credential: 'local-secret',
        ),
      );

      final codec = SnapshotCodec();
      final incoming = codec.encode(
        games: [
          Game(
            id: 'remote_hades',
            title: 'Hades',
            platform: GamePlatform.steam,
            playtimeMinutes: 240,
            status: GameStatus.playing,
            addedAt: now,
            updatedAt: DateTime.utc(2026, 2, 1),
            sourceGameId: '1145360',
            achievements: const [
              Achievement(id: 'a1', name: 'Escape', unlocked: true),
              Achievement(id: 'a2', name: 'Epilogue', unlocked: false),
              Achievement(id: 'a3', name: 'Heat 16'),
            ],
          ),
          Game(
            id: 'new_celeste',
            title: 'Celeste',
            platform: GamePlatform.xbox,
            addedAt: now,
            updatedAt: now,
            achievements: const [
              Achievement(id: 'c1', name: 'Summit', unlocked: true),
            ],
          ),
        ],
        accounts: const [
          Account(
            id: 'acc1',
            provider: AccountProvider.steam,
            handle: 'Nihal',
            externalId: '76561198000000000',
            credential: '',
          ),
        ],
      );

      final summary = await store.importSnapshotJson(incoming, merge: true);
      expect(summary.gamesAdded, 1);
      expect(summary.gamesUpdated, 1);
      expect(store.games.length, 2);
      final hades = store.games.firstWhere((g) => g.title == 'Hades');
      expect(hades.playtimeMinutes, 240);
      expect(hades.notes, 'My local notes');
      expect(hades.achievements.length, 3);
      expect(hades.achievements.first.unlocked, isTrue);
      expect(hades.completionPercent, 33);
      expect(store.accounts.single.credential, 'local-secret');
    },
  );

  test(
    'syncs a Steam account, updates achievements and is idempotent',
    () async {
      final storage = MemoryKeyValueStore();
      final secrets = MemorySecretStore();
      final store = AppStore(
        storage: storage,
        secretStore: secrets,
        steam: SteamService(client: _steamMock()),
      );
      await store.init();
      await store.addAccount(
        const Account(
          id: 'steam_acc',
          provider: AccountProvider.steam,
          externalId: '76561198000000000',
          credential: 'api-key',
        ),
      );

      final first = await store.syncAccount('steam_acc');
      expect(first.gamesAdded, 2);
      expect(first.gamesUpdated, 0);
      expect(first.achievementsUpdated, 2);
      expect(store.games.length, 2);
      final hades = store.games.firstWhere((g) => g.title == 'Hades');
      expect(hades.sourceGameId, '1145360');
      expect(hades.achievements.length, 2);
      expect(hades.unlockedAchievements, 1);
      expect(hades.completionPercent, 50);
      final account = store.accountById('steam_acc')!;
      expect(account.label, 'Nihal');
      expect(account.handle, 'Nihal');
      expect(account.lastSyncedAt, isNotNull);
      expect(account.lastSyncMessage, contains('Synced 2 Steam games'));

      final second = await store.syncAccount('steam_acc');
      expect(second.gamesAdded, 0);
      expect(second.gamesUpdated, 2);
      expect(store.games.length, 2);

      final refresh = await store.refreshGameFromSource(hades.id);
      expect(refresh.gamesUpdated, 1);
      expect(refresh.achievementsUpdated, 2);

      final reloaded = AppStore(
        storage: storage,
        secretStore: secrets,
        steam: SteamService(client: _steamMock()),
      );
      await reloaded.init();
      expect(reloaded.games.length, 2);
      expect(reloaded.accounts.single.credential, 'api-key');
    },
  );

  test('Google Drive sync uploads and restores snapshots', () async {
    var stored = '';
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/drive/v3/files' && request.method == 'GET') {
        if (stored.isEmpty) {
          return http.Response(jsonEncode({'files': []}), 200);
        }
        return http.Response(
          jsonEncode({
            'files': [
              {
                'id': 'file-1',
                'name': 'novium-sync.json',
                'modifiedTime': '2026-12-27T10:00:00.000Z',
              },
            ],
          }),
          200,
        );
      }
      if (path == '/drive/v3/files' && request.method == 'POST') {
        return http.Response(jsonEncode({'id': 'file-1'}), 200);
      }
      if (path == '/upload/drive/v3/files/file-1' &&
          request.method == 'PATCH') {
        stored = utf8.decode(request.bodyBytes);
        return http.Response(
          jsonEncode({
            'id': 'file-1',
            'modifiedTime': '2026-12-27T10:00:00.000Z',
          }),
          200,
        );
      }
      if (path == '/drive/v3/files/file-1' && request.method == 'GET') {
        return http.Response(stored, 200);
      }
      return http.Response('not found', 404);
    });
    final drive = GoogleDriveService(
      client: client,
      authHeadersProvider: ({required bool interactive}) async => {
        'Authorization': 'Bearer test',
      },
      accountProvider: ({required bool interactive}) async =>
          const DriveAccountInfo(email: 'nihal@example.com'),
    );
    final store = AppStore(
      storage: MemoryKeyValueStore(),
      steam: SteamService(client: _steamMock()),
      drive: drive,
    );
    await store.init();
    await store.addGame(
      Game(
        id: 'g1',
        title: 'Balatro',
        platform: GamePlatform.pc,
        addedAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );

    await store.updateSettings(
      store.settings.copyWith(driveServerClientId: 'test-web-client'),
    );
    final info = await store.connectDrive();
    expect(info.email, 'nihal@example.com');
    expect(store.driveConnected, isTrue);

    final message = await store.pushToDrive();
    expect(message, contains('Backed up 1 games'));
    expect(stored, contains('Balatro'));

    stored = SnapshotCodec().encode(
      games: [
        Game(
          id: 'g2',
          title: 'Chrono Trigger',
          platform: GamePlatform.retroAchievements,
          addedAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      ],
      accounts: const [],
    );
    final summary = await store.pullFromDrive(merge: true);
    expect(summary.gamesAdded, 1);
    expect(
      store.games.map((g) => g.title),
      containsAll(['Balatro', 'Chrono Trigger']),
    );
    expect(store.settings.lastDriveSyncAt, isNotNull);
  });

  test('Google Drive connect restores desktop snapshot and silent pull merges updates', () async {
    var modified = '2026-12-27T10:00:00.000Z';
    Game game(String id, String title) => Game(
      id: id,
      title: title,
      platform: GamePlatform.pc,
      addedAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    var stored = SnapshotCodec().encode(
      games: [
        game('d1', 'Black Myth Wukong'),
        game('d2', 'Phantom Blade Zero'),
      ],
      accounts: const [],
    );
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/drive/v3/files' && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'files': [
              {
                'id': 'file-1',
                'name': 'novium-sync.json',
                'modifiedTime': modified,
              },
            ],
          }),
          200,
        );
      }
      if (path == '/drive/v3/files/file-1' && request.method == 'GET') {
        return http.Response(stored, 200);
      }
      return http.Response('not found', 404);
    });
    final drive = GoogleDriveService(
      client: client,
      authHeadersProvider: ({required bool interactive}) async => {
        'Authorization': 'Bearer test',
      },
      accountProvider: ({required bool interactive}) async =>
          const DriveAccountInfo(email: 'nihal@example.com'),
    );
    final store = AppStore(
      storage: MemoryKeyValueStore(),
      steam: SteamService(client: _steamMock()),
      drive: drive,
    );
    await store.init();
    await store.updateSettings(
      store.settings.copyWith(driveServerClientId: 'test-web-client'),
    );

    await store.connectDrive();
    expect(store.games.map((g) => g.title), containsAll(['Black Myth Wukong', 'Phantom Blade Zero']));
    expect(store.settings.lastDriveSyncMessage, contains('Restored 2 games'));

    stored = SnapshotCodec().encode(
      games: [
        game('d1', 'Black Myth Wukong'),
        game('d2', 'Phantom Blade Zero'),
        game('d3', 'Chrono Trigger'),
      ],
      accounts: const [],
    );
    modified = '2026-12-27T11:00:00.000Z';
    await store.syncFromDriveSilently();
    expect(store.games.length, 3);
    expect(store.settings.lastDriveSyncMessage, contains('Restored 1 game from Google Drive'));
    expect(store.settings.lastDriveSyncAt, DateTime.utc(2026, 12, 27, 11));

    await store.syncFromDriveSilently();
    expect(store.games.length, 3);
  });

  test('disconnectDrive clears fingerprint, silent pull throttles unless forced, and pushToDrive merges newer remote changes', () async {
    var downloadCalls = 0;
    var modified = '2026-12-27T10:00:00.000Z';
    Game game(String id, String title) => Game(
      id: id,
      title: title,
      platform: GamePlatform.pc,
      addedAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    var stored = SnapshotCodec().encode(
      games: [game('d1', 'Desktop One')],
      accounts: const [],
    );
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/drive/v3/files' && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'files': [
              {
                'id': 'file-1',
                'name': 'novium-sync.json',
                'modifiedTime': modified,
              },
            ],
          }),
          200,
        );
      }
      if (path == '/drive/v3/files/file-1' && request.method == 'GET') {
        downloadCalls++;
        return http.Response(stored, 200);
      }
      if (path == '/upload/drive/v3/files/file-1' &&
          request.method == 'PATCH') {
        stored = utf8.decode(request.bodyBytes);
        modified = '2026-12-27T12:00:00.000Z';
        return http.Response(
          jsonEncode({'id': 'file-1', 'modifiedTime': modified}),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final storage = MemoryKeyValueStore();
    final drive = GoogleDriveService(
      client: client,
      authHeadersProvider: ({required bool interactive}) async => {
        'Authorization': 'Bearer test',
      },
      accountProvider: ({required bool interactive}) async =>
          const DriveAccountInfo(email: 'nihal@example.com'),
    );
    final store = AppStore(
      storage: storage,
      steam: SteamService(client: _steamMock()),
      drive: drive,
    );
    await store.init();
    await store.updateSettings(
      store.settings.copyWith(driveServerClientId: 'test-web-client'),
    );

    await store.connectDrive();
    expect(store.games.length, 1);
    expect(store.settings.lastDriveRemoteFingerprint, isNotEmpty);

    // First silent pull executes; immediate second silent pull is throttled.
    final beforeSilent = downloadCalls;
    await store.syncFromDriveSilently();
    expect(downloadCalls, beforeSilent + 1);
    await store.syncFromDriveSilently();
    expect(downloadCalls, beforeSilent + 1);

    // Forced pull bypasses the 60s throttle.
    stored = SnapshotCodec().encode(
      games: [game('d1', 'Desktop One'), game('d2', 'Desktop Two')],
      accounts: const [],
    );
    modified = '2026-12-27T10:30:00.000Z';
    await store.syncFromDriveSilently(force: true);
    expect(downloadCalls, beforeSilent + 2);
    expect(store.games.length, 2);

    // Conflict-safe pushToDrive: remote receives a newer desktop game before push.
    await store.addGame(game('m1', 'Mobile Local'));
    stored = SnapshotCodec().encode(
      games: [
        game('d1', 'Desktop One'),
        game('d2', 'Desktop Two'),
        game('d3', 'Desktop Newer'),
      ],
      accounts: const [],
    );
    modified = '2026-12-27T11:30:00.000Z';
    final pushMsg = await store.pushToDrive();
    expect(pushMsg, contains('Merged updates and backed up 4 games'));
    expect(stored, contains('Desktop Newer'));
    expect(stored, contains('Mobile Local'));

    // Disconnect clears fingerprint; reconnecting restores remote snapshot even after clearing local library.
    await store.disconnectDrive();
    expect(store.settings.lastDriveRemoteFingerprint, isEmpty);
    await store.clearLibrary();
    expect(store.games, isEmpty);
    await store.connectDrive();
    expect(store.games.length, 4);
  });

  test('logPlaytime clamps extreme durations and corrupt games JSON is backed up', () async {
    final storage = MemoryKeyValueStore();
    await storage.write('novium.games.v1', '{not valid json');
    final store = AppStore(
      storage: storage,
      steam: SteamService(client: _steamMock()),
    );
    await store.init();
    expect(store.games, isEmpty);
    expect(await storage.read('novium.games.v1.corrupt'), '{not valid json');

    await store.addGame(
      Game(
        id: 'g1',
        title: 'Hades',
        platform: GamePlatform.steam,
        addedAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );
    await store.logPlaytime('g1', 99999);
    expect(store.gameById('g1')!.playtimeMinutes, 1440);
    expect(store.totalPlaytimeMinutes, 1440);
  });

  test('snapshot merge prunes blacklisted desktop games and upgrades Steam header cover', () async {
    final store = AppStore(
      storage: MemoryKeyValueStore(),
      steam: SteamService(client: _steamMock()),
    );
    await store.init();
    await store.addGame(
      Game(
        id: 'desktop_spider_man',
        title: 'Spider-Man',
        platform: GamePlatform.steam,
        coverUrl: 'https://cdn.akamai.steamstatic.com/steam/apps/1817070/header.jpg',
        addedAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );
    await store.addGame(
      Game(
        id: 'desktop_blacklisted_app',
        title: 'Wallpaper Engine',
        platform: GamePlatform.steam,
        addedAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );
    await store.addGame(
      Game(
        id: 'manual_mobile_game',
        title: 'Balatro Mobile',
        platform: GamePlatform.android,
        addedAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );

    final snapshotJson = jsonEncode({
      'app': 'Novium',
      'schema': 'novium.sync.v1',
      'version': 1,
      'exportedAt': '2026-12-28T06:00:00.000Z',
      'blacklistedGameIds': ['desktop_blacklisted_app'],
      'games': [
        {
          'id': 'desktop_spider_man',
          'title': 'Spider-Man',
          'platform': 'steam',
          'status': 'playing',
          'coverUrl':
              'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1817070/library_600x900.jpg',
          'playtimeMinutes': 120,
          'addedAt': '2026-01-01T00:00:00.000Z',
          'updatedAt': '2026-12-28T06:00:00.000Z',
          'achievements': [],
        },
      ],
      'accounts': [],
    });

    await store.importSnapshotJson(snapshotJson, merge: true);
    expect(store.gameById('desktop_blacklisted_app'), isNull);
    expect(store.gameById('manual_mobile_game'), isNotNull);
    expect(
      store.gameById('desktop_spider_man')!.coverUrl,
      'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1817070/library_600x900.jpg',
    );
  });

  test(
    'continuePlaying ranks most recently played ahead of unplayed games with newer updatedAt',
    () async {
      final store = AppStore(
        storage: MemoryKeyValueStore(),
        steam: SteamService(client: _steamMock()),
      );
      await store.init();
      await store.addGame(
        Game(
          id: 'desktop_spider_man',
          title: 'Spider-Man Remastered',
          platform: GamePlatform.steam,
          status: GameStatus.playing,
          addedAt: DateTime.utc(2026, 12, 28),
          updatedAt: DateTime.utc(2026, 12, 28, 12, 0),
          lastPlayedAt: null,
          summaryTotal: 78,
          summaryUnlocked: 58,
        ),
      );
      await store.addGame(
        Game(
          id: 'desktop_phantom_blade_zero',
          title: 'Phantom Blade Zero',
          platform: GamePlatform.steam,
          status: GameStatus.playing,
          playtimeMinutes: 1436,
          addedAt: DateTime.utc(2026, 12, 20),
          updatedAt: DateTime.utc(2026, 12, 26, 18, 0),
          lastPlayedAt: DateTime.utc(2026, 12, 26, 18, 0),
          summaryTotal: 66,
          summaryUnlocked: 41,
        ),
      );

      expect(store.continuePlaying.first.id, 'desktop_phantom_blade_zero');
      expect(store.settings.accentId, 'mono');
      expect(AppSettings.fromJson({'accentId': 'violet'}).accentId, 'mono');
    },
  );

  test(
    'SnapshotCodec accepts synced raster data URI covers and rejects SVG data URIs',
    () {
      final codec = SnapshotCodec();
      const validJpeg = 'data:image/jpeg;base64,/9j/4AAQSkZJRgABAQAAAQABAAD/';
      const unsafeSvg = 'data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=';
      final decoded = codec.decode(
        jsonEncode({
          'app': 'Novium',
          'schema': 'novium.sync.v1',
          'version': 1,
          'games': [
            {
              'id': 'desktop_pbz',
              'title': 'Phantom Blade Zero',
              'platform': 'steam',
              'coverUrl': validJpeg,
            },
            {
              'id': 'desktop_bad',
              'title': 'Bad Cover',
              'platform': 'steam',
              'coverUrl': unsafeSvg,
            },
          ],
          'accounts': [],
        }),
      );
      expect(decoded.games[0].coverUrl, validJpeg);
      expect(decoded.games[1].coverUrl, isNull);
    },
  );

  test(
    'desktop snapshot merge reconciles finished status, achievement icons/rarity, and desktop stats parity',
    () async {
      final store = AppStore(
        storage: MemoryKeyValueStore(),
        steam: SteamService(client: _steamMock()),
      );
      await store.init();

      // Seed an existing cached mobile library where Spider-Man is wrongly
      // marked as 'playing' and lacks achievement icons/rarity.
      await store.addGame(
        Game(
          id: 'desktop_spider_man',
          title: 'Spider-Man Remastered',
          platform: GamePlatform.steam,
          status: GameStatus.playing,
          playtimeMinutes: 0,
          addedAt: DateTime.utc(2026, 12, 1),
          updatedAt: DateTime.utc(2026, 12, 20),
          achievements: const [
            Achievement(id: 'a1', name: 'Story', unlocked: true),
            Achievement(id: 'a2', name: 'Secret', unlocked: false),
          ],
        ),
      );
      await store.addGame(
        Game(
          id: 'desktop_phantom_blade_zero',
          title: 'Phantom Blade Zero',
          platform: GamePlatform.steam,
          status: GameStatus.playing,
          playtimeMinutes: 1436,
          addedAt: DateTime.utc(2026, 12, 20),
          updatedAt: DateTime.utc(2026, 12, 26),
          lastPlayedAt: DateTime.utc(2026, 12, 26),
          achievements: const [
            Achievement(id: 'p1', name: 'One', unlocked: true),
            Achievement(id: 'p2', name: 'Two', unlocked: false),
          ],
        ),
      );

      // Sync a desktop snapshot marking Spider-Man finished and enriching
      // achievement icons, rarity percentages, and developer metadata.
      final firstSync = jsonEncode({
        'app': 'Novium',
        'schema': 'novium.sync.v1',
        'version': 1,
        'finishedGameIds': ['desktop_spider_man'],
        'games': [
          {
            'id': 'desktop_spider_man',
            'title': 'Spider-Man Remastered',
            'platform': 'steam',
            'status': 'completed',
            'finished': true,
            'playtimeMinutes': 0,
            'developer': 'Insomniac Games',
            'updatedAt': '2026-12-28T10:00:00.000Z',
            'achievements': [
              {
                'id': 'a1',
                'name': 'Story',
                'unlocked': true,
                'rarityPercent': 74.2,
                'iconUrl':
                    'https://shared.fastly.steamstatic.com/community_assets/images/apps/1817070/abc.jpg',
              },
              {
                'id': 'a2',
                'name': 'Secret',
                'unlocked': false,
                'rarityPercent': 3.5,
                'hidden': true,
              },
            ],
          },
          {
            'id': 'desktop_phantom_blade_zero',
            'title': 'Phantom Blade Zero',
            'platform': 'steam',
            'status': 'playing',
            'finished': false,
            'playtimeMinutes': 1436,
            'lastPlayedAt': '2026-12-28T09:00:00.000Z',
            'updatedAt': '2026-12-28T09:00:00.000Z',
            'achievements': [
              {'id': 'p1', 'name': 'One', 'unlocked': true, 'rarityPercent': 95.5},
              {'id': 'p2', 'name': 'Two', 'unlocked': false, 'rarityPercent': 12.0},
            ],
          },
        ],
        'accounts': [],
      });

      await store.importSnapshotJson(firstSync, merge: true);
      final spidey = store.gameById('desktop_spider_man')!;
      expect(spidey.status, GameStatus.completed);
      expect(spidey.isPerfect, isFalse);
      expect(spidey.developer, 'Insomniac Games');
      expect(spidey.achievements.first.rarityPercent, 74.2);
      expect(
        spidey.achievements.first.iconUrl,
        'https://shared.fastly.steamstatic.com/community_assets/images/apps/1817070/abc.jpg',
      );
      expect(spidey.achievements.last.hidden, isTrue);

      // Finished games are excluded from Continue playing, while PBZ leads.
      expect(
        store.continuePlaying.map((g) => g.id),
        ['desktop_phantom_blade_zero'],
      );
      expect(store.completedGames, 1);
      expect(store.perfectGames, 0);
      expect(store.playedTrackedGamesCount, 1);
      expect(store.playedAchievementCompletionPercent, 50);
      expect(store.playedOrFinishedGamesCount, 2);
      expect(store.finishedPlayedPercent, 50);

      // Toggling a single achievement on a Finished (non-perfect) game does
      // not wipe its Finished status.
      await store.toggleAchievement('desktop_spider_man', 'a1');
      expect(store.gameById('desktop_spider_man')!.status, GameStatus.completed);

      // Unmarking finished on Desktop syncs back to 'playing' on Mobile.
      final secondSync = jsonEncode({
        'app': 'Novium',
        'schema': 'novium.sync.v1',
        'version': 1,
        'finishedGameIds': [],
        'games': [
          {
            'id': 'desktop_spider_man',
            'title': 'Spider-Man Remastered',
            'platform': 'steam',
            'status': 'playing',
            'finished': false,
            'playtimeMinutes': 0,
            'updatedAt': '2026-12-28T11:00:00.000Z',
            'achievements': [
              {'id': 'a1', 'name': 'Story', 'unlocked': true},
              {'id': 'a2', 'name': 'Secret', 'unlocked': false},
            ],
          },
        ],
        'accounts': [],
      });
      await store.importSnapshotJson(secondSync, merge: true);
      expect(store.gameById('desktop_spider_man')!.status, GameStatus.playing);
      expect(store.completedGames, 0);
    },
  );

  test(
    'SecretStore keeps API credentials out of persisted accounts JSON and migrates legacy secrets',
    () async {
      final storage = MemoryKeyValueStore();
      final secrets = MemorySecretStore();
      // Seed legacy plaintext credential in accounts JSON.
      await storage.write(
        'novium.accounts.v1',
        jsonEncode([
          {
            'id': 'steam_legacy',
            'provider': 'steam',
            'externalId': '76561198000000000',
            'credential': 'super-secret-steam-key',
          },
        ]),
      );

      final store = AppStore(storage: storage, secretStore: secrets);
      await store.init();
      expect(
        store.accountById('steam_legacy')!.credential,
        'super-secret-steam-key',
      );
      // Persisted JSON must now have empty credential while SecretStore holds it.
      final persistedRaw = await storage.read('novium.accounts.v1');
      expect(persistedRaw, isNotNull);
      expect(persistedRaw!, isNot(contains('super-secret-steam-key')));
      expect(
        await secrets.readSecret('novium.cred.steam_legacy'),
        'super-secret-steam-key',
      );
    },
  );

  test(
    'timestamped two-way status merge preserves newer mobile Finished edits and 401 surfaces driveNeedsReconnect',
    () async {
      final drive = GoogleDriveService(
        client: MockClient((_) async => http.Response('Unauthorized', 401)),
        authHeadersProvider: ({required bool interactive}) async {
          throw DriveSyncException('Session expired', statusCode: 401);
        },
      );
      final store = AppStore(
        storage: MemoryKeyValueStore(),
        drive: drive,
      );
      await store.init();
      await store.updateSettings(
        store.settings.copyWith(
          driveEmail: 'player@gmail.com',
          driveServerClientId: 'test-server-client',
          lastDriveRemoteFingerprint: 'file1|1000|50|abc',
        ),
      );
      await store.addGame(
        Game(
          id: 'desktop_pbz',
          title: 'Phantom Blade Zero',
          platform: GamePlatform.steam,
          status: GameStatus.playing,
          addedAt: DateTime.utc(2026, 12, 1),
          updatedAt: DateTime.utc(2026, 12, 20),
        ),
      );

      // User marks PBZ finished on Mobile right now (newer statusUpdatedAt).
      await store.toggleGameFinished('desktop_pbz');
      expect(store.gameById('desktop_pbz')!.status, GameStatus.completed);
      expect(store.gameById('desktop_pbz')!.statusUpdatedAt, isNotNull);

      // An older Desktop snapshot saying 'playing' must NOT clobber Mobile's newer Finished edit.
      final staleDesktop = jsonEncode({
        'app': 'Novium',
        'schema': 'novium.sync.v1',
        'version': 1,
        'games': [
          {
            'id': 'desktop_pbz',
            'title': 'Phantom Blade Zero',
            'platform': 'steam',
            'status': 'playing',
            'finished': false,
            'updatedAt': '2026-12-25T10:00:00.000Z',
          },
        ],
        'accounts': [],
      });
      await store.importSnapshotJson(staleDesktop, merge: true);
      expect(store.gameById('desktop_pbz')!.status, GameStatus.completed);

      // Silent pull hitting 401 sets driveNeedsReconnect cleanly.
      await store.syncFromDriveSilently(force: true);
      expect(store.driveNeedsReconnect, isTrue);
      expect(store.settings.lastDriveSyncMessage, contains('expired'));

      // clearLibrary preserves lastDriveRemoteFingerprint when Drive is connected
      // so the next silent pull does not undo the user's clear.
      await store.clearLibrary();
      expect(store.games, isEmpty);
      expect(store.settings.lastDriveRemoteFingerprint, 'file1|1000|50|abc');
    },
  );
}
