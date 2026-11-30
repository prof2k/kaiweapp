import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class PlaygroundProgressIdentity {
  const PlaygroundProgressIdentity({
    required this.packageId,
    required this.courseId,
    this.contentFingerprint = '',
  });

  final String packageId;
  final String courseId;
  final String contentFingerprint;
}

class PlaygroundLessonDefinition {
  PlaygroundLessonDefinition({
    required this.lessonId,
    required Iterable<String> blockIds,
  }) : blockIds = Set.unmodifiable(blockIds);

  final String lessonId;
  final Set<String> blockIds;
}

class PlaygroundProgressCourse {
  PlaygroundProgressCourse({
    required this.identity,
    required Iterable<PlaygroundLessonDefinition> lessons,
  }) : lessons = List.unmodifiable(lessons);

  final PlaygroundProgressIdentity identity;
  final List<PlaygroundLessonDefinition> lessons;
}

class PlaygroundLessonProgress {
  PlaygroundLessonProgress({
    Iterable<String> completedBlockIds = const [],
    Iterable<String> waivedBlockIds = const [],
    Map<String, bool> blockCorrectness = const {},
    Map<String, int> blockAttemptCounts = const {},
    this.aiHelpInteractions = 0,
    this.stage,
    this.reachedStage,
    this.updatedAt,
  }) : completedBlockIds = Set.unmodifiable(completedBlockIds),
       waivedBlockIds = Set.unmodifiable(waivedBlockIds),
       blockCorrectness = Map.unmodifiable(blockCorrectness),
       blockAttemptCounts = Map.unmodifiable(blockAttemptCounts);

  final Set<String> completedBlockIds;
  final Set<String> waivedBlockIds;
  final Map<String, bool> blockCorrectness;
  final Map<String, int> blockAttemptCounts;
  final int aiHelpInteractions;
  final String? stage;
  final String? reachedStage;
  final DateTime? updatedAt;

  factory PlaygroundLessonProgress.fromJson(Map<String, dynamic> json) {
    final correctnessJson = json['blockCorrectness'];
    final correctness = <String, bool>{};
    if (correctnessJson is Map) {
      for (final entry in correctnessJson.entries) {
        if (entry.key is String && entry.value is bool) {
          correctness[entry.key as String] = entry.value as bool;
        }
      }
    }
    final attemptsJson = json['blockAttemptCounts'];
    final attempts = <String, int>{};
    if (attemptsJson is Map) {
      for (final entry in attemptsJson.entries) {
        final count = (entry.value as num?)?.toInt();
        if (entry.key is String && count != null && count > 0) {
          attempts[entry.key as String] = count;
        }
      }
    }
    return PlaygroundLessonProgress(
      stage: json['stage'] as String?,
      reachedStage: json['reachedStage'] as String?,
      completedBlockIds: _stringSet(json['completedBlockIds']),
      waivedBlockIds: _stringSet(json['waivedBlockIds']),
      blockCorrectness: correctness,
      blockAttemptCounts: attempts,
      aiHelpInteractions:
          ((json['aiHelpInteractions'] ?? json['gemmaHelpInteractions'])
                  as num?)
              ?.toInt() ??
          0,
      updatedAt: _tryParseDateTime(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() {
    final completed = completedBlockIds.toList()..sort();
    final waived = waivedBlockIds.toList()..sort();
    final correctness = Map<String, bool>.fromEntries(
      blockCorrectness.entries.toList()
        ..sort((left, right) => left.key.compareTo(right.key)),
    );
    final attempts = Map<String, int>.fromEntries(
      blockAttemptCounts.entries.toList()
        ..sort((left, right) => left.key.compareTo(right.key)),
    );
    return {
      'completedBlockIds': completed,
      if (stage != null) 'stage': stage,
      if (reachedStage != null) 'reachedStage': reachedStage,
      if (waived.isNotEmpty) 'waivedBlockIds': waived,
      'blockCorrectness': correctness,
      if (attempts.isNotEmpty) 'blockAttemptCounts': attempts,
      'aiHelpInteractions': aiHelpInteractions,
      if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
    };
  }
}

class PlaygroundProgressSnapshot {
  PlaygroundProgressSnapshot({
    required this.identity,
    this.selectedLessonId,
    Iterable<String> unlockedLessonIds = const [],
    Iterable<String> understoodLessonIds = const [],
    Map<String, PlaygroundLessonProgress> lessons = const {},
    this.updatedAt,
  }) : unlockedLessonIds = Set.unmodifiable(unlockedLessonIds),
       understoodLessonIds = Set.unmodifiable(understoodLessonIds),
       lessons = Map.unmodifiable(lessons);

  static const schemaVersion = 2;

  final PlaygroundProgressIdentity identity;
  final String? selectedLessonId;
  final Set<String> unlockedLessonIds;
  final Set<String> understoodLessonIds;
  final Map<String, PlaygroundLessonProgress> lessons;
  final DateTime? updatedAt;

  static PlaygroundProgressSnapshot? tryFromJson(
    PlaygroundProgressIdentity identity,
    Map<String, dynamic> json,
  ) {
    final version = json['version'];
    if ((version != 1 && version != schemaVersion) ||
        json['packageId'] != identity.packageId ||
        json['courseId'] != identity.courseId ||
        (version == schemaVersion &&
            json['contentFingerprint'] != identity.contentFingerprint)) {
      return null;
    }
    final lessonsJson = json['lessons'];
    final lessons = <String, PlaygroundLessonProgress>{};
    if (lessonsJson is Map) {
      for (final entry in lessonsJson.entries) {
        if (entry.key is String && entry.value is Map) {
          lessons[entry.key as String] = PlaygroundLessonProgress.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }
    return PlaygroundProgressSnapshot(
      identity: identity,
      selectedLessonId: json['selectedLessonId'] as String?,
      unlockedLessonIds: _stringSet(json['unlockedLessonIds']),
      understoodLessonIds: _stringSet(json['understoodLessonIds']),
      lessons: lessons,
      updatedAt: _tryParseDateTime(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() {
    final unlocked = unlockedLessonIds.toList()..sort();
    final understood = understoodLessonIds.toList()..sort();
    final lessonEntries = lessons.entries.toList()
      ..sort((left, right) => left.key.compareTo(right.key));
    return {
      'version': schemaVersion,
      'packageId': identity.packageId,
      'courseId': identity.courseId,
      'contentFingerprint': identity.contentFingerprint,
      if (selectedLessonId != null) 'selectedLessonId': selectedLessonId,
      'unlockedLessonIds': unlocked,
      'understoodLessonIds': understood,
      if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
      'lessons': {
        for (final entry in lessonEntries) entry.key: entry.value.toJson(),
      },
    };
  }
}

abstract interface class PlaygroundProgressStore {
  Future<PlaygroundProgressSnapshot?> loadProgress(
    PlaygroundProgressCourse course,
  );

  Future<void> saveProgress(PlaygroundProgressSnapshot progress);
}

class SharedPreferencesPlaygroundProgressStore
    implements PlaygroundProgressStore {
  SharedPreferencesPlaygroundProgressStore({
    Future<SharedPreferences> Function()? preferencesLoader,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static const _progressKeyPrefix = 'kaiwe.playground.progress';

  final Future<SharedPreferences> Function() _preferencesLoader;
  Future<SharedPreferences>? _preferences;

  static String progressKey(PlaygroundProgressIdentity identity) {
    final identityBytes = utf8.encode(
      '${identity.packageId}\u0000${identity.courseId}\u0000${identity.contentFingerprint}',
    );
    final encodedIdentity = base64Url.encode(identityBytes).replaceAll('=', '');
    return '$_progressKeyPrefix.$encodedIdentity';
  }

  @override
  Future<PlaygroundProgressSnapshot?> loadProgress(
    PlaygroundProgressCourse course,
  ) async {
    final preferences = await _loadPreferences();
    final encoded = preferences.getString(progressKey(course.identity));
    if (encoded != null) {
      try {
        final decoded = jsonDecode(encoded);
        if (decoded is! Map) return null;
        return PlaygroundProgressSnapshot.tryFromJson(
          course.identity,
          Map<String, dynamic>.from(decoded),
        );
      } catch (_) {
        return null;
      }
    }

    final legacyEncoded = preferences.getString(
      _legacyProgressKey(course.identity),
    );
    if (legacyEncoded != null) {
      try {
        final decoded = jsonDecode(legacyEncoded);
        if (decoded is Map) {
          final migrated = PlaygroundProgressSnapshot.tryFromJson(
            course.identity,
            Map<String, dynamic>.from(decoded),
          );
          if (migrated != null) {
            await saveProgress(migrated);
            return migrated;
          }
        }
      } catch (_) {
        // Continue to the older per-field migration below.
      }
    }

    final migrated = _loadLegacyProgress(preferences, course);
    if (migrated == null) return null;
    await saveProgress(migrated);
    return migrated;
  }

  @override
  Future<void> saveProgress(PlaygroundProgressSnapshot progress) async {
    final preferences = await _loadPreferences();
    await preferences.setString(
      progressKey(progress.identity),
      jsonEncode(progress.toJson()),
    );
  }

  Future<void> clearAllProgress() async {
    final preferences = await _loadPreferences();
    final progressKeys = preferences.getKeys().where(
      (key) => key.startsWith('kaiwe.playground.'),
    );
    for (final key in progressKeys) {
      await preferences.remove(key);
    }
  }

  Future<SharedPreferences> _loadPreferences() {
    return _preferences ??= _preferencesLoader();
  }

  static String _legacyProgressKey(PlaygroundProgressIdentity identity) {
    final identityBytes = utf8.encode(
      '${identity.packageId}\u0000${identity.courseId}',
    );
    final encodedIdentity = base64Url.encode(identityBytes).replaceAll('=', '');
    return '$_progressKeyPrefix.$encodedIdentity';
  }

  PlaygroundProgressSnapshot? _loadLegacyProgress(
    SharedPreferences preferences,
    PlaygroundProgressCourse course,
  ) {
    final prefix = 'kaiwe.playground.${course.identity.courseId}';
    final hasLegacyProgress = preferences.getKeys().any(
      (key) => key.startsWith('$prefix.'),
    );
    if (!hasLegacyProgress) return null;

    final unlockedLessonIds = _legacyLessonIds(
      preferences.getStringList('$prefix.unlocked'),
      course.lessons,
    );
    if (course.lessons.isNotEmpty) {
      unlockedLessonIds.add(course.lessons.first.lessonId);
    }
    final understoodLessonIds = _legacyLessonIds(
      preferences.getStringList('$prefix.understood'),
      course.lessons,
    );
    final lessonProgress = <String, PlaygroundLessonProgress>{};

    for (var index = 0; index < course.lessons.length; index++) {
      final lesson = course.lessons[index];
      final completed = _stringSet(
        preferences.getStringList('$prefix.lesson.$index.completed'),
      ).intersection(lesson.blockIds);
      final correctness = <String, bool>{};
      final correct = _stringSet(
        preferences.getStringList('$prefix.lesson.$index.correct'),
      ).intersection(lesson.blockIds);
      final incorrect = _stringSet(
        preferences.getStringList('$prefix.lesson.$index.incorrect'),
      ).intersection(lesson.blockIds);
      for (final blockId in correct) {
        correctness[blockId] = true;
      }
      for (final blockId in incorrect) {
        correctness[blockId] = false;
      }
      final helpCount = preferences.getInt('$prefix.lesson.$index.gemma') ?? 0;
      if (completed.isNotEmpty || correctness.isNotEmpty || helpCount > 0) {
        lessonProgress[lesson.lessonId] = PlaygroundLessonProgress(
          completedBlockIds: completed,
          blockCorrectness: correctness,
          aiHelpInteractions: helpCount,
        );
      }
    }

    return PlaygroundProgressSnapshot(
      identity: course.identity,
      selectedLessonId: course.lessons.isEmpty
          ? null
          : course.lessons.first.lessonId,
      unlockedLessonIds: unlockedLessonIds,
      understoodLessonIds: understoodLessonIds,
      lessons: lessonProgress,
    );
  }

  Set<String> _legacyLessonIds(
    List<String>? indexes,
    List<PlaygroundLessonDefinition> lessons,
  ) {
    final lessonIds = <String>{};
    for (final value in indexes ?? const <String>[]) {
      final index = int.tryParse(value);
      if (index != null && index >= 0 && index < lessons.length) {
        lessonIds.add(lessons[index].lessonId);
      }
    }
    return lessonIds;
  }
}

Set<String> _stringSet(Object? value) {
  if (value is! Iterable) return {};
  return value.whereType<String>().toSet();
}

DateTime? _tryParseDateTime(Object? value) {
  if (value is! String) return null;
  return DateTime.tryParse(value)?.toUtc();
}
