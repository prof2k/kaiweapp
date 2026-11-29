import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/data/repositories/learn_package_repository.dart';
import 'package:kaiwe/data/repositories/learn_package_store.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/learn_asset.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/sample/flagship_sample_packages.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/domain/services/learn_validator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'failed package persistence leaves the previous course in memory',
    () async {
      final package = buildSampleFractionsPackage();
      final store = _FailingLearnPackageStore(package);
      final repository = LearnPackageRepository(store: store);
      final updated = package.copyWith(
        course: package.course.copyWith(title: 'Unsaved title'),
      );

      await expectLater(repository.savePackage(updated), throwsStateError);

      expect(repository.packages.single.course.title, package.course.title);
    },
  );

  test('addPackage appends new draft courses to the list', () async {
    final repository = LearnPackageRepository();
    final initialCount = repository.packages.length;
    final course = buildSampleFractionsPackage(
      title: 'Plant Growth',
      subject: 'Basic Science',
      grade: 'Primary 5',
      curriculum: 'UBE Basic Education',
    );

    await repository.addPackage(course);

    expect(repository.packages, hasLength(initialCount + 1));
    expect(repository.packages.last.course.title, 'Plant Growth');
    expect(repository.currentPackage.course.title, 'Plant Growth');
  });

  test(
    'savePackage updates an existing package instead of replacing the list',
    () async {
      final repository = LearnPackageRepository();
      final course = buildSampleFractionsPackage(
        title: 'Plant Growth',
        subject: 'Basic Science',
        grade: 'Primary 5',
        curriculum: 'UBE Basic Education',
      );
      await repository.addPackage(course);

      final updated = course.copyWith(
        course: course.course.copyWith(title: 'Plant Growth Updated'),
      );
      await repository.savePackage(updated);

      expect(repository.packages, hasLength(1));
      expect(repository.packages.last.course.title, 'Plant Growth Updated');
      expect(
        repository.packages.where(
          (item) => item.manifest.packageId == course.manifest.packageId,
        ),
        hasLength(1),
      );
    },
  );

  test('persists saved packages through the package store', () async {
    final store = MemoryLearnPackageStore();
    final repository = LearnPackageRepository(store: store);
    final course = buildSampleFractionsPackage(
      title: 'Plant Growth',
      subject: 'Basic Science',
      grade: 'Primary 5',
      curriculum: 'UBE Basic Education',
    );

    await repository.addPackage(course);

    final restored = LearnPackageRepository(store: store);
    expect(restored.packages.map((item) => item.course.title), [
      'Plant Growth',
    ]);
  });

  test('bundled sample packages appear without being persisted', () async {
    final store = MemoryLearnPackageStore();
    final repository = LearnPackageRepository(
      store: store,
      samplePackages: flagshipSamplePackages,
    );

    expect(repository.packages, hasLength(3));
    expect(
      repository.packages.every(
        (package) => package.manifest.status.name == 'sample',
      ),
      isTrue,
    );

    final restored = LearnPackageRepository(store: store);
    expect(restored.packages, isEmpty);
  });

  test('user packages persist separately from bundled samples', () async {
    final store = MemoryLearnPackageStore();
    final repository = LearnPackageRepository(
      store: store,
      samplePackages: flagshipSamplePackages,
    );
    final course = buildSampleFractionsPackage(
      title: 'Plant Growth',
      subject: 'Basic Science',
      grade: 'Primary 5',
      curriculum: 'UBE Basic Education',
    );

    await repository.addPackage(course);

    expect(repository.packages, hasLength(4));
    expect(repository.packages.last.course.title, 'Plant Growth');

    final restored = LearnPackageRepository(
      store: store,
      samplePackages: flagshipSamplePackages,
    );
    expect(restored.packages, hasLength(4));
    expect(restored.packages.last.course.title, 'Plant Growth');
  });

  test(
    'sample packages save local teacher edits as sample overrides',
    () async {
      final store = MemoryLearnPackageStore();
      final sample = flagshipSamplePackages.first;
      final repository = LearnPackageRepository(
        store: store,
        samplePackages: [sample],
      );

      await repository.savePackage(
        sample.copyWith(
          course: sample.course.copyWith(title: 'Changed Sample'),
        ),
      );

      expect(repository.packages, hasLength(1));
      expect(repository.samplePackages.single.course.title, 'Changed Sample');
      expect(
        repository.samplePackages.single.manifest.status,
        LearnPackageStatus.sample,
      );

      final restored = LearnPackageRepository(
        store: store,
        samplePackages: [sample],
      );
      expect(restored.samplePackages.single.course.title, 'Changed Sample');
      expect(
        restored.samplePackages.single.manifest.status,
        LearnPackageStatus.sample,
      );
    },
  );

  test(
    'a sample promoted to draft moves into teacher courses and persists',
    () async {
      final store = MemoryLearnPackageStore();
      final sample = flagshipSamplePackages.first;
      final repository = LearnPackageRepository(
        store: store,
        samplePackages: [sample],
      );
      final draft = sample.copyWith(
        manifest: sample.manifest.copyWith(status: LearnPackageStatus.draft),
        course: sample.course.copyWith(title: 'My Pattern Course'),
      );

      await repository.savePackage(draft);

      expect(repository.samplePackages, isEmpty);
      expect(repository.userPackages.single.course.title, 'My Pattern Course');
      expect(
        repository.userPackages.single.manifest.status,
        LearnPackageStatus.draft,
      );
      expect(repository.packages, hasLength(1));

      final restored = LearnPackageRepository(
        store: store,
        samplePackages: [sample],
      );
      expect(restored.samplePackages, isEmpty);
      expect(restored.userPackages.single.course.title, 'My Pattern Course');
      expect(
        restored.userPackages.single.manifest.status,
        LearnPackageStatus.draft,
      );
    },
  );

  test(
    'deleting a promoted sample draft restores the bundled sample',
    () async {
      final store = MemoryLearnPackageStore();
      final sample = flagshipSamplePackages.first;
      final repository = LearnPackageRepository(
        store: store,
        samplePackages: [sample],
      );
      final draft = sample.copyWith(
        manifest: sample.manifest.copyWith(status: LearnPackageStatus.draft),
      );
      await repository.savePackage(draft);

      await repository.deletePackage(sample.manifest.packageId);

      expect(repository.userPackages, isEmpty);
      expect(
        repository.samplePackages.single.course.title,
        sample.course.title,
      );

      final restored = LearnPackageRepository(
        store: store,
        samplePackages: [sample],
      );
      expect(restored.userPackages, isEmpty);
      expect(restored.samplePackages.single.course.title, sample.course.title);
    },
  );

  test('sample package deletion hides bundled samples locally', () async {
    final store = MemoryLearnPackageStore();
    final sample = flagshipSamplePackages.first;
    final repository = LearnPackageRepository(
      store: store,
      samplePackages: [sample],
    );

    await repository.deletePackage(sample.manifest.packageId);

    expect(repository.packages, isEmpty);
    expect(repository.samplePackages, isEmpty);

    final restored = LearnPackageRepository(
      store: store,
      samplePackages: [sample],
    );
    expect(restored.packages, isEmpty);
    expect(restored.samplePackages, isEmpty);
  });

  test('deletePackage removes local package and persists the change', () async {
    final store = MemoryLearnPackageStore();
    final repository = LearnPackageRepository(store: store);
    final course = buildSampleFractionsPackage(
      title: 'Plant Growth',
      subject: 'Basic Science',
      grade: 'Primary 5',
      curriculum: 'UBE Basic Education',
    );
    await repository.addPackage(course);

    await repository.deletePackage(course.manifest.packageId);

    expect(repository.packages, isEmpty);
    final restored = LearnPackageRepository(store: store);
    expect(restored.packages, isEmpty);
  });

  test('deletePackage can remove the final local package', () async {
    final package = buildSampleFractionsPackage();
    final store = MemoryLearnPackageStore([package]);
    final repository = LearnPackageRepository(store: store);

    await repository.deletePackage(package.manifest.packageId);

    expect(repository.packages, isEmpty);
    final restored = LearnPackageRepository(store: store);
    expect(restored.packages, isEmpty);
  });

  test('shared preferences store recovers from corrupt package data', () {
    SharedPreferences.setMockInitialValues({
      'kaiwe.learn.packages': ['not-base64'],
    });

    return SharedPreferences.getInstance().then((preferences) {
      final store = SharedPreferencesLearnPackageStore(preferences);
      final repository = LearnPackageRepository(store: store);

      expect(repository.packages, isEmpty);
    });
  });

  test('shared preferences store loads valid encoded packages', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final store = SharedPreferencesLearnPackageStore(preferences);
    final package = buildSampleFractionsPackage();

    await store.savePackages([package]);

    final restored = LearnPackageRepository(store: store);
    expect(restored.packages.single.course.title, package.course.title);
  });

  test(
    'shared preferences store normalizes older duplicate ids on save',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final store = SharedPreferencesLearnPackageStore(preferences);
      final package = buildSampleFractionsPackage();
      final invalidPackage = package.copyWith(
        course: package.course.copyWith(
          lessons: const [
            LessonDraft(
              id: 'lesson-duplicate-ids',
              title: 'Duplicate ids',
              blocks: [
                LessonBlock(
                  id: 'duplicate-quiz',
                  type: LessonBlockType.multipleChoice,
                  question: QuestionBlock(
                    id: 'duplicate-quiz',
                    question: 'Pick the correct answer.',
                    options: ['Correct', 'Incorrect'],
                    correctIndex: 0,
                    hint: 'Read both options.',
                  ),
                ),
              ],
            ),
          ],
        ),
      );

      await store.savePackages([invalidPackage]);

      final restored = store.loadPackages()!.single;
      final quiz = restored.course.lessons.single.blocks.single;
      expect(quiz.question!.id, isNot(quiz.id));
      expect(
        const LearnValidator()
            .validate(restored, level: LearnValidationLevel.export)
            .isValid,
        isTrue,
      );
    },
  );

  test('persists source materials and attached source assets', () async {
    final store = MemoryLearnPackageStore();
    final repository = LearnPackageRepository(store: store);
    final course = buildSampleFractionsPackage(
      title: 'Plant Growth',
      subject: 'Basic Science',
      grade: 'Primary 5',
      curriculum: 'UBE Basic Education',
    );
    final withSource = course.copyWith(
      manifest: course.manifest.copyWith(
        assets: const [
          LearnAsset(
            path: 'assets/sources/source-1-notes.txt',
            mediaType: 'text/plain',
            description: 'Teacher notes',
          ),
        ],
      ),
      course: course.course.copyWith(
        sourceMaterials: const [
          SourceMaterial(
            id: 'source-1',
            kind: SourceMaterialKind.file,
            name: 'notes.txt',
            assetPath: 'assets/sources/source-1-notes.txt',
            extractedText: 'Plants need water.',
          ),
        ],
      ),
      assetBytes: const {
        'assets/sources/source-1-notes.txt': [80, 108, 97, 110, 116, 115],
      },
    );

    await repository.addPackage(withSource);

    final restored = LearnPackageRepository(store: store);
    final restoredCourse = restored.packages.last;
    expect(
      restoredCourse.course.sourceMaterials.single.extractedText,
      'Plants need water.',
    );
    expect(restoredCourse.assetBytes['assets/sources/source-1-notes.txt'], [
      80,
      108,
      97,
      110,
      116,
      115,
    ]);
  });
}

class _FailingLearnPackageStore implements LearnPackageStore {
  _FailingLearnPackageStore(this.package);

  final LearnPackage package;

  @override
  Set<String> loadHiddenSamplePackageIds() => const {};

  @override
  List<LearnPackage> loadPackages() => [package];

  @override
  Future<void> saveHiddenSamplePackageIds(Set<String> packageIds) async {}

  @override
  Future<void> savePackages(List<LearnPackage> packages) {
    throw StateError('package persistence failed');
  }
}
