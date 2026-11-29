import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:kaiwe/app/privacy/local_app_data_service.dart';
import 'package:kaiwe/data/repositories/course_revision_repository.dart';
import 'package:kaiwe/data/repositories/draft_editor_progress_store.dart';
import 'package:kaiwe/data/repositories/learn_package_repository.dart';
import 'package:kaiwe/data/repositories/learn_package_store.dart';
import 'package:kaiwe/data/repositories/playground_progress_store.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/sample/flagship_sample_packages.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('deletes app-owned local data and restores bundled samples', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final packageStore = MemoryLearnPackageStore();
    final sample = flagshipSamplePackages.first;
    final packages = LearnPackageRepository(
      store: packageStore,
      samplePackages: [sample],
    );
    final userPackage = buildSampleFractionsPackage().copyWith(
      manifest: buildSampleFractionsPackage().manifest.copyWith(
        packageId: 'user-package',
        status: LearnPackageStatus.draft,
      ),
      course: buildSampleFractionsPackage().course.copyWith(id: 'user-course'),
    );
    await packages.addPackage(userPackage);
    await packages.savePackage(
      sample.copyWith(course: sample.course.copyWith(title: 'Edited sample')),
    );
    await packages.deletePackage(sample.manifest.packageId);
    packages.rememberExportPath('/outside-kaiwe/exported.learn');

    final revisions = CourseRevisionRepository();
    await revisions.recordMutation(
      previous: userPackage,
      next: userPackage.copyWith(
        course: userPackage.course.copyWith(title: 'Revised course'),
      ),
    );
    final draftProgress = MemoryDraftEditorProgressStore();
    await draftProgress.saveProgress(
      const DraftEditorProgress(
        packageId: 'user-package',
        currentStep: 3,
        maxUnlockedStep: 3,
        completedSteps: {1, 2},
      ),
    );
    final playgroundProgress = SharedPreferencesPlaygroundProgressStore(
      preferencesLoader: () async => preferences,
    );
    const progressIdentity = PlaygroundProgressIdentity(
      packageId: 'user-package',
      courseId: 'user-course',
      contentFingerprint: 'revision-a',
    );
    final progressCourse = PlaygroundProgressCourse(
      identity: progressIdentity,
      lessons: [
        PlaygroundLessonDefinition(
          lessonId: 'lesson-a',
          blockIds: const {'block-a'},
        ),
      ],
    );
    await playgroundProgress.saveProgress(
      PlaygroundProgressSnapshot(
        identity: progressIdentity,
        understoodLessonIds: const {'lesson-a'},
      ),
    );
    final modelSettings = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.openRouter,
          selectedModelId: 'cloud-model',
          openRouterApiKey: 'sk-or-secret',
          liteRtModelPath: '/models/local.litertlm',
        ),
      ),
    );
    final service = LocalAppDataService(
      packageRepository: packages,
      courseRevisionRepository: revisions,
      draftEditorProgressStore: draftProgress,
      modelRuntimeSettingsRepository: modelSettings,
      clearPlaygroundProgress: playgroundProgress.clearAllProgress,
    );

    await service.deleteLocalAppData();

    expect(packages.userPackages, isEmpty);
    expect(packages.samplePackages.single.course.title, sample.course.title);
    expect(packages.lastExportPath, isNull);
    final restoredPackages = LearnPackageRepository(
      store: packageStore,
      samplePackages: [sample],
    );
    expect(restoredPackages.userPackages, isEmpty);
    expect(restoredPackages.samplePackages, hasLength(1));
    expect(
      revisions.historyFor(
        packageId: userPackage.manifest.packageId,
        courseId: userPackage.course.id,
      ),
      isEmpty,
    );
    expect(draftProgress.loadProgress('user-package').currentStep, 1);
    expect(await playgroundProgress.loadProgress(progressCourse), isNull);
    expect(modelSettings.settings.provider, ModelProvider.auto);
    expect(modelSettings.settings.selectedModelId, isEmpty);
    expect(modelSettings.settings.openRouterApiKey, isEmpty);
    expect(modelSettings.settings.liteRtModelPath, isEmpty);
  });
}
