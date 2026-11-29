import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/data/repositories/playground_progress_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('saves one versioned JSON snapshot for a package and course', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final store = SharedPreferencesPlaygroundProgressStore(
      preferencesLoader: () async => preferences,
    );
    const identity = PlaygroundProgressIdentity(
      packageId: 'package-a',
      courseId: 'course-a',
      contentFingerprint: 'revision-a',
    );
    final snapshot = PlaygroundProgressSnapshot(
      identity: identity,
      selectedLessonId: 'lesson-b',
      unlockedLessonIds: const {'lesson-a', 'lesson-b'},
      understoodLessonIds: const {'lesson-a'},
      updatedAt: DateTime.utc(2026, 7, 13, 15, 30),
      lessons: {
        'lesson-a': PlaygroundLessonProgress(
          completedBlockIds: const {'block-a'},
          blockCorrectness: const {'block-a': true, 'block-b': false},
          blockAttemptCounts: const {'block-a': 2, 'block-b': 1},
          gemmaHelpInteractions: 2,
          updatedAt: DateTime.utc(2026, 7, 13, 15, 20),
        ),
      },
    );

    await store.saveProgress(snapshot);

    expect(preferences.getKeys(), {
      SharedPreferencesPlaygroundProgressStore.progressKey(identity),
    });
    final encoded = preferences.getString(
      SharedPreferencesPlaygroundProgressStore.progressKey(identity),
    );
    final json = jsonDecode(encoded!) as Map<String, dynamic>;
    expect(json['version'], PlaygroundProgressSnapshot.schemaVersion);
    expect(json['packageId'], 'package-a');
    expect(json['courseId'], 'course-a');
    expect(json['contentFingerprint'], 'revision-a');
    expect(json['selectedLessonId'], 'lesson-b');
    expect(json['updatedAt'], '2026-07-13T15:30:00.000Z');
    expect(json['unlockedLessonIds'], ['lesson-a', 'lesson-b']);
    expect((json['lessons'] as Map<String, dynamic>).keys, ['lesson-a']);

    final restored = await store.loadProgress(
      PlaygroundProgressCourse(
        identity: identity,
        lessons: [
          PlaygroundLessonDefinition(
            lessonId: 'lesson-a',
            blockIds: const {'block-a', 'block-b'},
          ),
        ],
      ),
    );
    expect(restored?.updatedAt, DateTime.utc(2026, 7, 13, 15, 30));
    expect(restored?.lessons['lesson-a']?.blockAttemptCounts, {
      'block-a': 2,
      'block-b': 1,
    });
    expect(
      restored?.lessons['lesson-a']?.updatedAt,
      DateTime.utc(2026, 7, 13, 15, 20),
    );
  });

  test(
    'migrates legacy lesson indexes to stable lesson and block IDs',
    () async {
      SharedPreferences.setMockInitialValues({
        'kaiwe.playground.course-a.unlocked': ['0', '1', '99'],
        'kaiwe.playground.course-a.understood': ['0'],
        'kaiwe.playground.course-a.lesson.0.completed': ['block-a', 'removed'],
        'kaiwe.playground.course-a.lesson.0.correct': ['block-a'],
        'kaiwe.playground.course-a.lesson.0.incorrect': ['block-b'],
        'kaiwe.playground.course-a.lesson.0.gemma': 2,
        'kaiwe.playground.course-a.lesson.1.completed': ['block-c'],
        'kaiwe.playground.course-a.lesson.1.correct': ['block-c'],
      });
      final preferences = await SharedPreferences.getInstance();
      final store = SharedPreferencesPlaygroundProgressStore(
        preferencesLoader: () async => preferences,
      );
      const identity = PlaygroundProgressIdentity(
        packageId: 'package-a',
        courseId: 'course-a',
      );
      final course = PlaygroundProgressCourse(
        identity: identity,
        lessons: [
          PlaygroundLessonDefinition(
            lessonId: 'lesson-a',
            blockIds: const {'block-a', 'block-b'},
          ),
          PlaygroundLessonDefinition(
            lessonId: 'lesson-b',
            blockIds: const {'block-c'},
          ),
        ],
      );

      final migrated = await store.loadProgress(course);

      expect(migrated, isNotNull);
      expect(migrated!.selectedLessonId, 'lesson-a');
      expect(migrated.unlockedLessonIds, {'lesson-a', 'lesson-b'});
      expect(migrated.understoodLessonIds, {'lesson-a'});
      expect(migrated.lessons['lesson-a']!.completedBlockIds, {'block-a'});
      expect(migrated.lessons['lesson-a']!.blockCorrectness, {
        'block-a': true,
        'block-b': false,
      });
      expect(migrated.lessons['lesson-a']!.gemmaHelpInteractions, 2);
      expect(migrated.lessons['lesson-b']!.completedBlockIds, {'block-c'});
      expect(migrated.lessons['lesson-b']!.blockCorrectness, {'block-c': true});

      final snapshotKey = SharedPreferencesPlaygroundProgressStore.progressKey(
        identity,
      );
      expect(preferences.getString(snapshotKey), isNotNull);

      await preferences.setStringList(
        'kaiwe.playground.course-a.understood',
        const [],
      );
      final restored = await SharedPreferencesPlaygroundProgressStore(
        preferencesLoader: () async => preferences,
      ).loadProgress(course);
      expect(restored!.understoodLessonIds, {'lesson-a'});
    },
  );

  test(
    'different content fingerprints cannot inherit saved correctness',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final store = SharedPreferencesPlaygroundProgressStore(
        preferencesLoader: () async => preferences,
      );
      const first = PlaygroundProgressIdentity(
        packageId: 'package-a',
        courseId: 'course-a',
        contentFingerprint: 'revision-a',
      );
      const changed = PlaygroundProgressIdentity(
        packageId: 'package-a',
        courseId: 'course-a',
        contentFingerprint: 'revision-b',
      );
      await store.saveProgress(
        PlaygroundProgressSnapshot(
          identity: first,
          lessons: {
            'lesson-a': PlaygroundLessonProgress(
              blockCorrectness: const {'check-a': true},
            ),
          },
        ),
      );

      final restored = await store.loadProgress(
        PlaygroundProgressCourse(
          identity: changed,
          lessons: [
            PlaygroundLessonDefinition(
              lessonId: 'lesson-a',
              blockIds: const {'check-a'},
            ),
          ],
        ),
      );

      expect(restored, isNull);
      expect(
        preferences.getKeys(),
        contains(SharedPreferencesPlaygroundProgressStore.progressKey(first)),
      );
    },
  );
}
