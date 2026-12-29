import '../utils/json_utils.dart';

/// Platforms supported by Novium Mobile. Values are stable JSON identifiers.
enum GamePlatform {
  steam('steam', 'Steam', 'steam'),
  epic('epic', 'Epic Games', 'epic'),
  playStation('playstation', 'PlayStation', 'playstation'),
  xbox('xbox', 'Xbox', 'xbox'),
  nintendo('nintendo', 'Nintendo', 'nintendo'),
  retroAchievements(
    'retroachievements',
    'RetroAchievements',
    'retroachievements',
  ),
  android('android', 'Android', 'android'),
  emulator('emulator', 'Emulator', 'emulator'),
  pc('pc', 'PC', 'pc'),
  other('other', 'Other', 'other');

  const GamePlatform(this.id, this.label, this.desktopId);

  final String id;
  final String label;
  final String desktopId;

  static GamePlatform fromId(String? id) {
    final normalized = (id ?? '').toLowerCase().trim();
    for (final platform in values) {
      if (platform.id == normalized || platform.desktopId == normalized) {
        return platform;
      }
    }
    if (normalized.startsWith('steam')) return GamePlatform.steam;
    if (normalized.startsWith('epic')) return GamePlatform.epic;
    if (normalized.startsWith('playstation') || normalized == 'psn') {
      return GamePlatform.playStation;
    }
    if (normalized.startsWith('xbox')) return GamePlatform.xbox;
    if (normalized.startsWith('nintendo')) return GamePlatform.nintendo;
    if (normalized.contains('retro')) return GamePlatform.retroAchievements;
    if (normalized.contains('android')) return GamePlatform.android;
    if (normalized.contains('emulator')) return GamePlatform.emulator;
    if (normalized == 'pc' || normalized == 'windows') return GamePlatform.pc;
    return GamePlatform.other;
  }

  String toDesktopPlatform() {
    switch (this) {
      case GamePlatform.steam:
        return 'steam-official';
      case GamePlatform.epic:
        return 'epic-official';
      default:
        return id;
    }
  }
}

/// User-facing completion status of a game in the library.
enum GameStatus {
  playing('playing', 'Playing'),
  backlog('backlog', 'Backlog'),
  completed('completed', 'Finished'),
  onHold('on_hold', 'On hold'),
  dropped('dropped', 'Dropped');

  const GameStatus(this.id, this.label);

  final String id;
  final String label;

  static GameStatus fromId(String? id) {
    final normalized = (id ?? '').toLowerCase().trim();
    if (normalized == 'finished') return GameStatus.completed;
    for (final status in values) {
      if (status.id == normalized) return status;
    }
    return GameStatus.backlog;
  }
}

class Achievement {
  const Achievement({
    required this.id,
    required this.name,
    this.description = '',
    this.unlocked = false,
    this.unlockedAt,
    this.rarityPercent,
    this.iconUrl,
    this.points,
    this.hidden = false,
  });

  final String id;
  final String name;
  final String description;
  final bool unlocked;
  final DateTime? unlockedAt;

  /// Percentage of players who unlocked this achievement, when known.
  final double? rarityPercent;
  final String? iconUrl;
  final int? points;
  final bool hidden;

  Achievement copyWith({
    String? id,
    String? name,
    String? description,
    bool? unlocked,
    Object? unlockedAt = _unset,
    Object? rarityPercent = _unset,
    Object? iconUrl = _unset,
    Object? points = _unset,
    bool? hidden,
  }) {
    return Achievement(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      unlocked: unlocked ?? this.unlocked,
      unlockedAt: identical(unlockedAt, _unset)
          ? this.unlockedAt
          : unlockedAt as DateTime?,
      rarityPercent: identical(rarityPercent, _unset)
          ? this.rarityPercent
          : rarityPercent as double?,
      iconUrl: identical(iconUrl, _unset) ? this.iconUrl : iconUrl as String?,
      points: identical(points, _unset) ? this.points : points as int?,
      hidden: hidden ?? this.hidden,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'unlocked': unlocked,
      if (unlockedAt != null) 'unlockedAt': dateToJson(unlockedAt),
      if (rarityPercent != null) 'rarityPercent': rarityPercent,
      if (iconUrl != null && iconUrl!.isNotEmpty) 'iconUrl': iconUrl,
      if (points != null) 'points': points,
      if (hidden) 'hidden': true,
    };
  }

  factory Achievement.fromJson(Map<String, dynamic> json) {
    String firstNonEmpty(List<String> keys) {
      for (final key in keys) {
        final value = json[key];
        if (value == null) continue;
        final text = value.toString().trim();
        if (text.isNotEmpty) return text;
      }
      return '';
    }

    final name = firstNonEmpty(['name', 'title', 'Title', 'displayName']);
    var id = firstNonEmpty(['id', 'ID', 'apiName', 'name']);
    if (id.isEmpty && name.isNotEmpty) {
      id = 'ach_${normalizeTitleKey(name).replaceAll(' ', '_')}';
    }
    final rawIcon = pickString(json, [
      'iconUrl',
      'icon',
      'icongray',
      'badgeUrl',
    ]);
    return Achievement(
      id: id,
      name: name,
      description: pickString(json, ['description', 'Description', 'desc']),
      unlocked: pickBool(json, [
        'unlocked',
        'earned',
        'achieved',
        'Unlocked',
      ], pickInt(json, ['achieved'], 0) == 1),
      unlockedAt: parseDate(
        pickValue(json, [
          'unlockedAt',
          'unlocked_at',
          'earned_time',
          'earnedTime',
          'unlocktime',
          'DateEarnedHardcore',
          'DateEarned',
        ]),
      ),
      rarityPercent: pickDouble(json, [
        'rarityPercent',
        'rarity',
        'percent',
        'Percent',
      ]),
      iconUrl: safeCoverImageRef(rawIcon),
      points: pickValue(json, ['points', 'Points']) == null
          ? null
          : pickInt(json, ['points', 'Points']),
      hidden: pickBool(json, ['hidden', 'Hidden']),
    );
  }

  static const Object _unset = Object();
}

class Game {
  const Game({
    required this.id,
    required this.title,
    required this.platform,
    this.platformDetail = '',
    this.status = GameStatus.backlog,
    this.coverUrl,
    this.playtimeMinutes = 0,
    this.rating,
    this.notes = '',
    this.tags = const [],
    required this.addedAt,
    required this.updatedAt,
    this.lastPlayedAt,
    this.statusUpdatedAt,
    this.notesUpdatedAt,
    this.sourceAccountId,
    this.sourceGameId,
    this.developer = '',
    this.achievements = const [],
    this.summaryTotal = 0,
    this.summaryUnlocked = 0,
  });

  final String id;
  final String title;
  final GamePlatform platform;

  /// Optional extra detail such as a console name or emulator name.
  final String platformDetail;
  final GameStatus status;
  final String? coverUrl;
  final int playtimeMinutes;
  final double? rating;
  final String notes;
  final List<String> tags;
  final DateTime addedAt;
  final DateTime updatedAt;
  final DateTime? lastPlayedAt;
  final DateTime? statusUpdatedAt;
  final DateTime? notesUpdatedAt;

  /// Links this game back to an imported account and that service's game id.
  final String? sourceAccountId;
  final String? sourceGameId;
  final String developer;
  final List<Achievement> achievements;

  /// Fallback progress when only summary counts are available (for example
  /// importing desktop Novium's dashboard-summary.json).
  final int summaryTotal;
  final int summaryUnlocked;

  int get totalAchievements =>
      achievements.isNotEmpty ? achievements.length : summaryTotal;

  int get unlockedAchievements => achievements.isNotEmpty
      ? achievements.where((achievement) => achievement.unlocked).length
      : summaryUnlocked.clamp(
          0,
          totalAchievements == 0 ? 0 : totalAchievements,
        );

  double get completionRatio {
    final total = totalAchievements;
    if (total <= 0) return 0;
    return (unlockedAchievements / total).clamp(0.0, 1.0);
  }

  int get completionPercent => (completionRatio * 100).round();

  bool get isPerfect =>
      totalAchievements > 0 && unlockedAchievements >= totalAchievements;

  bool get hasAchievements => totalAchievements > 0;

  bool get isStarted => playtimeMinutes > 0 || unlockedAchievements > 0;

  double get playtimeHours => playtimeMinutes / 60.0;

  List<Achievement> get unlockedList =>
      achievements.where((achievement) => achievement.unlocked).toList();

  Game copyWith({
    String? id,
    String? title,
    GamePlatform? platform,
    String? platformDetail,
    GameStatus? status,
    Object? coverUrl = _unset,
    int? playtimeMinutes,
    Object? rating = _unset,
    String? notes,
    List<String>? tags,
    DateTime? addedAt,
    DateTime? updatedAt,
    Object? lastPlayedAt = _unset,
    Object? statusUpdatedAt = _unset,
    Object? notesUpdatedAt = _unset,
    Object? sourceAccountId = _unset,
    Object? sourceGameId = _unset,
    String? developer,
    List<Achievement>? achievements,
    int? summaryTotal,
    int? summaryUnlocked,
  }) {
    return Game(
      id: id ?? this.id,
      title: title ?? this.title,
      platform: platform ?? this.platform,
      platformDetail: platformDetail ?? this.platformDetail,
      status: status ?? this.status,
      coverUrl: identical(coverUrl, _unset)
          ? this.coverUrl
          : coverUrl as String?,
      playtimeMinutes: playtimeMinutes ?? this.playtimeMinutes,
      rating: identical(rating, _unset) ? this.rating : rating as double?,
      notes: notes ?? this.notes,
      tags: tags ?? this.tags,
      addedAt: addedAt ?? this.addedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastPlayedAt: identical(lastPlayedAt, _unset)
          ? this.lastPlayedAt
          : lastPlayedAt as DateTime?,
      statusUpdatedAt: identical(statusUpdatedAt, _unset)
          ? this.statusUpdatedAt
          : statusUpdatedAt as DateTime?,
      notesUpdatedAt: identical(notesUpdatedAt, _unset)
          ? this.notesUpdatedAt
          : notesUpdatedAt as DateTime?,
      sourceAccountId: identical(sourceAccountId, _unset)
          ? this.sourceAccountId
          : sourceAccountId as String?,
      sourceGameId: identical(sourceGameId, _unset)
          ? this.sourceGameId
          : sourceGameId as String?,
      developer: developer ?? this.developer,
      achievements: achievements ?? this.achievements,
      summaryTotal: summaryTotal ?? this.summaryTotal,
      summaryUnlocked: summaryUnlocked ?? this.summaryUnlocked,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'platform': platform.id,
      if (platformDetail.isNotEmpty) 'platformDetail': platformDetail,
      'status': status.id,
      'finished': status == GameStatus.completed,
      if (coverUrl != null && coverUrl!.isNotEmpty) 'coverUrl': coverUrl,
      'playtimeMinutes': playtimeMinutes,
      if (rating != null) 'rating': rating,
      if (notes.isNotEmpty) 'notes': notes,
      if (tags.isNotEmpty) 'tags': tags,
      'addedAt': dateToJson(addedAt),
      'updatedAt': dateToJson(updatedAt),
      if (lastPlayedAt != null) 'lastPlayedAt': dateToJson(lastPlayedAt),
      if (statusUpdatedAt != null)
        'statusUpdatedAt': dateToJson(statusUpdatedAt),
      if (notesUpdatedAt != null) 'notesUpdatedAt': dateToJson(notesUpdatedAt),
      if (sourceAccountId != null) 'sourceAccountId': sourceAccountId,
      if (sourceGameId != null) 'sourceGameId': sourceGameId,
      if (developer.isNotEmpty) 'developer': developer,
      'achievements': achievements
          .map((achievement) => achievement.toJson())
          .toList(),
      if (summaryTotal > 0) 'summaryTotal': summaryTotal,
      if (summaryUnlocked > 0) 'summaryUnlocked': summaryUnlocked,
    };
  }

  static const int maxAchievementsPerGame = 2000;
  static const int maxTagsPerGame = 100;

  factory Game.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now().toUtc();
    final rawAchievements = pickValue(json, ['achievements', 'Achievements']);
    final achievements = <Achievement>[];
    final seenAchievementIds = <String>{};
    void addAchievement(Achievement parsed) {
      if (parsed.id.isEmpty && parsed.name.isEmpty) return;
      final key = parsed.id.isNotEmpty
          ? parsed.id
          : normalizeTitleKey(parsed.name);
      if (key.isEmpty || !seenAchievementIds.add(key)) return;
      if (achievements.length >= maxAchievementsPerGame) {
        throw const FormatException(
          'Game exceeds the maximum supported achievement limit ($maxAchievementsPerGame).',
        );
      }
      achievements.add(parsed);
    }

    if (rawAchievements is List) {
      for (final entry in rawAchievements) {
        if (entry is Map) {
          addAchievement(Achievement.fromJson(Map<String, dynamic>.from(entry)));
        }
      }
    } else if (rawAchievements is Map) {
      // Desktop/RetroAchievements style map of id -> achievement object.
      rawAchievements.forEach((key, value) {
        if (value is Map) {
          final map = Map<String, dynamic>.from(value);
          if (pickString(map, ['id', 'ID']).trim().isEmpty) {
            map['id'] = key.toString();
          }
          addAchievement(Achievement.fromJson(map));
        }
      });
    }

    final rawTags = pickValue(json, ['tags', 'Tags']);
    final tags = <String>[];
    if (rawTags is List) {
      final seenTags = <String>{};
      for (final tag in rawTags) {
        final text = tag.toString().trim();
        if (text.isEmpty || text.length > 64) continue;
        if (!seenTags.add(text.toLowerCase())) continue;
        tags.add(text);
        if (tags.length >= maxTagsPerGame) break;
      }
    }

    final unlockedCount = achievements.where((a) => a.unlocked).length;
    final rawTitle = pickString(json, [
      'title',
      'displayName',
      'name',
      'Title',
    ]).trim();
    final rawCover = pickString(json, [
      'coverUrl',
      'cover_url',
      'imageBoxArt',
      'custom_cover_path',
    ]);
    final rawSourceGameId = pickString(json, [
      'sourceGameId',
      'source_game_id',
      'appid',
      'GameID',
      'gameId',
    ]).trim();
    final rawSourceAccountId = pickValue(json, [
      'sourceAccountId',
      'source_account_id',
    ])?.toString().trim();
    final playtime = pickInt(json, [
      'playtimeMinutes',
      'playtime_minutes',
      'playtime_forever',
      'userTotalPlaytime',
      'UserTotalPlaytime',
    ]);
    final rating = pickDouble(json, ['rating', 'Rating']);
    final explicitFinished = pickBool(json, [
      'finished',
      'isFinished',
      'storyFinished',
    ]);
    final parsedStatus = explicitFinished
        ? GameStatus.completed
        : GameStatus.fromId(pickString(json, ['status', 'Status']));

    return Game(
      id: pickId(json, ['id', 'ID'], 'g_${now.microsecondsSinceEpoch}'),
      title: rawTitle.isEmpty ? 'Untitled game' : rawTitle,
      platform: GamePlatform.fromId(
        pickString(json, ['platform', 'Platform', 'consoleName']),
      ),
      platformDetail: pickString(json, [
        'platformDetail',
        'consoleName',
        'console',
      ]),
      status: parsedStatus,
      coverUrl: safeCoverImageRef(rawCover),
      playtimeMinutes: playtime < 0 ? 0 : playtime,
      rating: rating?.clamp(0.0, 5.0),
      notes: pickString(json, ['notes', 'Notes', 'note']),
      tags: tags,
      addedAt:
          parseDate(pickValue(json, ['addedAt', 'added_at', 'createdAt'])) ??
          now,
      updatedAt:
          parseDate(pickValue(json, ['updatedAt', 'updated_at', 'updated'])) ??
          now,
      lastPlayedAt: parseDate(
        pickValue(json, [
          'lastPlayedAt',
          'last_played_at',
          'mostRecentAwardedDate',
        ]),
      ),
      statusUpdatedAt: parseDate(
        pickValue(json, ['statusUpdatedAt', 'status_updated_at']),
      ),
      notesUpdatedAt: parseDate(
        pickValue(json, ['notesUpdatedAt', 'notes_updated_at']),
      ),
      sourceAccountId: rawSourceAccountId == null || rawSourceAccountId.isEmpty
          ? null
          : rawSourceAccountId,
      sourceGameId: rawSourceGameId.isEmpty ? null : rawSourceGameId,
      developer: pickString(json, ['developer', 'Developer', 'publisher']),
      achievements: achievements,
      summaryTotal: achievements.isNotEmpty
          ? achievements.length
          : pickInt(json, [
              'summaryTotal',
              'total',
              'totalAchievements',
              'MaxPossible',
              'maxPossible',
            ]).clamp(0, 1000000),
      summaryUnlocked: achievements.isNotEmpty
          ? unlockedCount
          : pickInt(json, [
              'summaryUnlocked',
              'unlocked',
              'unlockedAchievements',
              'NumAwarded',
              'numAwarded',
            ]).clamp(0, 1000000),
    );
  }

  static const Object _unset = Object();
}
