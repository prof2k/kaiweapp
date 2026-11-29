import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/data/repositories/course_revision_repository.dart';
import 'package:kaiwe/data/repositories/course_revision_store.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/course_revision.dart';
import 'package:kaiwe/domain/models/learn_asset.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('failed persistence does not expose an unsaved revision', () async {
    final package = buildSampleFractionsPackage();
    final repository = CourseRevisionRepository(
      store: _FailingCourseRevisionStore(),
      clock: () => DateTime.utc(2026, 7, 13, 18),
    );

    await expectLater(
      repository.recordMutation(
        previous: package,
        next: _withTitle(package, 'Unsaved title'),
      ),
      throwsStateError,
    );

    expect(
      repository.historyFor(
        packageId: package.manifest.packageId,
        courseId: package.course.id,
      ),
      isEmpty,
    );
  });

  test(
    'saved mutations create deterministic typed history and a baseline',
    () async {
      final store = MemoryCourseRevisionStore();
      final timestamp = DateTime.utc(2026, 7, 13, 14, 30);
      final repository = CourseRevisionRepository(
        store: store,
        clock: () => timestamp,
      );
      final previous = buildSampleFractionsPackage();
      final next = _withTitle(previous, 'Fractions in Daily Life');

      final saved = await repository.recordMutation(
        previous: previous,
        next: next,
      );
      final history = repository.historyFor(
        packageId: previous.manifest.packageId,
        courseId: previous.course.id,
      );

      expect(saved, isNotNull);
      expect(history, hasLength(2));
      expect(
        history.first.summary,
        'Renamed course to "Fractions in Daily Life"',
      );
      expect(history.last.summary, 'Initial saved version');
      expect(history.last.course.title, 'Fractions');

      final decoded = CourseRevision.fromJson(
        jsonDecode(jsonEncode(history.first.toJson())) as Map<String, dynamic>,
      );
      expect(decoded.canonicalCourseJson, history.first.canonicalCourseJson);
      expect(decoded.hasCompletePackageSnapshot, isTrue);
      expect(decoded.manifest!.packageId, previous.manifest.packageId);

      final identicalRepository = CourseRevisionRepository(
        clock: () => timestamp,
      );
      final identical = await identicalRepository.recordMutation(
        previous: previous,
        next: next,
      );
      expect(identical!.id, saved!.id);
      expect(saved.id, startsWith('fractions-primary-3:1783953000000000:'));
    },
  );

  test(
    'asset-only mutations are captured and restore exact package bytes',
    () async {
      final repository = CourseRevisionRepository(
        clock: () => DateTime.utc(2026, 7, 13, 16),
      );
      final original = _withSourceAsset(
        buildSampleFractionsPackage(),
        path: 'assets/sources/original.png',
        bytes: const [1, 2, 3],
      );
      final changed = _withSourceAsset(
        original,
        path: 'assets/sources/replacement.png',
        bytes: const [4, 5, 6],
      );

      await repository.recordMutation(previous: original, next: changed);
      final originalRevision = repository
          .historyFor(
            packageId: original.manifest.packageId,
            courseId: original.course.id,
          )
          .last;
      final restored = repository.buildRestoredPackage(
        current: changed,
        revision: originalRevision,
      );

      expect(
        restored.course.sourceMaterials.single.assetPath,
        'assets/sources/original.png',
      );
      expect(
        restored.manifest.assets.single.path,
        'assets/sources/original.png',
      );
      expect(restored.assetBytes, {
        'assets/sources/original.png': [1, 2, 3],
      });
      expect(repository.isCurrentRevision(restored, originalRevision), isTrue);
      expect(repository.isCurrentRevision(changed, originalRevision), isFalse);
    },
  );

  test('legacy course-only revisions remain readable and restore safely', () {
    final package = buildSampleFractionsPackage();
    final legacyJson = {
      'schemaVersion': 1,
      'id': 'legacy-revision',
      'packageId': package.manifest.packageId,
      'courseId': package.course.id,
      'createdAt': DateTime.utc(2026, 7, 13).toIso8601String(),
      'summary': 'Legacy revision',
      'course': package.course.copyWith(title: 'Legacy title').toJson(),
    };
    final revision = CourseRevision.fromJson(legacyJson);

    expect(revision.hasCompletePackageSnapshot, isFalse);
    final restored = CourseRevisionRepository().buildRestoredPackage(
      current: package,
      revision: revision,
    );
    expect(restored.course.title, 'Legacy title');
    expect(restored.manifest, same(package.manifest));
    expect(restored.assetBytes, same(package.assetBytes));
  });

  test(
    'no-op mutations are ignored and history survives repository restart',
    () async {
      final store = MemoryCourseRevisionStore();
      final previous = buildSampleFractionsPackage();
      final next = _withTitle(previous, 'Equivalent Fractions');
      final repository = CourseRevisionRepository(store: store);

      expect(
        await repository.recordMutation(previous: previous, next: previous),
        isNull,
      );
      await repository.recordMutation(previous: previous, next: next);

      final restoredRepository = CourseRevisionRepository(store: store);
      final restored = restoredRepository.historyFor(
        packageId: previous.manifest.packageId,
        courseId: previous.course.id,
      );
      expect(restored.map((revision) => revision.course.title), [
        'Equivalent Fractions',
        'Fractions',
      ]);
    },
  );

  test(
    'restore preserves old history and appends the restored result',
    () async {
      var minute = 0;
      final repository = CourseRevisionRepository(
        clock: () => DateTime.utc(2026, 7, 13, 10, minute++),
      );
      final original = buildSampleFractionsPackage();
      final changed = _withTitle(original, 'Equivalent Fractions');
      await repository.recordMutation(previous: original, next: changed);
      final originalRevision = repository
          .historyFor(
            packageId: original.manifest.packageId,
            courseId: original.course.id,
          )
          .last;

      final restored = repository.buildRestoredPackage(
        current: changed,
        revision: originalRevision,
      );
      await repository.recordMutation(
        previous: changed,
        next: restored,
        summary: 'Restored original version',
      );

      final history = repository.historyFor(
        packageId: original.manifest.packageId,
        courseId: original.course.id,
      );
      expect(history, hasLength(3));
      expect(history.first.summary, 'Restored original version');
      expect(history.first.course.title, 'Fractions');
      expect(history.last.id, originalRevision.id);
    },
  );

  test('history is bounded per course and across all courses', () async {
    var minute = 0;
    final repository = CourseRevisionRepository(
      clock: () => DateTime.utc(2026, 7, 13, 12, minute++),
      maxRevisionsPerCourse: 3,
      maxTotalRevisions: 4,
    );
    var first = buildSampleFractionsPackage();
    for (var index = 1; index <= 4; index++) {
      final next = _withTitle(first, 'Fractions $index');
      await repository.recordMutation(previous: first, next: next);
      first = next;
    }
    final second = _withIdentity(
      buildSampleFractionsPackage(),
      packageId: 'geometry-package',
      courseId: 'geometry-course',
    );
    await repository.recordMutation(
      previous: second,
      next: _withTitle(second, 'Geometry Updated'),
    );

    expect(
      repository.historyFor(
        packageId: first.manifest.packageId,
        courseId: first.course.id,
      ),
      hasLength(2),
    );
    expect(
      repository.historyFor(
        packageId: second.manifest.packageId,
        courseId: second.course.id,
      ),
      hasLength(2),
    );
  });

  test('sample packages cannot gain revisions or be restored', () async {
    final repository = CourseRevisionRepository();
    final sample = buildSampleFractionsPackage().copyWith(
      manifest: buildSampleFractionsPackage().manifest.copyWith(
        status: LearnPackageStatus.sample,
      ),
    );
    final changed = _withTitle(sample, 'Changed Sample');

    expect(
      await repository.recordMutation(previous: sample, next: changed),
      isNull,
    );
    final unrelatedRevision = CourseRevision(
      id: 'revision-1',
      packageId: sample.manifest.packageId,
      courseId: sample.course.id,
      createdAt: DateTime.utc(2026, 7, 13),
      summary: 'Initial saved version',
      course: sample.course,
    );
    expect(
      () => repository.buildRestoredPackage(
        current: sample,
        revision: unrelatedRevision,
      ),
      throwsStateError,
    );
  });

  test(
    'shared preferences store skips corrupt entries and invalid payloads',
    () async {
      SharedPreferences.setMockInitialValues({
        SharedPreferencesCourseRevisionStore.storageKey: '{not-json',
      });
      var preferences = await SharedPreferences.getInstance();
      var store = SharedPreferencesCourseRevisionStore(preferences);
      expect(store.loadRevisions(), isEmpty);

      final package = buildSampleFractionsPackage();
      final revision = CourseRevision(
        id: 'revision-1',
        packageId: package.manifest.packageId,
        courseId: package.course.id,
        createdAt: DateTime.utc(2026, 7, 13),
        summary: 'Initial saved version',
        course: package.course,
      );
      SharedPreferences.setMockInitialValues({
        SharedPreferencesCourseRevisionStore.storageKey: jsonEncode({
          'schemaVersion': 1,
          'revisions': [
            revision.toJson(),
            {'broken': true},
          ],
        }),
      });
      preferences = await SharedPreferences.getInstance();
      store = SharedPreferencesCourseRevisionStore(preferences);

      expect(store.loadRevisions().single.id, revision.id);
    },
  );
}

class _FailingCourseRevisionStore implements CourseRevisionStore {
  @override
  List<CourseRevision> loadRevisions() => const [];

  @override
  Future<void> saveRevisions(List<CourseRevision> revisions) {
    throw StateError('revision persistence failed');
  }
}

LearnPackage _withTitle(LearnPackage package, String title) {
  return package.copyWith(course: package.course.copyWith(title: title));
}

LearnPackage _withIdentity(
  LearnPackage package, {
  required String packageId,
  required String courseId,
}) {
  return package.copyWith(
    manifest: package.manifest.copyWith(packageId: packageId),
    course: package.course.copyWith(id: courseId),
  );
}

LearnPackage _withSourceAsset(
  LearnPackage package, {
  required String path,
  required List<int> bytes,
}) {
  final source = SourceMaterial(
    id: 'source-image',
    kind: SourceMaterialKind.image,
    name: 'Source image',
    assetPath: path,
  );
  return package.copyWith(
    manifest: package.manifest.copyWith(
      assets: [
        LearnAsset(path: path, mediaType: 'image/png', description: 'Source'),
      ],
    ),
    course: package.course.copyWith(sourceMaterials: [source]),
    assetBytes: {path: List<int>.from(bytes)},
  );
}
