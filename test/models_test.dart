import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:novium_mobile/core/models/account.dart';
import 'package:novium_mobile/core/models/game.dart';
import 'package:novium_mobile/core/services/snapshot_codec.dart';

void main() {
  group('Game model', () {
    test(
      'computes completion from achievements and falls back to summary counts',
      () {
        final now = DateTime.utc(2026, 1, 1);
        final game = Game(
          id: 'g1',
          title: 'Hades',
          platform: GamePlatform.steam,
          addedAt: now,
          updatedAt: now,
          achievements: const [
            Achievement(id: 'a1', name: 'Escape', unlocked: true),
            Achievement(id: 'a2', name: 'Heat 16'),
            Achievement(id: 'a3', name: 'Epilogue'),
            Achievement(id: 'a4', name: 'Duo Boons'),
          ],
        );
        expect(game.totalAchievements, 4);
        expect(game.unlockedAchievements, 1);
        expect(game.completionPercent, 25);
        expect(game.isPerfect, isFalse);

        final summaryOnly = Game(
          id: 'g2',
          title: 'Desktop import',
          platform: GamePlatform.epic,
          addedAt: now,
          updatedAt: now,
          summaryTotal: 40,
          summaryUnlocked: 10,
        );
        expect(summaryOnly.totalAchievements, 40);
        expect(summaryOnly.unlockedAchievements, 10);
        expect(summaryOnly.completionPercent, 25);
        expect(summaryOnly.achievements, isEmpty);
      },
    );

    test('round-trips through JSON', () {
      final now = DateTime.utc(2026, 2, 3, 4, 5, 6);
      final game = Game(
        id: 'g1',
        title: 'Celeste',
        platform: GamePlatform.xbox,
        platformDetail: 'Xbox Series X',
        status: GameStatus.completed,
        coverUrl: 'https://example.com/cover.jpg',
        playtimeMinutes: 980,
        rating: 4.5,
        notes: 'Golden strawberries',
        tags: const ['Platformer', 'Indie'],
        addedAt: now,
        updatedAt: now,
        lastPlayedAt: now,
        sourceAccountId: 'acc1',
        sourceGameId: '1234',
        developer: 'Maddy Makes Games',
        achievements: [
          Achievement(
            id: 'a1',
            name: 'Summit',
            description: 'Reach the summit',
            unlocked: true,
            unlockedAt: now,
            rarityPercent: 61.2,
            iconUrl: 'https://example.com/icon.png',
            points: 20,
            hidden: false,
          ),
        ],
      );
      final decoded = Game.fromJson(
        jsonDecode(jsonEncode(game.toJson())) as Map<String, dynamic>,
      );
      expect(decoded.title, game.title);
      expect(decoded.platform, GamePlatform.xbox);
      expect(decoded.status, GameStatus.completed);
      expect(decoded.coverUrl, game.coverUrl);
      expect(decoded.playtimeMinutes, 980);
      expect(decoded.rating, 4.5);
      expect(decoded.tags, ['Platformer', 'Indie']);
      expect(decoded.sourceAccountId, 'acc1');
      expect(decoded.achievements.single.name, 'Summit');
      expect(decoded.achievements.single.unlocked, isTrue);
      expect(decoded.achievements.single.points, 20);
    });
  });

  group('Account model', () {
    test('omits API key when exporting snapshots', () {
      final account = Account(
        id: 'a1',
        provider: AccountProvider.steam,
        label: 'Main',
        handle: 'Nihal',
        externalId: '76561198000000000',
        credential: 'super-secret-key',
        lastSyncedAt: DateTime.utc(2026, 1, 1),
      );
      final publicJson = account.toJson(includeSecrets: false);
      expect(publicJson.containsKey('credential'), isFalse);
      final localJson = account.toJson();
      expect(localJson['credential'], 'super-secret-key');
      final decoded = Account.fromJson(localJson);
      expect(decoded.provider, AccountProvider.steam);
      expect(decoded.credential, 'super-secret-key');
      expect(decoded.isConfiguredForLiveSync, isTrue);
    });
  });

  group('SnapshotCodec', () {
    final codec = SnapshotCodec();
    final now = DateTime.utc(2026, 3, 4, 5, 6, 7);

    test(
      'exports mobile schema plus desktop-compatible block and hides secrets',
      () {
        final games = [
          Game(
            id: 'g1',
            title: 'Hades',
            platform: GamePlatform.steam,
            status: GameStatus.playing,
            playtimeMinutes: 120,
            addedAt: now,
            updatedAt: now,
            sourceGameId: '1145360',
            achievements: const [
              Achievement(id: 'a1', name: 'Escape', unlocked: true),
              Achievement(id: 'a2', name: 'Epilogue'),
            ],
          ),
        ];
        final accounts = [
          Account(
            id: 'acc1',
            provider: AccountProvider.steam,
            externalId: '76561198000000000',
            credential: 'secret',
          ),
        ];
        final raw = codec.encode(
          games: games,
          accounts: accounts,
          exportedAt: now,
        );
        final root = jsonDecode(raw) as Map<String, dynamic>;
        expect(root['schema'], SnapshotCodec.schema);
        expect(root['games'], isA<List>());
        final exportedAccounts = root['accounts'] as List;
        expect(
          (exportedAccounts.first as Map).containsKey('credential'),
          isFalse,
        );
        final desktop = root['desktop'] as Map<String, dynamic>;
        expect((desktop['configs'] as List).single['appid'], '1145360');
        expect((desktop['achievementCaches'] as Map)['Hades'], isA<Map>());
        expect((desktop['playtimeTotals'] as Map)['Hades'], 120);
        expect(
          ((desktop['dashboardSummary'] as Map)['entries']
              as Map)['Hades']['unlocked'],
          1,
        );

        final decoded = codec.decode(raw);
        expect(decoded.games.single.title, 'Hades');
        expect(decoded.games.single.completionPercent, 50);
        expect(decoded.accounts.single.provider, AccountProvider.steam);
        expect(decoded.accounts.single.credential, isEmpty);
      },
    );

    test(
      'imports desktop dashboard-summary, configs and achievement cache bundle',
      () {
        final desktopBundle = jsonEncode({
          'configs': [
            {
              'name': 'Black Myth Wukong',
              'displayName': 'Black Myth: Wukong',
              'platform': 'steam',
              'appid': '2358720',
              'addedAt': '2026-01-01T00:00:00Z',
            },
            {
              'name': 'Chivalry 2 (Epic Official)',
              'displayName': 'Chivalry 2 (Epic Official)',
              'platform': 'epic-official',
              'appid': 'abc123',
            },
          ],
          'dashboardSummary': {
            'entries': {
              'Black Myth: Wukong': {
                'pct': 25,
                'platform': 'steam',
                'total': 81,
                'unlocked': 20,
                'updated': 1767225600000,
              },
              'Chivalry 2 (Epic Official)': {
                'pct': 0,
                'platform': 'epic-official',
                'total': 41,
                'unlocked': 0,
                'updated': 0,
              },
              'Summary Only Game': {
                'pct': 50,
                'platform': 'playstation',
                'total': 10,
                'unlocked': 5,
                'updated': 1767225600000,
              },
            },
          },
          'achievementCaches': {
            'Black Myth Wukong_steam_achievements_cache.json': {
              'ach_one': {'earned': true, 'earned_time': 1767225600},
              'ach_two': {'earned': false, 'earned_time': 0},
            },
          },
          'playtimeTotals': {'Black Myth: Wukong': 360},
        });

        final decoded = codec.decode(desktopBundle);
        expect(decoded.games.length, 3);
        final wukong = decoded.games.firstWhere(
          (g) => g.title == 'Black Myth: Wukong',
        );
        expect(wukong.platform, GamePlatform.steam);
        expect(wukong.playtimeMinutes, 360);
        expect(wukong.achievements.length, 2);
        expect(wukong.achievements.first.unlocked, isTrue);
        expect(wukong.achievements.first.name, 'Ach one');
        final chivalry = decoded.games.firstWhere(
          (g) => g.title.contains('Chivalry'),
        );
        expect(chivalry.platform, GamePlatform.epic);
        expect(chivalry.summaryTotal, 41);
        final summaryOnly = decoded.games.firstWhere(
          (g) => g.title == 'Summary Only Game',
        );
        expect(summaryOnly.platform, GamePlatform.playStation);
        expect(summaryOnly.completionPercent, 50);
      },
    );

    test('rejects malformed snapshots with a clear error', () {
      expect(() => codec.decode(''), throwsA(isA<SnapshotFormatException>()));
      expect(
        () => codec.decode('not json'),
        throwsA(isA<SnapshotFormatException>()),
      );
      expect(
        () => codec.decode('{"hello":"world"}'),
        throwsA(isA<SnapshotFormatException>()),
      );
    });
  });
}
