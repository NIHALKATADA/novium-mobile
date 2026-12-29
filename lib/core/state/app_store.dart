import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/account.dart';
import '../models/app_settings.dart';
import '../models/game.dart';
import '../utils/json_utils.dart';
import '../services/google_drive_service.dart';
import '../services/key_value_store.dart';
import '../services/media_cache_service.dart';
import '../services/novium_api_exception.dart';
import '../services/retroachievements_service.dart';
import '../services/snapshot_codec.dart';
import '../services/steam_service.dart';

List<dynamic>? _decodeJsonListIsolate(String raw) {
  try {
    final decoded = jsonDecode(raw);
    return decoded is List ? decoded : null;
  } catch (_) {
    return null;
  }
}

String _encodeJsonListIsolate(List<Map<String, dynamic>> items) =>
    jsonEncode(items);

class StoreException implements Exception {
  StoreException(this.message);
  final String message;

  @override
  String toString() => message;
}

class SyncResult {
  const SyncResult({
    this.gamesAdded = 0,
    this.gamesUpdated = 0,
    this.achievementsUpdated = 0,
    this.message = '',
    this.warnings = const [],
  });

  final int gamesAdded;
  final int gamesUpdated;
  final int achievementsUpdated;
  final String message;
  final List<String> warnings;
}

class ImportSummary {
  const ImportSummary({
    required this.gamesAdded,
    required this.gamesUpdated,
    required this.accountsAdded,
    required this.accountsUpdated,
    this.warnings = const [],
  });

  final int gamesAdded;
  final int gamesUpdated;
  final int accountsAdded;
  final int accountsUpdated;
  final List<String> warnings;

  String get description {
    final parts = <String>[];
    if (gamesAdded > 0) parts.add('$gamesAdded new games');
    if (gamesUpdated > 0) parts.add('$gamesUpdated updated games');
    if (accountsAdded > 0) parts.add('$accountsAdded new accounts');
    if (accountsUpdated > 0) parts.add('$accountsUpdated updated accounts');
    if (parts.isEmpty) return 'No changes were found in the snapshot.';
    return 'Imported ${parts.join(', ')}.';
  }
}

class AppStore extends ChangeNotifier {
  AppStore({
    required this.storage,
    SecretStore? secretStore,
    MediaCacheService? mediaCache,
    SteamService? steam,
    RetroAchievementsService? retro,
    GoogleDriveService? drive,
    SnapshotCodec? snapshotCodec,
  }) : secretStore = secretStore ?? MemorySecretStore(),
       mediaCache = mediaCache ?? MediaCacheService.instance,
       steam = steam ?? SteamService(),
       retro = retro ?? RetroAchievementsService(),
       drive = drive ?? GoogleDriveService(),
       snapshotCodec = snapshotCodec ?? SnapshotCodec();

  static const String _gamesKey = 'novium.games.v1';
  static const String _accountsKey = 'novium.accounts.v1';
  static const String _settingsKey = 'novium.settings.v1';
  static const String _credPrefix = 'novium.cred.';
  static const int _maxAchievementGamesPerSync = 8;
  static const Duration _silentPullCooldown = Duration(seconds: 60);
  static const Duration _saveDebounceDuration = Duration(milliseconds: 250);
  static const Duration _autoPushDebounceDuration = Duration(seconds: 6);

  final KeyValueStore storage;
  final SecretStore secretStore;
  final MediaCacheService mediaCache;
  final SteamService steam;
  final RetroAchievementsService retro;
  final GoogleDriveService drive;
  final SnapshotCodec snapshotCodec;

  List<Game> _games = [];
  List<Account> _accounts = [];
  List<Game> _gamesView = const [];
  List<Account> _accountsView = const [];
  AppSettings _settings = AppSettings.defaults;
  bool _hydrated = false;
  bool _syncingAll = false;
  String _syncAllMessage = '';
  final Set<String> _syncingAccountIds = {};
  final Map<String, String> _syncProgress = {};
  final Set<String> _syncingGameIds = {};
  bool _driveSyncInFlight = false;
  bool _driveNeedsReconnect = false;
  int _consecutiveSilentPullFailures = 0;
  DateTime? _lastSilentPullAt;
  String? _lastAppliedRemoteFingerprint;
  Timer? _saveGamesTimer;
  Timer? _autoPushTimer;
  bool _pendingGamesSave = false;
  Future<void> _activeSaveFuture = Future.value();

  bool _derivedCacheDirty = true;
  int _cachedTotalAchievements = 0;
  int _cachedUnlockedAchievements = 0;
  int _cachedCompletedGames = 0;
  int _cachedPerfectGames = 0;
  int _cachedTotalPlaytimeMinutes = 0;
  double _cachedPlayedCompletionSum = 0;
  int _cachedPlayedTrackedGames = 0;
  int _cachedPlayedOrFinishedGames = 0;
  int _cachedFinishedPlayedGames = 0;
  Map<GamePlatform, int> _cachedPlatformCounts = const {};
  List<Game> _cachedContinuePlaying = const [];
  List<Game> _cachedAlmostComplete = const [];
  List<({Game game, Achievement achievement})> _cachedRecentUnlocks = const [];

  void _setGames(List<Game> next) {
    _games = next;
    _gamesView = List.unmodifiable(next);
    _derivedCacheDirty = true;
  }

  void _setAccounts(List<Account> next) {
    _accounts = next;
    _accountsView = List.unmodifiable(next);
  }

  void _ensureDerivedCache() {
    if (!_derivedCacheDirty) return;
    var totalAch = 0;
    var unlockedAch = 0;
    var completed = 0;
    var perfect = 0;
    var playtime = 0;
    var playedCompletionSum = 0.0;
    var playedTracked = 0;
    var playedOrFinished = 0;
    var finishedPlayed = 0;
    final counts = <GamePlatform, int>{};
    final continueList = <Game>[];
    final almostList = <Game>[];
    final unlocks = <({Game game, Achievement achievement})>[];

    for (final game in _games) {
      totalAch += game.totalAchievements;
      unlockedAch += game.unlockedAchievements;
      final isFinished = game.status == GameStatus.completed || game.isPerfect;
      if (isFinished) completed++;
      if (game.isPerfect) perfect++;
      playtime += game.playtimeMinutes;
      counts[game.platform] = (counts[game.platform] ?? 0) + 1;

      final hasPlaytime = game.playtimeMinutes > 0;
      if (hasPlaytime && game.totalAchievements > 0) {
        playedCompletionSum += (game.completionRatio * 100).clamp(0.0, 100.0);
        playedTracked++;
      }
      if (hasPlaytime || isFinished) {
        playedOrFinished++;
        if (isFinished) finishedPlayed++;
      }

      final isActiveUnfinished =
          game.status != GameStatus.completed &&
          game.status != GameStatus.dropped;
      if (isActiveUnfinished &&
          (game.status == GameStatus.playing ||
              game.lastPlayedAt != null ||
              game.playtimeMinutes > 0)) {
        continueList.add(game);
      }
      final pct = game.completionPercent;
      if (pct >= 40 && pct < 100) {
        almostList.add(game);
      }
      for (final achievement in game.achievements) {
        if (achievement.unlocked) {
          unlocks.add((game: game, achievement: achievement));
        }
      }
    }

    continueList.sort((a, b) {
      final aPlayed = a.lastPlayedAt;
      final bPlayed = b.lastPlayedAt;
      if (aPlayed != null && bPlayed != null) {
        final byPlayed = bPlayed.compareTo(aPlayed);
        if (byPlayed != 0) return byPlayed;
      } else if (aPlayed != null) {
        return -1;
      } else if (bPlayed != null) {
        return 1;
      }
      final byPlaytime = b.playtimeMinutes.compareTo(a.playtimeMinutes);
      if (byPlaytime != 0) return byPlaytime;
      final byUnlocked = b.unlockedAchievements.compareTo(
        a.unlockedAchievements,
      );
      if (byUnlocked != 0) return byUnlocked;
      final byUpdated = b.updatedAt.compareTo(a.updatedAt);
      if (byUpdated != 0) return byUpdated;
      return b.completionPercent.compareTo(a.completionPercent);
    });
    almostList.sort(
      (a, b) => b.completionPercent.compareTo(a.completionPercent),
    );
    unlocks.sort((a, b) {
      final aAt = a.achievement.unlockedAt;
      final bAt = b.achievement.unlockedAt;
      if (aAt != null && bAt != null) {
        final byAt = bAt.compareTo(aAt);
        if (byAt != 0) return byAt;
      } else if (aAt != null) {
        return -1;
      } else if (bAt != null) {
        return 1;
      }
      return b.game.updatedAt.compareTo(a.game.updatedAt);
    });

    _cachedTotalAchievements = totalAch;
    _cachedUnlockedAchievements = unlockedAch;
    _cachedCompletedGames = completed;
    _cachedPerfectGames = perfect;
    _cachedTotalPlaytimeMinutes = playtime;
    _cachedPlayedCompletionSum = playedCompletionSum;
    _cachedPlayedTrackedGames = playedTracked;
    _cachedPlayedOrFinishedGames = playedOrFinished;
    _cachedFinishedPlayedGames = finishedPlayed;
    _cachedPlatformCounts = Map.unmodifiable(counts);
    _cachedContinuePlaying = List.unmodifiable(continueList);
    _cachedAlmostComplete = List.unmodifiable(almostList);
    _cachedRecentUnlocks = List.unmodifiable(unlocks);
    _derivedCacheDirty = false;
  }

  static Future<AppStore> create({
    SteamService? steam,
    RetroAchievementsService? retro,
    GoogleDriveService? drive,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final hybridStorage = await HybridFileKeyValueStore.create(prefs);
    final media = await MediaCacheService.initializeDefault();
    final secrets = kIsWeb ? MemorySecretStore() : SecureSecretStore();
    final store = AppStore(
      storage: hybridStorage,
      secretStore: secrets,
      mediaCache: media,
      steam: steam,
      retro: retro,
      drive: drive,
    );
    await store.init();
    unawaited(media.pruneIfNeeded());
    return store;
  }

  bool get hydrated => _hydrated;
  List<Game> get games => _gamesView;
  List<Account> get accounts => _accountsView;
  AppSettings get settings => _settings;
  bool get isSyncingAll => _syncingAll;
  String get syncAllMessage => _syncAllMessage;
  bool get driveNeedsReconnect => _driveNeedsReconnect;
  bool get isDriveSyncing => _driveSyncInFlight;

  bool isSyncingAccount(String id) => _syncingAccountIds.contains(id);
  String syncProgressFor(String id) => _syncProgress[id] ?? '';
  bool isSyncingGame(String id) => _syncingGameIds.contains(id);

  Game? gameById(String id) {
    for (final game in _games) {
      if (game.id == id) return game;
    }
    return null;
  }

  Account? accountById(String id) {
    for (final account in _accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  Account? linkedLiveAccountForGame(Game game) {
    if (game.sourceAccountId == null || game.sourceGameId == null) return null;
    final account = accountById(game.sourceAccountId!);
    if (account == null || !account.isConfiguredForLiveSync) return null;
    return account;
  }

  bool get isDriveConfigured => drive.isConfigured(
    clientId: _settings.driveClientId,
    serverClientId: _settings.driveServerClientId,
  );

  bool get driveConnected => _settings.hasDriveAccount;

  // ---------------------------------------------------------------------------
  // Derived stats
  // ---------------------------------------------------------------------------

  int get totalGames => _games.length;

  int get totalAchievements {
    _ensureDerivedCache();
    return _cachedTotalAchievements;
  }

  int get unlockedAchievements {
    _ensureDerivedCache();
    return _cachedUnlockedAchievements;
  }

  double get overallCompletion => totalAchievements == 0
      ? 0
      : (unlockedAchievements / totalAchievements).clamp(0.0, 1.0);

  int get overallCompletionPercent => (overallCompletion * 100).round();

  int get playedTrackedGamesCount {
    _ensureDerivedCache();
    return _cachedPlayedTrackedGames;
  }

  /// Average achievement completion ratio across games with tracked playtime,
  /// matching desktop Novium's "Played Ach." metric.
  double get playedAchievementCompletion {
    _ensureDerivedCache();
    if (_cachedPlayedTrackedGames <= 0) return overallCompletion;
    return (_cachedPlayedCompletionSum / _cachedPlayedTrackedGames / 100.0)
        .clamp(0.0, 1.0);
  }

  int get playedAchievementCompletionPercent =>
      (playedAchievementCompletion * 100).round();

  int get playedOrFinishedGamesCount {
    _ensureDerivedCache();
    return _cachedPlayedOrFinishedGames;
  }

  int get finishedPlayedPercent {
    _ensureDerivedCache();
    if (_cachedPlayedOrFinishedGames <= 0) return 0;
    return ((_cachedFinishedPlayedGames / _cachedPlayedOrFinishedGames) * 100)
        .round();
  }

  int get completedGames {
    _ensureDerivedCache();
    return _cachedCompletedGames;
  }

  int get perfectGames {
    _ensureDerivedCache();
    return _cachedPerfectGames;
  }

  int get totalPlaytimeMinutes {
    _ensureDerivedCache();
    return _cachedTotalPlaytimeMinutes;
  }

  double get totalPlaytimeHours => totalPlaytimeMinutes / 60.0;

  Map<GamePlatform, int> get platformCounts {
    _ensureDerivedCache();
    return _cachedPlatformCounts;
  }

  List<Game> get continuePlaying {
    _ensureDerivedCache();
    return _cachedContinuePlaying;
  }

  List<Game> get almostComplete {
    _ensureDerivedCache();
    return _cachedAlmostComplete;
  }

  List<({Game game, Achievement achievement})> get recentUnlocks {
    _ensureDerivedCache();
    return _cachedRecentUnlocks;
  }

  // ---------------------------------------------------------------------------
  // Persistence
  // ---------------------------------------------------------------------------

  Future<void> init() async {
    final loaded = await Future.wait<String?>([
      storage.read(_settingsKey),
      storage.read(_gamesKey),
      storage.read(_accountsKey),
    ]);
    final rawSettings = loaded[0];
    if (rawSettings != null && rawSettings.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawSettings);
        if (decoded is Map) {
          _settings = AppSettings.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {
        _settings = AppSettings.defaults;
      }
    }
    _lastAppliedRemoteFingerprint =
        _settings.lastDriveRemoteFingerprint.isEmpty
        ? null
        : _settings.lastDriveRemoteFingerprint;

    final rawGames = loaded[1];
    if (rawGames != null && rawGames.trim().isNotEmpty) {
      List<dynamic>? decodedList;
      if (!kIsWeb && rawGames.length > 120 * 1024) {
        decodedList = await compute(_decodeJsonListIsolate, rawGames);
      } else {
        decodedList = _decodeJsonListIsolate(rawGames);
      }
      if (decodedList == null) {
        await storage.write('$_gamesKey.corrupt', rawGames);
        _setGames([]);
      } else {
        final games = <Game>[];
        final seenIds = <String>{};
        var skipped = 0;
        for (final entry in decodedList) {
          if (entry is! Map) {
            skipped++;
            continue;
          }
          try {
            final game = Game.fromJson(Map<String, dynamic>.from(entry));
            final id = game.id.trim();
            if (id.isEmpty || !seenIds.add(id)) {
              skipped++;
              continue;
            }
            games.add(game);
          } catch (_) {
            skipped++;
          }
        }
        if (skipped > 0) {
          await storage.write('$_gamesKey.corrupt', rawGames);
        }
        if (mediaCache.isSupported && _hasInlineDataUris(games)) {
          final externalized = await _externalizeGamesMedia(games);
          _setGames(externalized);
          await _saveGamesNow();
        } else {
          _setGames(games);
        }
      }
    }
    final rawAccounts = loaded[2];
    if (rawAccounts != null && rawAccounts.trim().isNotEmpty) {
      List<dynamic>? decodedAccounts;
      try {
        final decoded = jsonDecode(rawAccounts);
        if (decoded is List) decodedAccounts = decoded;
      } catch (_) {}
      if (decodedAccounts == null) {
        await storage.write('$_accountsKey.corrupt', rawAccounts);
        _setAccounts([]);
      } else {
        final accounts = <Account>[];
        final seenIds = <String>{};
        var skipped = 0;
        var migratedSecrets = false;
        for (final entry in decodedAccounts) {
          if (entry is! Map) {
            skipped++;
            continue;
          }
          try {
            var account = Account.fromJson(Map<String, dynamic>.from(entry));
            final id = account.id.trim();
            if (id.isEmpty || !seenIds.add(id)) {
              skipped++;
              continue;
            }
            if (account.credential.isNotEmpty) {
              // Migrate plaintext credential into encrypted SecretStore.
              await secretStore.writeSecret(
                '$_credPrefix$id',
                account.credential,
              );
              migratedSecrets = true;
            } else {
              final storedSecret = await secretStore.readSecret(
                '$_credPrefix$id',
              );
              if (storedSecret != null && storedSecret.isNotEmpty) {
                account = account.copyWith(credential: storedSecret);
              }
            }
            accounts.add(account);
          } catch (_) {
            skipped++;
          }
        }
        if (skipped > 0) {
          await storage.write('$_accountsKey.corrupt', rawAccounts);
        }
        _setAccounts(accounts);
        if (migratedSecrets) {
          await _saveAccounts();
        }
      }
    }
    _hydrated = true;
    notifyListeners();
  }

  bool get _useDebouncedNativePersistence =>
      storage is HybridFileKeyValueStore;

  bool _hasInlineDataUris(List<Game> games) {
    for (final game in games) {
      if ((game.coverUrl ?? '').startsWith('data:image/')) return true;
      for (final ach in game.achievements) {
        if ((ach.iconUrl ?? '').startsWith('data:image/')) return true;
      }
    }
    return false;
  }

  Future<Game> _externalizeGameMedia(Game game) async {
    if (!mediaCache.isSupported) return game;
    var changed = false;
    var nextCover = game.coverUrl;
    if (nextCover != null && nextCover.startsWith('data:image/')) {
      final external = await mediaCache.externalizeDataUri(nextCover);
      if (external != nextCover) {
        nextCover = external;
        changed = true;
      }
    }
    List<Achievement>? nextAchs;
    for (var i = 0; i < game.achievements.length; i++) {
      final ach = game.achievements[i];
      final icon = ach.iconUrl;
      if (icon != null && icon.startsWith('data:image/')) {
        final external = await mediaCache.externalizeDataUri(icon);
        if (external != icon) {
          nextAchs ??= List<Achievement>.from(game.achievements);
          nextAchs[i] = ach.copyWith(iconUrl: external);
          changed = true;
        }
      }
    }
    if (!changed) return game;
    return game.copyWith(
      coverUrl: nextCover,
      achievements: nextAchs ?? game.achievements,
    );
  }

  Future<List<Game>> _externalizeGamesMedia(List<Game> games) async {
    if (!mediaCache.isSupported) return games;
    final out = <Game>[];
    for (final game in games) {
      out.add(await _externalizeGameMedia(game));
    }
    return out;
  }

  Future<void> _saveGamesNow() {
    _saveGamesTimer?.cancel();
    _saveGamesTimer = null;
    _pendingGamesSave = false;
    final snapshot = _games.map((game) => game.toJson()).toList();
    _activeSaveFuture = _activeSaveFuture.then((_) async {
      final encoded = !kIsWeb && snapshot.length >= 25
          ? await compute(_encodeJsonListIsolate, snapshot)
          : jsonEncode(snapshot);
      await storage.write(_gamesKey, encoded);
    });
    return _activeSaveFuture;
  }

  Future<void> _saveGames({bool immediate = false}) {
    if (immediate || !_useDebouncedNativePersistence) {
      return _saveGamesNow();
    }
    _pendingGamesSave = true;
    _saveGamesTimer?.cancel();
    _saveGamesTimer = Timer(_saveDebounceDuration, () {
      unawaited(_saveGamesNow());
    });
    return Future.value();
  }

  /// Flushes any debounced game writes immediately (call on app pause/exit).
  Future<void> flushPendingSaves() async {
    if (_pendingGamesSave || _saveGamesTimer != null) {
      await _saveGamesNow();
    } else {
      await _activeSaveFuture;
    }
  }

  void _scheduleAutoPush() {
    if (!_useDebouncedNativePersistence) return;
    if (!driveConnected || !isDriveConfigured || _driveNeedsReconnect) return;
    _autoPushTimer?.cancel();
    _autoPushTimer = Timer(_autoPushDebounceDuration, () {
      unawaited(_autoPushSilently());
    });
  }

  Future<void> _autoPushSilently() async {
    if (_driveSyncInFlight || !driveConnected || !isDriveConfigured) return;
    if (_driveNeedsReconnect) return;
    try {
      await pushToDrive(interactive: false);
    } on DriveSyncException catch (error) {
      if (error.statusCode == 401) {
        _driveNeedsReconnect = true;
        _settings = _settings.copyWith(
          lastDriveSyncMessage:
              'Google Drive session expired · Reconnect to resume sync',
        );
        notifyListeners();
        await _saveSettings();
      }
    } catch (_) {
      // Offline or transient failure: local edits are safe on disk and will
      // push on the next online edit or manual sync.
    }
  }

  Future<void> _saveAccounts() async {
    for (final account in _accounts) {
      if (account.credential.isNotEmpty) {
        await secretStore.writeSecret(
          '$_credPrefix${account.id}',
          account.credential,
        );
      } else {
        await secretStore.deleteSecret('$_credPrefix${account.id}');
      }
    }
    // Strip secrets from persisted JSON so credentials live only in SecretStore.
    await storage.write(
      _accountsKey,
      jsonEncode(
        _accounts
            .map((account) => account.toJson(includeSecrets: false))
            .toList(),
      ),
    );
  }

  Future<void> _saveSettings() =>
      storage.write(_settingsKey, jsonEncode(_settings.toJson()));

  @override
  void dispose() {
    _saveGamesTimer?.cancel();
    _autoPushTimer?.cancel();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Local game mutations
  // ---------------------------------------------------------------------------

  Future<void> addGame(Game game) async {
    final prepared = await _externalizeGameMedia(game);
    _setGames([..._games, prepared]);
    notifyListeners();
    await _saveGames();
    _scheduleAutoPush();
  }

  Future<void> updateGame(Game game) async {
    final index = _games.indexWhere((entry) => entry.id == game.id);
    if (index < 0) return;
    final previous = _games[index];
    final now = DateTime.now().toUtc();
    final updated = await _externalizeGameMedia(
      game.copyWith(
        updatedAt: now,
        statusUpdatedAt: game.status != previous.status
            ? now
            : (game.statusUpdatedAt ?? previous.statusUpdatedAt),
        notesUpdatedAt: game.notes != previous.notes
            ? now
            : (game.notesUpdatedAt ?? previous.notesUpdatedAt),
      ),
    );
    final next = [..._games];
    next[index] = updated;
    _setGames(next);
    notifyListeners();
    await _saveGames();
    _scheduleAutoPush();
  }

  Set<String> _activeMediaRefs() {
    final refs = <String>{};
    for (final game in _games) {
      final cover = game.coverUrl?.trim();
      if (cover != null && cover.startsWith(MediaCacheService.schemePrefix)) {
        refs.add(cover);
      }
      for (final ach in game.achievements) {
        final icon = ach.iconUrl?.trim();
        if (icon != null && icon.startsWith(MediaCacheService.schemePrefix)) {
          refs.add(icon);
        }
      }
    }
    return refs;
  }

  Future<void> deleteGame(String id) async {
    _setGames(_games.where((game) => game.id != id).toList());
    notifyListeners();
    await _saveGames();
    if (mediaCache.isSupported) {
      unawaited(mediaCache.pruneUnreferencedMedia(_activeMediaRefs()));
    }
    _scheduleAutoPush();
  }

  Future<void> setGameStatus(String gameId, GameStatus status) async {
    final index = _games.indexWhere((game) => game.id == gameId);
    if (index < 0) return;
    final now = DateTime.now().toUtc();
    final next = [..._games];
    next[index] = next[index].copyWith(
      status: status,
      statusUpdatedAt: now,
      updatedAt: now,
    );
    _setGames(next);
    notifyListeners();
    await _saveGames();
    _scheduleAutoPush();
  }

  Future<bool> toggleGameFinished(String gameId) async {
    final index = _games.indexWhere((game) => game.id == gameId);
    if (index < 0) return false;
    final game = _games[index];
    final nextFinished = game.status != GameStatus.completed;
    final nextStatus = nextFinished
        ? GameStatus.completed
        : ((game.playtimeMinutes > 0 ||
                  game.unlockedAchievements > 0 ||
                  game.lastPlayedAt != null)
              ? GameStatus.playing
              : GameStatus.backlog);
    await setGameStatus(gameId, nextStatus);
    return nextFinished;
  }

  Future<void> setGameRating(String gameId, double? rating) async {
    final index = _games.indexWhere((game) => game.id == gameId);
    if (index < 0) return;
    final next = [..._games];
    next[index] = next[index].copyWith(
      rating: rating,
      updatedAt: DateTime.now().toUtc(),
    );
    _setGames(next);
    notifyListeners();
    await _saveGames();
  }

  Future<void> logPlaytime(String gameId, int minutes) async {
    if (minutes <= 0) return;
    final clampedMinutes = minutes.clamp(1, 1440);
    final index = _games.indexWhere((game) => game.id == gameId);
    if (index < 0) return;
    final now = DateTime.now().toUtc();
    final game = _games[index];
    final next = [..._games];
    next[index] = game.copyWith(
      playtimeMinutes: game.playtimeMinutes + clampedMinutes,
      lastPlayedAt: now,
      updatedAt: now,
      status: game.status == GameStatus.backlog
          ? GameStatus.playing
          : game.status,
    );
    _setGames(next);
    notifyListeners();
    await _saveGames();
    _scheduleAutoPush();
  }

  Future<void> toggleAchievement(String gameId, String achievementId) async {
    final index = _games.indexWhere((game) => game.id == gameId);
    if (index < 0) return;
    final now = DateTime.now().toUtc();
    final game = _games[index];
    final achievements = game.achievements.map((achievement) {
      if (achievement.id != achievementId) return achievement;
      final unlocked = !achievement.unlocked;
      return achievement.copyWith(
        unlocked: unlocked,
        unlockedAt: unlocked ? now : null,
      );
    }).toList();
    final wasPerfect = game.isPerfect;
    final allUnlocked =
        achievements.isNotEmpty && achievements.every((a) => a.unlocked);
    var status = game.status;
    if (allUnlocked && status != GameStatus.completed) {
      status = GameStatus.completed;
    } else if (wasPerfect && !allUnlocked && status == GameStatus.completed) {
      status = GameStatus.playing;
    }
    final next = [..._games];
    next[index] = game.copyWith(
      achievements: achievements,
      status: status,
      summaryTotal: achievements.length,
      summaryUnlocked: achievements.where((a) => a.unlocked).length,
      updatedAt: now,
    );
    _setGames(next);
    notifyListeners();
    await _saveGames();
    _scheduleAutoPush();
  }

  Future<void> addAchievement(String gameId, Achievement achievement) async {
    final index = _games.indexWhere((game) => game.id == gameId);
    if (index < 0) return;
    final game = _games[index];
    final existing = game.achievements
        .where((a) => a.id == achievement.id)
        .toList();
    if (existing.isNotEmpty) {
      await updateAchievement(gameId, achievement);
      return;
    }
    final achievements = [...game.achievements, achievement];
    final next = [..._games];
    next[index] = game.copyWith(
      achievements: achievements,
      summaryTotal: achievements.length,
      summaryUnlocked: achievements.where((a) => a.unlocked).length,
      updatedAt: DateTime.now().toUtc(),
    );
    _setGames(next);
    notifyListeners();
    await _saveGames();
  }

  Future<void> updateAchievement(String gameId, Achievement achievement) async {
    final index = _games.indexWhere((game) => game.id == gameId);
    if (index < 0) return;
    final game = _games[index];
    final achievements = game.achievements
        .map((entry) => entry.id == achievement.id ? achievement : entry)
        .toList();
    final allUnlocked =
        achievements.isNotEmpty && achievements.every((a) => a.unlocked);
    final next = [..._games];
    next[index] = game.copyWith(
      achievements: achievements,
      status: allUnlocked && game.status != GameStatus.completed
          ? GameStatus.completed
          : game.status,
      summaryTotal: achievements.length,
      summaryUnlocked: achievements.where((a) => a.unlocked).length,
      updatedAt: DateTime.now().toUtc(),
    );
    _setGames(next);
    notifyListeners();
    await _saveGames();
  }

  Future<void> removeAchievement(String gameId, String achievementId) async {
    final index = _games.indexWhere((game) => game.id == gameId);
    if (index < 0) return;
    final game = _games[index];
    final achievements = game.achievements
        .where((achievement) => achievement.id != achievementId)
        .toList();
    final next = [..._games];
    next[index] = game.copyWith(
      achievements: achievements,
      summaryTotal: achievements.length,
      summaryUnlocked: achievements.where((a) => a.unlocked).length,
      updatedAt: DateTime.now().toUtc(),
    );
    _setGames(next);
    notifyListeners();
    await _saveGames();
  }

  // ---------------------------------------------------------------------------
  // Accounts & live sync
  // ---------------------------------------------------------------------------

  Future<void> addAccount(Account account) async {
    _setAccounts([..._accounts, account]);
    notifyListeners();
    await _saveAccounts();
  }

  Future<void> updateAccount(Account account) async {
    final index = _accounts.indexWhere((entry) => entry.id == account.id);
    if (index < 0) return;
    final next = [..._accounts];
    next[index] = account;
    _setAccounts(next);
    notifyListeners();
    await _saveAccounts();
  }

  Future<void> deleteAccount(String id) async {
    await secretStore.deleteSecret('$_credPrefix$id');
    _setAccounts(_accounts.where((account) => account.id != id).toList());
    final nextGames = _games.map((game) {
      if (game.sourceAccountId != id) return game;
      return game.copyWith(sourceAccountId: null);
    }).toList();
    _setGames(nextGames);
    notifyListeners();
    await _saveAccounts();
    await _saveGames();
  }

  Future<SyncResult> syncAccount(
    String accountId, {
    void Function(String)? onProgress,
  }) async {
    final account = accountById(accountId);
    if (account == null) throw StoreException('Account not found.');
    if (!account.provider.supportsLiveSync) {
      throw StoreException(
        '${account.provider.label} accounts are manual profile links and do not have a live API sync.',
      );
    }
    if (_syncingAccountIds.contains(accountId)) {
      return const SyncResult(
        message: 'A sync is already running for this account.',
      );
    }
    _syncingAccountIds.add(accountId);
    _syncProgress[accountId] = 'Starting sync...';
    notifyListeners();
    void progress(String message) {
      _syncProgress[accountId] = message;
      onProgress?.call(message);
      notifyListeners();
    }

    try {
      final _SyncOutcome outcome;
      switch (account.provider) {
        case AccountProvider.steam:
          outcome = await _syncSteam(account, progress);
        case AccountProvider.retroAchievements:
          outcome = await _syncRetro(account, progress);
        default:
          throw StoreException(
            '${account.provider.label} does not support live sync.',
          );
      }
      final freshAccount = accountById(accountId);
      if (freshAccount != null) {
        var patched = freshAccount;
        final patch = outcome.accountPatch;
        if (patch != null) {
          patched = patched.copyWith(
            label: patch.label != account.label ? patch.label : patched.label,
            handle: patch.handle != account.handle
                ? patch.handle
                : patched.handle,
            profileUrl: patch.profileUrl != account.profileUrl
                ? patch.profileUrl
                : patched.profileUrl,
          );
        }
        patched = patched.copyWith(
          lastSyncedAt: DateTime.now().toUtc(),
          lastSyncMessage: outcome.result.message,
        );
        _replaceAccount(patched);
      }
      _syncProgress[accountId] = outcome.result.message;
      await _saveGames();
      await _saveAccounts();
      return outcome.result;
    } catch (error) {
      final message = describeError(error);
      final freshAccount = accountById(accountId);
      if (freshAccount != null) {
        _replaceAccount(
          freshAccount.copyWith(lastSyncMessage: 'Sync failed: $message'),
        );
      }
      _syncProgress[accountId] = 'Sync failed: $message';
      await _saveAccounts();
      rethrow;
    } finally {
      _syncingAccountIds.remove(accountId);
      _syncProgress.remove(accountId);
      notifyListeners();
    }
  }

  Future<String> syncAllAccounts({void Function(String)? onProgress}) async {
    if (_syncingAll) return 'A sync is already running.';
    final liveAccounts = _accounts
        .where((account) => account.provider.supportsLiveSync)
        .toList();
    if (liveAccounts.isEmpty) {
      const message =
          'Link a Steam or RetroAchievements account to start syncing.';
      _syncAllMessage = message;
      notifyListeners();
      return message;
    }
    final configured = liveAccounts
        .where((account) => account.isConfiguredForLiveSync)
        .toList();
    if (configured.isEmpty) {
      const message =
          'Add an API key to your linked live account before syncing.';
      _syncAllMessage = message;
      notifyListeners();
      return message;
    }
    _syncingAll = true;
    _syncAllMessage = 'Starting sync...';
    notifyListeners();
    var succeeded = 0;
    final errors = <String>[];
    try {
      for (final account in configured) {
        _syncAllMessage = 'Syncing ${account.displayName}...';
        onProgress?.call(_syncAllMessage);
        notifyListeners();
        try {
          final result = await syncAccount(
            account.id,
            onProgress: (message) {
              _syncAllMessage = '${account.displayName}: $message';
              onProgress?.call(_syncAllMessage);
              notifyListeners();
            },
          );
          succeeded++;
          _syncAllMessage = result.message;
        } catch (error) {
          errors.add('${account.provider.label}: ${describeError(error)}');
        }
      }
    } finally {
      _syncingAll = false;
    }
    final skipped = liveAccounts.length - configured.length;
    final buffer = StringBuffer(
      'Synced $succeeded of ${configured.length} live account${configured.length == 1 ? '' : 's'}',
    );
    if (skipped > 0) buffer.write(' ($skipped missing credentials)');
    if (errors.isNotEmpty) buffer.write(' - ${errors.first}');
    final message = buffer.toString();
    _syncAllMessage = message;
    notifyListeners();
    return message;
  }

  Future<SyncResult> refreshGameFromSource(
    String gameId, {
    void Function(String)? onProgress,
  }) async {
    final game = gameById(gameId);
    if (game == null) throw StoreException('Game not found.');
    if (game.sourceAccountId == null || game.sourceGameId == null) {
      throw StoreException(
        'Link this game to a Steam or RetroAchievements account first.',
      );
    }
    final account = accountById(game.sourceAccountId!);
    if (account == null || !account.isConfiguredForLiveSync) {
      throw StoreException('The linked account is missing or has no API key.');
    }
    if (_syncingGameIds.contains(gameId)) {
      return const SyncResult(message: 'Already refreshing this game.');
    }
    _syncingGameIds.add(gameId);
    notifyListeners();
    try {
      onProgress?.call('Fetching latest achievements...');
      List<Achievement> achievements;
      int? playtimeMinutes;
      String? remoteTitle;
      String? coverUrl;
      if (account.provider == AccountProvider.steam) {
        final result = await steam.fetchGameAchievements(
          apiKey: account.credential,
          steamId: account.identifier,
          appId: game.sourceGameId!,
        );
        achievements = result.achievements;
      } else if (account.provider == AccountProvider.retroAchievements) {
        final detail = await retro.fetchGameProgress(
          username: account.identifier,
          apiKey: account.credential,
          gameId: game.sourceGameId!,
        );
        achievements = detail.achievements;
        playtimeMinutes = detail.playtimeMinutes;
        remoteTitle = detail.title;
        coverUrl = detail.imageBoxArt ?? detail.imageIcon;
      } else {
        throw StoreException(
          '${account.provider.label} does not support live achievement sync.',
        );
      }
      final incoming = Game(
        id: game.id,
        title: remoteTitle == null || remoteTitle.isEmpty
            ? game.title
            : remoteTitle,
        platform: game.platform,
        platformDetail: game.platformDetail,
        status: game.status,
        coverUrl: game.coverUrl ?? coverUrl,
        playtimeMinutes: math.max(game.playtimeMinutes, playtimeMinutes ?? 0),
        rating: game.rating,
        notes: game.notes,
        tags: game.tags,
        addedAt: game.addedAt,
        updatedAt: DateTime.now().toUtc(),
        lastPlayedAt: game.lastPlayedAt,
        sourceAccountId: account.id,
        sourceGameId: game.sourceGameId,
        developer: game.developer,
        achievements: achievements,
        summaryTotal: achievements.length,
        summaryUnlocked: achievements.where((a) => a.unlocked).length,
      );
      _upsertLocal(
        incoming,
        preserveExistingTitle: true,
        preferExistingPlatform: true,
      );
      await _saveGames();
      notifyListeners();
      return SyncResult(
        gamesUpdated: 1,
        achievementsUpdated: achievements.length,
        message: achievements.isEmpty
            ? 'No achievements found for ${game.title}.'
            : 'Updated ${achievements.length} achievements for ${game.title}.',
      );
    } finally {
      _syncingGameIds.remove(gameId);
      notifyListeners();
    }
  }

  Future<_SyncOutcome> _syncSteam(
    Account account,
    void Function(String) progress,
  ) async {
    final apiKey = account.credential.trim();
    final steamId = account.identifier.trim();
    if (apiKey.isEmpty) {
      throw StoreException(
        'Steam Web API key is missing. Edit the account to add one.',
      );
    }
    if (!RegExp(r'^\d{17}$').hasMatch(steamId)) {
      throw StoreException('SteamID64 must be a 17-digit number.');
    }
    progress('Checking Steam profile...');
    final profile = await steam.fetchProfile(apiKey: apiKey, steamId: steamId);
    progress('Fetching Steam library...');
    final owned = await steam.fetchOwnedGames(apiKey: apiKey, steamId: steamId);
    progress('Importing ${owned.length} Steam games...');

    final now = DateTime.now().toUtc();
    var added = 0;
    var updated = 0;
    final remoteGames = <String, Game>{};
    for (final remote in owned) {
      final incoming = Game(
        id: 'steam_${remote.appId}',
        title: remote.name,
        platform: GamePlatform.steam,
        status: remote.playtimeMinutes > 0
            ? GameStatus.playing
            : GameStatus.backlog,
        coverUrl: remote.coverUrl,
        playtimeMinutes: remote.playtimeMinutes,
        addedAt: now,
        updatedAt: now,
        lastPlayedAt: remote.playtime2WeeksMinutes > 0 ? now : null,
        sourceAccountId: account.id,
        sourceGameId: remote.appId,
      );
      remoteGames[remote.appId] = incoming;
      final existed = _findGameIndex(incoming) >= 0;
      _upsertLocal(
        incoming,
        preserveExistingTitle: true,
        preferExistingPlatform: true,
      );
      if (existed) {
        updated++;
      } else {
        added++;
      }
    }

    final topGames = owned
        .where((game) => game.playtimeMinutes > 0)
        .take(_maxAchievementGamesPerSync)
        .toList();
    var achievementsUpdated = 0;
    final warnings = <String>[];
    if (topGames.isEmpty) {
      progress('Imported ${owned.length} games');
    }
    for (var i = 0; i < topGames.length; i++) {
      final remote = topGames[i];
      progress('Achievements ${i + 1}/${topGames.length}: ${remote.name}');
      try {
        final details = await steam.fetchGameAchievements(
          apiKey: apiKey,
          steamId: steamId,
          appId: remote.appId,
        );
        if (details.achievements.isNotEmpty) {
          final base = remoteGames[remote.appId]!;
          _upsertLocal(
            base.copyWith(
              achievements: details.achievements,
              summaryTotal: details.achievements.length,
              summaryUnlocked: details.achievements
                  .where((a) => a.unlocked)
                  .length,
            ),
            preserveExistingTitle: true,
            preferExistingPlatform: true,
          );
          achievementsUpdated += details.achievements.length;
        }
      } catch (error) {
        warnings.add('${remote.name}: ${describeError(error)}');
      }
    }
    final message =
        'Synced ${owned.length} Steam games ($added new, $updated updated)'
        '${achievementsUpdated > 0 ? ' - $achievementsUpdated achievements refreshed' : ''}';
    final accountPatch = account.copyWith(
      label: account.label.trim().isEmpty ? profile.personaName : account.label,
      handle: profile.personaName,
      profileUrl: account.profileUrl.trim().isEmpty
          ? (profile.profileUrl ??
                'https://steamcommunity.com/profiles/$steamId')
          : account.profileUrl,
    );
    return _SyncOutcome(
      result: SyncResult(
        gamesAdded: added,
        gamesUpdated: updated,
        achievementsUpdated: achievementsUpdated,
        message: message,
        warnings: warnings,
      ),
      accountPatch: accountPatch,
    );
  }

  Future<_SyncOutcome> _syncRetro(
    Account account,
    void Function(String) progress,
  ) async {
    final apiKey = account.credential.trim();
    final username = account.identifier.trim();
    if (apiKey.isEmpty) {
      throw StoreException(
        'RetroAchievements Web API key is missing. Edit the account to add one.',
      );
    }
    if (username.isEmpty) {
      throw StoreException('RetroAchievements username is missing.');
    }
    progress('Checking RetroAchievements profile...');
    final profile = await retro.fetchProfile(
      username: username,
      apiKey: apiKey,
    );
    progress('Fetching RetroAchievements progress...');
    final remoteProgress = await retro.fetchCompletionProgress(
      username: username,
      apiKey: apiKey,
    );
    progress('Importing ${remoteProgress.length} RetroAchievements games...');

    final now = DateTime.now().toUtc();
    var added = 0;
    var updated = 0;
    final remoteGames = <String, Game>{};
    for (final remote in remoteProgress) {
      final completed =
          remote.maxPossible > 0 && remote.numAwarded >= remote.maxPossible;
      final incoming = Game(
        id: 'ra_${remote.gameId}',
        title: remote.title,
        platform: GamePlatform.retroAchievements,
        platformDetail: remote.consoleName,
        status: completed
            ? GameStatus.completed
            : (remote.numAwarded > 0 ? GameStatus.playing : GameStatus.backlog),
        coverUrl: remote.imageBoxArt ?? remote.imageIcon,
        addedAt: now,
        updatedAt: now,
        lastPlayedAt: remote.mostRecentAwardedDate,
        sourceAccountId: account.id,
        sourceGameId: remote.gameId,
        summaryTotal: remote.maxPossible,
        summaryUnlocked: remote.numAwarded,
      );
      remoteGames[remote.gameId] = incoming;
      final existed = _findGameIndex(incoming) >= 0;
      _upsertLocal(
        incoming,
        preserveExistingTitle: true,
        preferExistingPlatform: true,
      );
      if (existed) {
        updated++;
      } else {
        added++;
      }
    }

    final topGames = remoteProgress
        .where(
          (game) => game.numAwarded > 0 || game.mostRecentAwardedDate != null,
        )
        .take(_maxAchievementGamesPerSync)
        .toList();
    var achievementsUpdated = 0;
    final warnings = <String>[];
    for (var i = 0; i < topGames.length; i++) {
      final remote = topGames[i];
      progress('Achievements ${i + 1}/${topGames.length}: ${remote.title}');
      try {
        final detail = await retro.fetchGameProgress(
          username: username,
          apiKey: apiKey,
          gameId: remote.gameId,
        );
        final base = remoteGames[remote.gameId]!;
        _upsertLocal(
          base.copyWith(
            title: detail.title.isEmpty ? base.title : detail.title,
            platformDetail: detail.consoleName.isEmpty
                ? base.platformDetail
                : detail.consoleName,
            coverUrl: base.coverUrl ?? detail.imageBoxArt ?? detail.imageIcon,
            playtimeMinutes: detail.playtimeMinutes,
            achievements: detail.achievements,
            summaryTotal: detail.achievements.length,
            summaryUnlocked: detail.achievements
                .where((a) => a.unlocked)
                .length,
          ),
          preserveExistingTitle: true,
          preferExistingPlatform: true,
        );
        achievementsUpdated += detail.achievements.length;
      } catch (error) {
        warnings.add('${remote.title}: ${describeError(error)}');
      }
    }
    final message =
        'Synced ${remoteProgress.length} RetroAchievements games ($added new, $updated updated)'
        '${achievementsUpdated > 0 ? ' - $achievementsUpdated achievements refreshed' : ''}';
    final accountPatch = account.copyWith(
      label: account.label.trim().isEmpty ? profile.username : account.label,
      handle: profile.username,
      profileUrl: account.profileUrl.trim().isEmpty
          ? 'https://retroachievements.org/user/${profile.username}'
          : account.profileUrl,
    );
    return _SyncOutcome(
      result: SyncResult(
        gamesAdded: added,
        gamesUpdated: updated,
        achievementsUpdated: achievementsUpdated,
        message: message,
        warnings: warnings,
      ),
      accountPatch: accountPatch,
    );
  }

  void _replaceAccount(Account account) {
    final index = _accounts.indexWhere((entry) => entry.id == account.id);
    if (index < 0) return;
    final next = [..._accounts];
    next[index] = account;
    _setAccounts(next);
  }

  // ---------------------------------------------------------------------------
  // Merge helpers
  // ---------------------------------------------------------------------------

  int _findGameIndex(Game incoming) => _findGameIndexIn(_games, incoming);

  int _findGameIndexIn(List<Game> list, Game incoming) {
    final byId = list.indexWhere((game) => game.id == incoming.id);
    if (byId >= 0) return byId;
    if (incoming.sourceGameId != null && incoming.sourceGameId!.isNotEmpty) {
      final bySource = list.indexWhere(
        (game) =>
            game.platform == incoming.platform &&
            game.sourceGameId == incoming.sourceGameId,
      );
      if (bySource >= 0) return bySource;
    }
    final titleKey = normalizeTitleKey(incoming.title);
    if (titleKey.isNotEmpty) {
      return list.indexWhere(
        (game) =>
            game.platform == incoming.platform &&
            normalizeTitleKey(game.title) == titleKey,
      );
    }
    return -1;
  }

  Game _upsertLocal(
    Game incoming, {
    bool preserveExistingTitle = true,
    bool preferExistingPlatform = true,
  }) {
    final index = _findGameIndex(incoming);
    if (index < 0) {
      _setGames([..._games, incoming]);
      return incoming;
    }
    final merged = _mergeGame(
      _games[index],
      incoming,
      preserveExistingTitle: preserveExistingTitle,
      preferExistingPlatform: preferExistingPlatform,
    );
    final next = [..._games];
    next[index] = merged;
    _setGames(next);
    return merged;
  }

  Game _mergeGame(
    Game existing,
    Game incoming, {
    bool preserveExistingTitle = true,
    bool preferExistingPlatform = true,
    bool allowCoverReplacement = false,
    bool syncStatusFromIncoming = false,
  }) {
    final achievements = _mergeAchievements(
      existing.achievements,
      incoming.achievements,
    );
    final hasAchievements = achievements.isNotEmpty;
    final summaryTotal = hasAchievements
        ? achievements.length
        : math.max(existing.summaryTotal, incoming.summaryTotal);
    final summaryUnlocked = hasAchievements
        ? achievements.where((achievement) => achievement.unlocked).length
        : math.max(existing.summaryUnlocked, incoming.summaryUnlocked);
    final isNowPerfect =
        hasAchievements && achievements.every((achievement) => achievement.unlocked);
    var status = existing.status;
    var statusUpdatedAt = existing.statusUpdatedAt;
    if (syncStatusFromIncoming) {
      final localStatusAt = existing.statusUpdatedAt;
      final remoteStatusAt = incoming.statusUpdatedAt ?? incoming.updatedAt;
      final localStatusIsNewer =
          localStatusAt != null && localStatusAt.isAfter(remoteStatusAt);
      if (!localStatusIsNewer) {
        if (incoming.status == GameStatus.completed) {
          status = GameStatus.completed;
          statusUpdatedAt = _latestDate(statusUpdatedAt, remoteStatusAt);
        } else if (existing.status == GameStatus.completed &&
            !incoming.isPerfect &&
            !isNowPerfect) {
          status = incoming.status;
          statusUpdatedAt = _latestDate(statusUpdatedAt, remoteStatusAt);
        } else if (existing.status == GameStatus.backlog &&
            incoming.status == GameStatus.playing) {
          status = GameStatus.playing;
        }
      }
    }
    if (isNowPerfect &&
        status != GameStatus.completed &&
        status != GameStatus.dropped &&
        status != GameStatus.onHold) {
      status = GameStatus.completed;
    }
    final localNotesAt = existing.notesUpdatedAt;
    final remoteNotesAt = incoming.notesUpdatedAt;
    final useIncomingNotes =
        existing.notes.isEmpty ||
        (incoming.notes.isNotEmpty &&
            remoteNotesAt != null &&
            (localNotesAt == null || remoteNotesAt.isAfter(localNotesAt)));
    final mergedNotes = useIncomingNotes ? incoming.notes : existing.notes;
    final mergedNotesAt = _latestDate(localNotesAt, remoteNotesAt);
    final latestPlayed = _latestDate(
      existing.lastPlayedAt,
      incoming.lastPlayedAt,
    );
    final latestUpdated =
        _latestDate(existing.updatedAt, incoming.updatedAt) ??
        DateTime.now().toUtc();
    final useExistingTitle =
        preserveExistingTitle && existing.title.trim().isNotEmpty;
    return existing.copyWith(
      title: useExistingTitle ? existing.title : incoming.title,
      platform:
          preferExistingPlatform && existing.platform != GamePlatform.other
          ? existing.platform
          : incoming.platform,
      platformDetail: existing.platformDetail.isNotEmpty
          ? existing.platformDetail
          : incoming.platformDetail,
      status: status,
      statusUpdatedAt: statusUpdatedAt,
      coverUrl: _preferCoverUrl(
        existing.coverUrl,
        incoming.coverUrl,
        existingUpdatedAt: existing.updatedAt,
        incomingUpdatedAt: incoming.updatedAt,
        allowTimestampReplacement: allowCoverReplacement,
      ),
      playtimeMinutes: math.max(
        existing.playtimeMinutes,
        incoming.playtimeMinutes,
      ),
      rating: existing.rating ?? incoming.rating,
      notes: mergedNotes,
      notesUpdatedAt: mergedNotesAt,
      tags: {...existing.tags, ...incoming.tags}.toList(),
      updatedAt: latestUpdated,
      lastPlayedAt: latestPlayed,
      sourceAccountId: existing.sourceAccountId ?? incoming.sourceAccountId,
      sourceGameId: existing.sourceGameId ?? incoming.sourceGameId,
      developer: existing.developer.isNotEmpty
          ? existing.developer
          : incoming.developer,
      achievements: achievements,
      summaryTotal: summaryTotal,
      summaryUnlocked: summaryUnlocked,
    );
  }

  List<Achievement> _mergeAchievements(
    List<Achievement> existing,
    List<Achievement> incoming,
  ) {
    if (existing.isEmpty && incoming.isEmpty) return const [];
    final map = <String, Achievement>{};
    final order = <String>[];
    final seen = <String>{};
    for (final achievement in existing) {
      final id = achievement.id.trim();
      if (id.isEmpty || !seen.add(id)) continue;
      map[id] = achievement;
      order.add(id);
    }
    for (final achievement in incoming) {
      final id = achievement.id.trim();
      if (id.isEmpty) continue;
      final previous = map[id];
      if (previous == null) {
        if (!seen.add(id)) continue;
        map[id] = achievement;
        order.add(id);
        continue;
      }
      final unlocked = previous.unlocked || achievement.unlocked;
      final unlockedAt = previous.unlocked
          ? (previous.unlockedAt ?? achievement.unlockedAt)
          : (achievement.unlocked ? achievement.unlockedAt : null);
      map[id] = achievement.copyWith(
        id: previous.id,
        name: achievement.name.isNotEmpty ? achievement.name : previous.name,
        description: achievement.description.isNotEmpty
            ? achievement.description
            : previous.description,
        unlocked: unlocked,
        unlockedAt: unlockedAt,
        rarityPercent: achievement.rarityPercent ?? previous.rarityPercent,
        iconUrl: achievement.iconUrl ?? previous.iconUrl,
        points: achievement.points ?? previous.points,
        hidden: achievement.hidden,
      );
    }
    return order.map((id) => map[id]!).toList();
  }

  String? _preferCoverUrl(
    String? existing,
    String? incoming, {
    required DateTime existingUpdatedAt,
    required DateTime incomingUpdatedAt,
    bool allowTimestampReplacement = false,
  }) {
    final existingTrim = existing?.trim() ?? '';
    final incomingTrim = incoming?.trim() ?? '';
    if (incomingTrim.isEmpty) return existingTrim.isEmpty ? null : existingTrim;
    if (existingTrim.isEmpty) return incomingTrim;
    bool isSteamHeader(String url) {
      final lower = url.toLowerCase();
      return lower.contains('steamstatic.com') &&
          (lower.contains('/header.jpg') || lower.contains('/header_2x.jpg'));
    }
    bool isEmbeddedOrLocal(String url) =>
        url.startsWith('data:image/') ||
        url.startsWith(MediaCacheService.schemePrefix);
    if (isEmbeddedOrLocal(incomingTrim) && !isEmbeddedOrLocal(existingTrim)) {
      return incomingTrim;
    }
    if (allowTimestampReplacement &&
        isEmbeddedOrLocal(incomingTrim) &&
        !existingUpdatedAt.isAfter(incomingUpdatedAt)) {
      return incomingTrim;
    }
    if (isSteamHeader(existingTrim) && !isSteamHeader(incomingTrim)) {
      return incomingTrim;
    }
    if (allowTimestampReplacement &&
        incomingUpdatedAt.isAfter(existingUpdatedAt)) {
      return incomingTrim;
    }
    return existingTrim;
  }

  DateTime? _latestDate(DateTime? a, DateTime? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  // ---------------------------------------------------------------------------
  // Snapshots & Google Drive
  // ---------------------------------------------------------------------------

  String exportSnapshotJson() =>
      snapshotCodec.encode(games: _games, accounts: _accounts);

  /// Exports a portable JSON snapshot, re-inlining any `novium-media://` disk
  /// references back into `data:image/...` URIs so the file works on another
  /// device or desktop Novium.
  Future<String> exportSnapshotJsonAsync() async {
    if (!mediaCache.isSupported) {
      return exportSnapshotJson();
    }
    final portableGames = <Game>[];
    for (final game in _games) {
      var cover = game.coverUrl;
      if (cover != null && cover.startsWith(MediaCacheService.schemePrefix)) {
        cover = await mediaCache.inlineMediaRef(cover) ?? cover;
      }
      var anyAchChanged = false;
      final portableAchs = <Achievement>[];
      for (final ach in game.achievements) {
        final icon = ach.iconUrl;
        if (icon != null && icon.startsWith(MediaCacheService.schemePrefix)) {
          final inlined = await mediaCache.inlineMediaRef(icon);
          if (inlined != null && inlined != icon) {
            portableAchs.add(ach.copyWith(iconUrl: inlined));
            anyAchChanged = true;
            continue;
          }
        }
        portableAchs.add(ach);
      }
      portableGames.add(
        (cover != game.coverUrl || anyAchChanged)
            ? game.copyWith(coverUrl: cover, achievements: portableAchs)
            : game,
      );
    }
    return snapshotCodec.encode(games: portableGames, accounts: _accounts);
  }

  Future<ImportSummary> importSnapshotJson(
    String raw, {
    bool merge = true,
  }) async {
    final decoded = snapshotCodec.decode(raw);
    if (!merge) {
      if (decoded.games.isEmpty) {
        throw SnapshotFormatException(
          'The snapshot contains no games to restore.',
        );
      }
      if (decoded.warnings.isNotEmpty) {
        throw SnapshotFormatException(
          'The snapshot contains ${decoded.warnings.length} invalid entr${decoded.warnings.length == 1 ? 'y' : 'ies'}. Use merge instead or fix the snapshot before replacing local data.',
        );
      }
    }
    var gamesAdded = 0;
    var gamesUpdated = 0;
    var accountsAdded = 0;
    var accountsUpdated = 0;

    // Merge accounts first so we can remap incoming sourceAccountId links when
    // an incoming account matches an existing local account by (provider, identifier).
    // Snapshot-embedded credentials are never accepted so restores cannot drop
    // locally stored API keys.
    final accountIdRemap = <String, String>{};
    for (final incoming in decoded.accounts) {
      final index = _accounts.indexWhere((account) {
        if (account.id == incoming.id) return true;
        return account.provider == incoming.provider &&
            incoming.identifier.isNotEmpty &&
            account.identifier == incoming.identifier;
      });
      if (index < 0) {
        _setAccounts([..._accounts, incoming.copyWith(credential: '')]);
        accountsAdded++;
      } else {
        final existing = _accounts[index];
        if (incoming.id != existing.id) {
          accountIdRemap[incoming.id] = existing.id;
        }
        final next = [..._accounts];
        next[index] = existing.copyWith(
          label: existing.label.isNotEmpty ? existing.label : incoming.label,
          handle: incoming.handle.isNotEmpty
              ? incoming.handle
              : existing.handle,
          externalId: existing.externalId.isNotEmpty
              ? existing.externalId
              : incoming.externalId,
          credential: existing.credential,
          profileUrl: existing.profileUrl.isNotEmpty
              ? existing.profileUrl
              : incoming.profileUrl,
          note: existing.note.isNotEmpty ? existing.note : incoming.note,
          lastSyncedAt: _latestDate(
            existing.lastSyncedAt,
            incoming.lastSyncedAt,
          ),
          lastSyncMessage: incoming.lastSyncMessage.isNotEmpty
              ? incoming.lastSyncMessage
              : existing.lastSyncMessage,
        );
        _setAccounts(next);
        accountsUpdated++;
      }
    }

    Game remapGameAccount(Game game) {
      final sourceId = game.sourceAccountId;
      if (sourceId == null) return game;
      final mapped = accountIdRemap[sourceId];
      if (mapped == null || mapped == sourceId) return game;
      return game.copyWith(sourceAccountId: mapped);
    }

    final remappedGames = await _externalizeGamesMedia(
      decoded.games.map(remapGameAccount).toList(),
    );
    if (!merge) {
      _setGames(remappedGames);
      gamesAdded = remappedGames.length;
    } else {
      final workingGames = [..._games];
      if (decoded.blacklistedGameIds.isNotEmpty) {
        final blacklisted = decoded.blacklistedGameIds
            .map((id) => id.trim().toLowerCase())
            .where((id) => id.isNotEmpty)
            .toSet();
        workingGames.removeWhere(
          (game) => blacklisted.contains(game.id.trim().toLowerCase()),
        );
      }
      final blacklistedSet = decoded.blacklistedGameIds
          .map((id) => id.trim().toLowerCase())
          .where((id) => id.isNotEmpty)
          .toSet();
      for (final incoming in remappedGames) {
        if (blacklistedSet.contains(incoming.id.trim().toLowerCase())) {
          continue;
        }
        final index = _findGameIndexIn(workingGames, incoming);
        if (index < 0) {
          workingGames.add(incoming);
          gamesAdded++;
        } else {
          workingGames[index] = _mergeGame(
            workingGames[index],
            incoming,
            preserveExistingTitle: false,
            preferExistingPlatform: false,
            allowCoverReplacement: true,
            syncStatusFromIncoming: true,
          );
          gamesUpdated++;
        }
      }
      if (decoded.finishedGameIds.isNotEmpty) {
        final finishedSet = decoded.finishedGameIds
            .map((id) => id.trim().toLowerCase())
            .where((id) => id.isNotEmpty)
            .toSet();
        for (var i = 0; i < workingGames.length; i++) {
          final game = workingGames[i];
          if (finishedSet.contains(game.id.trim().toLowerCase()) &&
              game.status != GameStatus.completed &&
              game.statusUpdatedAt == null) {
            workingGames[i] = game.copyWith(status: GameStatus.completed);
          }
        }
      }
      _setGames(workingGames);
    }
    notifyListeners();
    await _saveGames(immediate: true);
    await _saveAccounts();
    return ImportSummary(
      gamesAdded: gamesAdded,
      gamesUpdated: gamesUpdated,
      accountsAdded: accountsAdded,
      accountsUpdated: accountsUpdated,
      warnings: decoded.warnings,
    );
  }

  Future<void> updateSettings(AppSettings settings) async {
    _settings = settings;
    notifyListeners();
    await _saveSettings();
  }

  Future<DriveAccountInfo> connectDrive() async {
    if (!isDriveConfigured) {
      throw DriveNotConfiguredException(
        'Google Drive sign-in is not configured in this build yet.',
      );
    }
    final info = await drive.signIn(
      clientId: _settings.driveClientId,
      serverClientId: _settings.driveServerClientId,
    );
    _driveNeedsReconnect = false;
    _consecutiveSilentPullFailures = 0;
    _settings = _settings.copyWith(
      driveEmail: info.email,
      lastDriveSyncMessage: 'Connected ${info.email}',
    );
    notifyListeners();
    await _saveSettings();
    await _restoreSnapshotAfterConnect(info);
    return info;
  }

  Future<void> _restoreSnapshotAfterConnect(DriveAccountInfo info) async {
    try {
      final remote = await drive.downloadSnapshot(
        clientId: _settings.driveClientId,
        serverClientId: _settings.driveServerClientId,
        interactive: false,
      );
      if (remote == null) {
        _settings = _settings.copyWith(
          lastDriveSyncMessage:
              'Connected ${info.email} · Waiting for the first desktop sync',
        );
        notifyListeners();
        await _saveSettings();
        return;
      }
      final before = _libraryFingerprint();
      final summary = await importSnapshotJson(remote.json, merge: true);
      final fingerprint = _remoteSnapshotFingerprint(remote);
      _lastAppliedRemoteFingerprint = fingerprint;
      final changed = before != _libraryFingerprint();
      _settings = _settings.copyWith(
        lastDriveSyncAt: (remote.modifiedTime ?? DateTime.now()).toUtc(),
        lastDriveSyncMessage:
            'Connected ${info.email} · ${_describeDriveRestore(summary, changed: changed)}',
        lastDriveRemoteFingerprint: fingerprint,
      );
      notifyListeners();
      await _saveSettings();
    } catch (error) {
      _settings = _settings.copyWith(
        lastDriveSyncMessage:
            'Connected ${info.email} · Could not read Google Drive snapshot yet: ${describeError(error)}',
      );
      notifyListeners();
      await _saveSettings();
    }
  }

  Duration _currentSilentPullCooldown() {
    if (_consecutiveSilentPullFailures <= 0) return _silentPullCooldown;
    const backoffMinutes = [5, 15, 30, 60];
    final idx = (_consecutiveSilentPullFailures - 1).clamp(
      0,
      backoffMinutes.length - 1,
    );
    return Duration(minutes: backoffMinutes[idx]);
  }

  /// Silently merges the latest desktop snapshot from Google Drive.
  ///
  /// Called when the app opens or returns to the foreground while Google Drive
  /// is connected. Throttled with exponential backoff on failures; surfaces a
  /// non-intrusive reconnect indicator when auth expires (HTTP 401).
  Future<void> syncFromDriveSilently({bool force = false}) async {
    if (_driveSyncInFlight) return;
    if (!driveConnected || !isDriveConfigured) return;
    if (!force &&
        _lastSilentPullAt != null &&
        DateTime.now().difference(_lastSilentPullAt!) <
            _currentSilentPullCooldown()) {
      return;
    }
    _driveSyncInFlight = true;
    try {
      final remote = await drive.downloadSnapshot(
        clientId: _settings.driveClientId,
        serverClientId: _settings.driveServerClientId,
        interactive: false,
      );
      _lastSilentPullAt = DateTime.now();
      _consecutiveSilentPullFailures = 0;
      if (_driveNeedsReconnect) {
        _driveNeedsReconnect = false;
        notifyListeners();
      }
      if (remote == null) return;
      final fingerprint = _remoteSnapshotFingerprint(remote);
      if (fingerprint == _lastAppliedRemoteFingerprint) return;
      final before = _libraryFingerprint();
      final summary = await importSnapshotJson(remote.json, merge: true);
      _lastAppliedRemoteFingerprint = fingerprint;
      final changed = before != _libraryFingerprint();
      if (!changed) {
        if (_settings.lastDriveRemoteFingerprint != fingerprint) {
          _settings = _settings.copyWith(
            lastDriveRemoteFingerprint: fingerprint,
          );
          await _saveSettings();
        }
        return;
      }
      _settings = _settings.copyWith(
        lastDriveSyncAt: (remote.modifiedTime ?? DateTime.now()).toUtc(),
        lastDriveSyncMessage: _describeDriveRestore(summary, changed: true),
        lastDriveRemoteFingerprint: fingerprint,
      );
      notifyListeners();
      await _saveSettings();
    } on DriveSyncException catch (error) {
      _lastSilentPullAt = DateTime.now();
      _consecutiveSilentPullFailures++;
      if (error.statusCode == 401) {
        _driveNeedsReconnect = true;
        _settings = _settings.copyWith(
          lastDriveSyncMessage:
              'Google Drive session expired · Reconnect to resume sync',
        );
        notifyListeners();
        await _saveSettings();
      }
    } catch (_) {
      _lastSilentPullAt = DateTime.now();
      _consecutiveSilentPullFailures++;
    } finally {
      _driveSyncInFlight = false;
    }
  }

  /// Manual pull-to-refresh that surfaces errors instead of swallowing them.
  Future<String> refreshFromDrive() async {
    if (!driveConnected) {
      throw DriveSyncException('Connect Google Drive before refreshing.');
    }
    if (!isDriveConfigured) {
      throw DriveNotConfiguredException(
        'Google Drive sign-in is not configured in this build yet.',
      );
    }
    if (_driveSyncInFlight) {
      return 'Google Drive sync is already running.';
    }
    _driveSyncInFlight = true;
    try {
      final remote = await drive.downloadSnapshot(
        clientId: _settings.driveClientId,
        serverClientId: _settings.driveServerClientId,
        interactive: true,
      );
      _lastSilentPullAt = DateTime.now();
      _consecutiveSilentPullFailures = 0;
      _driveNeedsReconnect = false;
      if (remote == null) {
        const message = 'No Novium snapshot found in Google Drive yet.';
        _settings = _settings.copyWith(lastDriveSyncMessage: message);
        notifyListeners();
        await _saveSettings();
        return message;
      }
      final fingerprint = _remoteSnapshotFingerprint(remote);
      if (fingerprint == _lastAppliedRemoteFingerprint) {
        const message = 'Library is already up to date with Google Drive';
        _settings = _settings.copyWith(lastDriveSyncMessage: message);
        notifyListeners();
        await _saveSettings();
        return message;
      }
      final before = _libraryFingerprint();
      final summary = await importSnapshotJson(remote.json, merge: true);
      _lastAppliedRemoteFingerprint = fingerprint;
      final changed = before != _libraryFingerprint();
      final message = _describeDriveRestore(summary, changed: changed);
      _settings = _settings.copyWith(
        lastDriveSyncAt: (remote.modifiedTime ?? DateTime.now()).toUtc(),
        lastDriveSyncMessage: message,
        lastDriveRemoteFingerprint: fingerprint,
      );
      notifyListeners();
      await _saveSettings();
      return message;
    } finally {
      _driveSyncInFlight = false;
    }
  }

  String _remoteSnapshotFingerprint(DriveRemoteSnapshot remote) {
    final modified = remote.modifiedTime?.toUtc().millisecondsSinceEpoch ?? 0;
    final digest = sha256.convert(utf8.encode(remote.json)).toString();
    return '${remote.fileId}|$modified|${remote.json.length}|$digest';
  }

  String _libraryFingerprint() {
    final buf = StringBuffer('g:${_games.length}|a:${_accounts.length}');
    for (final game in _games) {
      final iconCount = game.achievements
          .where((a) => a.iconUrl != null && a.iconUrl!.isNotEmpty)
          .length;
      final rarityCount = game.achievements
          .where((a) => a.rarityPercent != null)
          .length;
      buf
        ..write('|')
        ..write(game.id)
        ..write(':')
        ..write(game.title)
        ..write(':')
        ..write(game.platform.name)
        ..write(':')
        ..write(game.status.name)
        ..write(':')
        ..write(game.playtimeMinutes)
        ..write(':')
        ..write(game.unlockedAchievements)
        ..write('/')
        ..write(game.totalAchievements)
        ..write(':i')
        ..write(iconCount)
        ..write(':r')
        ..write(rarityCount)
        ..write(':c')
        ..write(game.coverUrl?.length ?? 0)
        ..write(':d')
        ..write(game.developer)
        ..write(':')
        ..write(game.updatedAt.millisecondsSinceEpoch);
    }
    for (final account in _accounts) {
      buf
        ..write('|acc:')
        ..write(account.id)
        ..write(':')
        ..write(account.handle)
        ..write(':')
        ..write(account.lastSyncedAt?.millisecondsSinceEpoch ?? 0);
    }
    return buf.toString();
  }

  String _describeDriveRestore(ImportSummary summary, {required bool changed}) {
    if (!changed) return 'Library is up to date with Google Drive';
    final added = summary.gamesAdded;
    if (added > 0) {
      return 'Restored $added game${added == 1 ? '' : 's'} from Google Drive';
    }
    return 'Synced updates from Google Drive';
  }

  Future<void> disconnectDrive() async {
    _autoPushTimer?.cancel();
    await drive.disconnect();
    _lastAppliedRemoteFingerprint = null;
    _lastSilentPullAt = null;
    _driveNeedsReconnect = false;
    _consecutiveSilentPullFailures = 0;
    _settings = _settings.copyWith(
      driveEmail: null,
      lastDriveSyncMessage: 'Disconnected from Google Drive',
      lastDriveRemoteFingerprint: '',
    );
    notifyListeners();
    await _saveSettings();
  }

  Future<String> pushToDrive({bool interactive = true}) async {
    if (!driveConnected) {
      throw DriveSyncException('Connect Google Drive before backing up.');
    }
    if (_driveSyncInFlight) {
      throw DriveSyncException('Google Drive sync is already in progress.');
    }
    _driveSyncInFlight = true;
    try {
      var mergedRemote = false;
      final meta = await drive.fetchRemoteMetadata(
        clientId: _settings.driveClientId,
        serverClientId: _settings.driveServerClientId,
        interactive: interactive,
      );
      if (meta != null) {
        final storedFp = _lastAppliedRemoteFingerprint;
        final metaPrefix =
            '${meta.fileId}|${meta.modifiedTime?.toUtc().millisecondsSinceEpoch ?? 0}|';
        final alreadyApplied =
            storedFp != null && storedFp.startsWith(metaPrefix);
        if (!alreadyApplied) {
          // Any failure while downloading or merging the remote snapshot aborts
          // the push so we never overwrite newer remote data with local state.
          final remote = await drive.downloadSnapshot(
            clientId: _settings.driveClientId,
            serverClientId: _settings.driveServerClientId,
            interactive: false,
          );
          if (remote != null) {
            final remoteFp = _remoteSnapshotFingerprint(remote);
            if (remoteFp != _lastAppliedRemoteFingerprint) {
              final before = _libraryFingerprint();
              await importSnapshotJson(remote.json, merge: true);
              _lastAppliedRemoteFingerprint = remoteFp;
              mergedRemote = before != _libraryFingerprint();
            } else {
              _lastAppliedRemoteFingerprint = remoteFp;
            }
          }
        }
      }
      // Re-check metadata right before overwriting to catch concurrent uploads
      // from another device between our merge and our write.
      final verifyMeta = await drive.fetchRemoteMetadata(
        clientId: _settings.driveClientId,
        serverClientId: _settings.driveServerClientId,
        interactive: false,
      );
      if (!_sameDriveMetadata(meta, verifyMeta)) {
        throw DriveSyncException(
          'Google Drive changed while syncing. Tap backup again to merge the latest snapshot.',
        );
      }
      final json = exportSnapshotJson();
      final upload = await drive.uploadSnapshot(
        json,
        clientId: _settings.driveClientId,
        serverClientId: _settings.driveServerClientId,
        interactive: interactive,
      );
      final now = (upload.modifiedTime ?? DateTime.now()).toUtc();
      final uploadedFingerprint = _remoteSnapshotFingerprint(
        DriveRemoteSnapshot(
          json: json,
          fileId: upload.fileId,
          modifiedTime: upload.modifiedTime ?? now,
        ),
      );
      _lastAppliedRemoteFingerprint = uploadedFingerprint;
      _driveNeedsReconnect = false;
      _consecutiveSilentPullFailures = 0;
      final syncMsg = mergedRemote
          ? 'Merged updates and backed up ${_games.length} games to Google Drive'
          : 'Backed up ${_games.length} games to Google Drive';
      _settings = _settings.copyWith(
        lastDriveSyncAt: now,
        lastDriveSyncMessage: syncMsg,
        lastDriveRemoteFingerprint: uploadedFingerprint,
      );
      notifyListeners();
      await _saveSettings();
      return '$syncMsg.';
    } finally {
      _driveSyncInFlight = false;
    }
  }

  bool _sameDriveMetadata(DriveFileMetadata? a, DriveFileMetadata? b) {
    if (a == null || b == null) return a == b;
    if (a.fileId != b.fileId) return false;
    if (a.size != b.size) return false;
    final aMillis = a.modifiedTime?.toUtc().millisecondsSinceEpoch;
    final bMillis = b.modifiedTime?.toUtc().millisecondsSinceEpoch;
    return aMillis == bMillis;
  }

  Future<ImportSummary> pullFromDrive({bool merge = true}) async {
    if (!driveConnected) {
      throw DriveSyncException('Connect Google Drive before restoring.');
    }
    if (_driveSyncInFlight) {
      throw DriveSyncException('Google Drive sync is already in progress.');
    }
    _driveSyncInFlight = true;
    try {
      final remote = await drive.downloadSnapshot(
        clientId: _settings.driveClientId,
        serverClientId: _settings.driveServerClientId,
        interactive: true,
      );
      if (remote == null) {
        throw DriveSyncException(
          'No Novium sync snapshot was found in Google Drive yet. Back up from a device first.',
        );
      }
      final summary = await importSnapshotJson(remote.json, merge: merge);
      final fingerprint = _remoteSnapshotFingerprint(remote);
      _lastAppliedRemoteFingerprint = fingerprint;
      _driveNeedsReconnect = false;
      _consecutiveSilentPullFailures = 0;
      final now = (remote.modifiedTime ?? DateTime.now()).toUtc();
      _settings = _settings.copyWith(
        lastDriveSyncAt: now,
        lastDriveSyncMessage: 'Restored snapshot from Google Drive',
        lastDriveRemoteFingerprint: fingerprint,
      );
      notifyListeners();
      await _saveSettings();
      return summary;
    } finally {
      _driveSyncInFlight = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Demo data / reset
  // ---------------------------------------------------------------------------

  int get demoGamesCount =>
      _games.where((game) => game.id.startsWith('demo_')).length;

  bool get hasDemoGames => _games.any((game) => game.id.startsWith('demo_'));

  Future<void> loadDemoData() async {
    final now = DateTime.now().toUtc();
    final demo = _buildDemoGames(now);
    final next = [..._games];
    for (final game in demo) {
      final index = next.indexWhere((entry) => entry.id == game.id);
      if (index < 0) {
        next.add(game);
      } else {
        next[index] = game;
      }
    }
    _setGames(next);
    notifyListeners();
    await _saveGames();
  }

  /// Removes only bundled `demo_*` sample games, keeping all synced/manual games
  /// untouched. Returns the number of demo games removed.
  Future<int> removeDemoData() async {
    final before = _games.length;
    final remaining = _games
        .where((game) => !game.id.startsWith('demo_'))
        .toList();
    final removed = before - remaining.length;
    if (removed == 0) return 0;
    _setGames(remaining);
    notifyListeners();
    await _saveGames();
    if (mediaCache.isSupported) {
      unawaited(mediaCache.pruneUnreferencedMedia(_activeMediaRefs()));
    }
    return removed;
  }

  Future<void> clearLibrary() async {
    _autoPushTimer?.cancel();
    for (final account in _accounts) {
      await secretStore.deleteSecret('$_credPrefix${account.id}');
    }
    _setGames([]);
    _setAccounts([]);
    _syncAllMessage = '';
    // Keep _lastAppliedRemoteFingerprint when Drive is connected so the next
    // silent resume pull does not immediately undo Clear Library. Manual
    // Restore still lets the user pull the remote snapshot anytime.
    if (!driveConnected) {
      _lastAppliedRemoteFingerprint = null;
      _lastSilentPullAt = null;
      if (_settings.lastDriveRemoteFingerprint.isNotEmpty) {
        _settings = _settings.copyWith(lastDriveRemoteFingerprint: '');
      }
    }
    notifyListeners();
    await _saveGames(immediate: true);
    await _saveAccounts();
    await _saveSettings();
    if (mediaCache.isSupported) {
      await mediaCache.clearAllCache();
    }
  }

  List<Game> _buildDemoGames(DateTime now) {
    Achievement ach(
      String id,
      String name,
      String description,
      bool unlocked,
      int daysAgo,
      double rarity, {
      int points = 10,
      int? hoursAgo,
    }) {
      return Achievement(
        id: id,
        name: name,
        description: description,
        unlocked: unlocked,
        unlockedAt: unlocked
            ? now.subtract(Duration(days: daysAgo, hours: hoursAgo ?? 0))
            : null,
        rarityPercent: rarity,
        points: points,
      );
    }

    return [
      Game(
        id: 'demo_hades',
        title: 'Hades',
        platform: GamePlatform.steam,
        status: GameStatus.playing,
        playtimeMinutes: 1420,
        rating: 4.5,
        tags: const ['Roguelike', 'Action'],
        notes: 'Chasing the epilogue and the last few duo boons.',
        addedAt: now.subtract(const Duration(days: 24)),
        updatedAt: now.subtract(const Duration(hours: 6)),
        lastPlayedAt: now.subtract(const Duration(hours: 6)),
        sourceGameId: '1145360',
        developer: 'Supergiant Games',
        achievements: [
          ach(
            'hades_escape',
            'Escaped the Underworld',
            'Clear an escape attempt.',
            true,
            18,
            64.2,
          ),
          ach(
            'hades_fury',
            'Fury of the Styx',
            'Clear an escape attempt with the Adamant Rail.',
            true,
            12,
            31.5,
          ),
          ach(
            'hades_boons',
            'Blessed by Olympus',
            'Have six boons from different gods.',
            true,
            8,
            22.4,
          ),
          ach(
            'hades_pact',
            'Hardened by the Pact',
            'Complete a run with the Pact of Punishment.',
            true,
            5,
            18.1,
          ),
          ach(
            'hades_heat',
            'Tempered by Heat',
            'Clear a run at 16 Heat.',
            true,
            2,
            9.8,
          ),
          ach(
            'hades_friends',
            'Friends in Low Places',
            'Max out a Keepsake.',
            true,
            1,
            41.0,
          ),
          ach(
            'hades_epilogue',
            'The Family Reunion',
            'Finish the epilogue.',
            false,
            0,
            24.7,
          ),
          ach(
            'hades_duo',
            'Duo Dream',
            'Unlock every Duo Boon.',
            false,
            0,
            12.3,
          ),
          ach(
            'hades_skelly',
            'Skelly\u2019s Fan',
            'Complete every Skelly punishment.',
            false,
            0,
            19.9,
          ),
          ach(
            'hades_32',
            'Unseen One',
            'Clear a run at 32 Heat.',
            false,
            0,
            2.1,
          ),
        ],
      ),
      Game(
        id: 'demo_hollow_knight',
        title: 'Hollow Knight',
        platform: GamePlatform.steam,
        status: GameStatus.completed,
        playtimeMinutes: 2850,
        rating: 5,
        tags: const ['Metroidvania', 'Indie'],
        notes: 'All bindings done. Pure Vessel still haunts me.',
        addedAt: now.subtract(const Duration(days: 88)),
        updatedAt: now.subtract(const Duration(days: 3)),
        lastPlayedAt: now.subtract(const Duration(days: 3)),
        sourceGameId: '367520',
        developer: 'Team Cherry',
        achievements: [
          ach(
            'hk_hollow',
            'The Hollow Knight',
            'Defeat the Hollow Knight.',
            true,
            80,
            82.0,
          ),
          ach(
            'hk_radiance',
            'Dream No More',
            'Defeat the Radiance.',
            true,
            64,
            54.6,
          ),
          ach(
            'hk_nkg',
            'Nightmare King',
            'Defeat Nightmare King Grimm.',
            true,
            40,
            34.2,
          ),
          ach(
            'hk_pantheon',
            'Pantheon of Hallownest',
            'Complete the final Pantheon.',
            true,
            20,
            8.4,
          ),
          ach(
            'hk_embrace',
            'Embrace the Void',
            'Ascend the Pantheon of Hallownest.',
            true,
            14,
            4.7,
          ),
          ach(
            'hk_steel',
            'Steel Soul',
            'Finish the game in Steel Soul mode.',
            true,
            10,
            6.2,
          ),
          ach(
            'hk_delicate',
            'Delicate Flower',
            'Deliver the Delicate Flower to the grave.',
            true,
            7,
            11.9,
          ),
          ach(
            'hk_speedrun',
            'Speed Completion',
            'Finish the game in under 10 hours.',
            true,
            5,
            15.4,
          ),
          ach(
            'hk_hunter',
            'Hunter\u2019s Mark',
            'Complete the Hunter\u2019s Journal.',
            true,
            4,
            10.1,
          ),
          ach(
            'hk_ascension',
            'Ascended',
            'Complete every Pantheon with all bindings.',
            false,
            0,
            1.9,
          ),
        ],
      ),
      Game(
        id: 'demo_elden_ring',
        title: 'Elden Ring',
        platform: GamePlatform.playStation,
        status: GameStatus.playing,
        playtimeMinutes: 6110,
        rating: 4.8,
        tags: const ['Soulslike', 'Open world'],
        notes: 'Shadow of the Erdtree run with a strength/faith build.',
        addedAt: now.subtract(const Duration(days: 62)),
        updatedAt: now.subtract(const Duration(days: 1)),
        lastPlayedAt: now.subtract(const Duration(days: 1)),
        sourceGameId: 'CUSA18723',
        developer: 'FromSoftware',
        achievements: [
          ach(
            'er_ring',
            'Elden Ring',
            'Obtain the Elden Ring.',
            true,
            30,
            46.3,
            points: 50,
          ),
          ach(
            'er_shardbearer',
            'Shardbearer Radahn',
            'Defeat Starscourge Radahn.',
            true,
            26,
            52.1,
            points: 30,
          ),
          ach(
            'er_fire_giant',
            'Fire Giant',
            'Defeat the Fire Giant.',
            true,
            18,
            43.8,
            points: 30,
          ),
          ach(
            'er_godslain',
            'Godslain',
            'Defeat a demigod.',
            true,
            25,
            67.4,
            points: 20,
          ),
          ach(
            'er_maliketh',
            'Black Blade',
            'Defeat Maliketh.',
            true,
            12,
            38.9,
            points: 30,
          ),
          ach(
            'er_rennala',
            'Magic of the Full Moon',
            'Defeat Rennala.',
            true,
            28,
            60.2,
            points: 20,
          ),
          ach(
            'er_mohg',
            'Lord of Blood',
            'Defeat Mohg, Lord of Blood.',
            false,
            0,
            31.7,
            points: 30,
          ),
          ach(
            'er_malenia',
            'Blade of Miquella',
            'Defeat Malenia.',
            false,
            0,
            39.4,
            points: 50,
          ),
          ach(
            'er_platinum',
            'Elden Lord',
            'Earn every trophy.',
            false,
            0,
            7.2,
            points: 90,
          ),
        ],
      ),
      Game(
        id: 'demo_celeste',
        title: 'Celeste',
        platform: GamePlatform.xbox,
        status: GameStatus.completed,
        playtimeMinutes: 980,
        rating: 4.6,
        tags: const ['Platformer', 'Precision'],
        notes: 'All strawberries collected. Farewell was worth it.',
        addedAt: now.subtract(const Duration(days: 45)),
        updatedAt: now.subtract(const Duration(days: 9)),
        lastPlayedAt: now.subtract(const Duration(days: 9)),
        sourceGameId: '1052996198',
        developer: 'Maddy Makes Games',
        achievements: [
          ach(
            'cel_summit',
            'Summit',
            'Reach the summit of Celeste Mountain.',
            true,
            44,
            61.2,
          ),
          ach(
            'cel_berries',
            'Strawberry Cavalier',
            'Collect all strawberries.',
            true,
            25,
            18.7,
          ),
          ach(
            'cel_b_sides',
            'B-Sides',
            'Complete every B-Side.',
            true,
            16,
            25.5,
          ),
          ach(
            'cel_c_sides',
            'C-Sides',
            'Complete every C-Side.',
            true,
            11,
            12.8,
          ),
          ach(
            'cel_farewell',
            'Farewell',
            'Complete the Farewell chapter.',
            true,
            9,
            9.3,
          ),
          ach(
            'cel_golden',
            'Golden Fever',
            'Collect every golden strawberry.',
            false,
            0,
            1.2,
          ),
        ],
      ),
      Game(
        id: 'demo_chrono_trigger',
        title: 'Chrono Trigger',
        platform: GamePlatform.retroAchievements,
        platformDetail: 'SNES',
        status: GameStatus.playing,
        playtimeMinutes: 1620,
        rating: 4.9,
        tags: const ['JRPG', 'Classic'],
        notes:
            'Playing the fan translation \\u2014 aiming for the master ending.',
        addedAt: now.subtract(const Duration(days: 35)),
        updatedAt: now.subtract(const Duration(days: 2)),
        lastPlayedAt: now.subtract(const Duration(days: 2)),
        sourceGameId: '1067',
        developer: 'Square',
        achievements: [
          ach(
            'ct_ending1',
            'Beyond Time',
            'Reach the Lavos Core.',
            true,
            20,
            48.1,
            points: 25,
          ),
          ach(
            'ct_epoch',
            'Epoch',
            'Unlock the Wings of Time.',
            true,
            14,
            39.7,
            points: 25,
          ),
          ach(
            'ct_frog',
            'Frog\u2019s Blade',
            'Repair the Masamune.',
            true,
            6,
            33.2,
            points: 10,
          ),
          ach(
            'ct_platinum',
            'Dream Team',
            'Finish the game with every character at level 99.',
            false,
            0,
            4.4,
            points: 100,
          ),
          ach(
            'ct_dream',
            'The Dream Project',
            'Complete every ending.',
            false,
            0,
            2.7,
            points: 150,
          ),
          ach(
            'ct_speed',
            'Temporal Dash',
            'Defeat Lavos in under six hours.',
            false,
            0,
            8.9,
            points: 75,
          ),
        ],
      ),
      Game(
        id: 'demo_stardew',
        title: 'Stardew Valley',
        platform: GamePlatform.android,
        status: GameStatus.backlog,
        playtimeMinutes: 320,
        rating: 4.4,
        tags: const ['Farming', 'Cozy'],
        notes: 'Co-op farm with friends, waiting for winter.',
        addedAt: now.subtract(const Duration(days: 16)),
        updatedAt: now.subtract(const Duration(days: 5)),
        lastPlayedAt: now.subtract(const Duration(days: 5)),
        sourceGameId: 'com.chucklefish.stardew',
        developer: 'ConcernedApe',
        achievements: [
          ach(
            'sd_spring',
            'Greenhorn',
            'Earn 15,000g in total.',
            true,
            15,
            71.0,
          ),
          ach(
            'sd_coop',
            'A New Friend',
            'Reach a heart level with a villager.',
            true,
            9,
            58.4,
          ),
          ach(
            'sd_community',
            'Local Legend',
            'Restore the Community Center.',
            false,
            0,
            26.8,
          ),
          ach(
            'sd_perfection',
            'Perfection',
            'Reach perfection on the farm.',
            false,
            0,
            4.9,
          ),
        ],
      ),
      Game(
        id: 'demo_sotn',
        title: 'Castlevania: Symphony of the Night',
        platform: GamePlatform.emulator,
        platformDetail: 'DuckStation',
        status: GameStatus.completed,
        playtimeMinutes: 860,
        rating: 4.7,
        tags: const ['Metroidvania', 'Retro'],
        notes: 'Inverted castle 200.6% save.',
        addedAt: now.subtract(const Duration(days: 55)),
        updatedAt: now.subtract(const Duration(days: 13)),
        lastPlayedAt: now.subtract(const Duration(days: 13)),
        sourceGameId: 'SLUS-00067',
        developer: 'Konami',
        achievements: [
          ach(
            'sotn_inverted',
            'Inverted Castle',
            'Enter the inverted castle.',
            true,
            50,
            52.0,
          ),
          ach(
            'sotn_200',
            'Seeker of Secrets',
            'Reach 200.6% map completion.',
            true,
            20,
            21.4,
          ),
          ach(
            'sotn_shaft',
            'The Dark Priest Shaft',
            'Defeat Shaft and Dracula.',
            true,
            19,
            47.3,
          ),
          ach(
            'sotn_cris',
            'Crisp Grilled',
            'Collect the Crissaegrim.',
            true,
            22,
            27.8,
          ),
          ach(
            'sotn_no_hit',
            'Untouchable',
            'Defeat Dracula without taking damage.',
            false,
            0,
            5.1,
          ),
        ],
      ),
      Game(
        id: 'demo_balatro',
        title: 'Balatro',
        platform: GamePlatform.pc,
        status: GameStatus.playing,
        playtimeMinutes: 740,
        rating: 4.3,
        tags: const ['Roguelike', 'Cards'],
        notes: 'Blue deck gold stake attempt.',
        addedAt: now.subtract(const Duration(days: 10)),
        updatedAt: now.subtract(const Duration(hours: 2)),
        lastPlayedAt: now.subtract(const Duration(hours: 2)),
        sourceGameId: 'balatro',
        developer: 'LocalThunk',
        achievements: [
          ach('bal_ante8', 'Eight Ante', 'Reach Ante 8.', true, 8, 42.3),
          ach(
            'bal_joker',
            'Joker Collector',
            'Discover 50 Jokers.',
            true,
            4,
            28.6,
          ),
          ach(
            'bal_1m',
            'One Million',
            'Score one million chips in a single hand.',
            false,
            0,
            15.4,
          ),
          ach(
            'bal_gold',
            'Golden Needle',
            'Complete a run on Gold Stake.',
            false,
            0,
            6.8,
          ),
        ],
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Formatting helpers
  // ---------------------------------------------------------------------------

  String describeError(Object error) {
    if (error is NoviumApiException) return error.message;
    if (error is DriveSyncException) return error.message;
    if (error is StoreException) return error.message;
    if (error is SnapshotFormatException) return error.message;
    final text = error.toString();
    return text.startsWith('Exception: ') ? text.substring(11) : text;
  }
}

class _SyncOutcome {
  const _SyncOutcome({required this.result, this.accountPatch});
  final SyncResult result;
  final Account? accountPatch;
}
