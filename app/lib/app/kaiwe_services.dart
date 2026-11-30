import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ai/inference/apple_foundation_models_client.dart';
import '../ai/inference/apple_inference_client.dart';
import '../ai/inference/firebase_ai_client.dart';
import '../ai/inference/inference_router.dart';
import '../ai/services/course_edit_service.dart';
import '../ai/services/course_generation_service.dart';
import '../ai/services/tutor_service.dart';
import '../data/repositories/course_revision_repository.dart';
import '../data/repositories/course_revision_store.dart';
import '../data/repositories/draft_editor_progress_store.dart';
import '../data/repositories/learn_package_repository.dart';
import '../data/repositories/learn_package_store.dart';
import '../data/repositories/learn_package_store_loader.dart';
import '../data/services/learn_file_service.dart';
import '../domain/models/learn_package.dart';
import '../domain/sample/default_sample_course_assets.dart';
import '../domain/services/ai_edit_action_applier.dart';
import 'model_runtime/model_runtime_settings.dart';
import 'privacy/local_app_data_service.dart';
import 'user/kaiwe_user_profile_repository.dart';
import 'user/kaiwe_user_profile_store.dart';

class KaiweServices {
  KaiweServices({
    KaiweUserProfileStore? userProfileStore,
    ModelRuntimeSettingsStore? modelRuntimeSettingsStore,
    InferenceRouter? inferenceRouter,
    LearnPackageStore? learnPackageStore,
    CourseRevisionStore? courseRevisionStore,
    DraftEditorProgressStore? draftEditorProgressStore,
    List<LearnPackage> samplePackages = const [],
  }) : userProfileRepository = KaiweUserProfileRepository(
         store: userProfileStore ?? MemoryUserProfileStore(),
       ),
       modelRuntimeSettingsRepository = ModelRuntimeSettingsRepository(
         store: modelRuntimeSettingsStore ?? MemoryModelRuntimeSettingsStore(),
       ),
       repository = LearnPackageRepository(
         store: learnPackageStore,
         samplePackages: samplePackages,
       ),
       courseRevisionRepository = CourseRevisionRepository(
         store: courseRevisionStore,
       ),
       draftEditorProgressStore =
           draftEditorProgressStore ?? MemoryDraftEditorProgressStore(),
       fileService = const LearnFileService(),
       actionApplier = const AiEditActionApplier() {
    localAppDataService = LocalAppDataService(
      packageRepository: repository,
      courseRevisionRepository: courseRevisionRepository,
      draftEditorProgressStore: this.draftEditorProgressStore,
      modelRuntimeSettingsRepository: modelRuntimeSettingsRepository,
    );
    bool allowCloud() =>
        modelRuntimeSettingsRepository.settings.allowFirebaseCloudInference;
    final firebaseClient = inferenceRouter == null
        ? createFirebaseAIClient(allowCloud: allowCloud)
        : null;
    final useAppleModels =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.iOS);
    router =
        inferenceRouter ??
        InferenceRouter(
          clients: [
            if (useAppleModels)
              AppleInferenceClient(
                systemModel: const AppleFoundationModelsClient(),
                cloudModel: firebaseClient,
                allowCloud: allowCloud,
              )
            else
              ?firebaseClient,
          ],
        );
    generationService = CourseGenerationService(router: router);
    editService = CourseEditService(router: router);
    tutorService = TutorService(router: router);
  }

  static Future<KaiweServices> load() async {
    final preferences = await SharedPreferences.getInstance();
    final samplePackages = await DefaultSampleCourseAssets.load();
    final modelRuntimeSettingsStore =
        await SharedPreferencesModelRuntimeSettingsStore.load(preferences);
    final learnPackageStore = await loadLearnPackageStore(preferences);
    return KaiweServices(
      userProfileStore: SharedPreferencesUserProfileStore(preferences),
      modelRuntimeSettingsStore: modelRuntimeSettingsStore,
      learnPackageStore: learnPackageStore,
      courseRevisionStore: SharedPreferencesCourseRevisionStore(preferences),
      draftEditorProgressStore: SharedPreferencesDraftEditorProgressStore(
        preferences,
      ),
      samplePackages: samplePackages,
    );
  }

  final KaiweUserProfileRepository userProfileRepository;
  final ModelRuntimeSettingsRepository modelRuntimeSettingsRepository;
  final LearnPackageRepository repository;
  final CourseRevisionRepository courseRevisionRepository;
  final DraftEditorProgressStore draftEditorProgressStore;
  late final LocalAppDataService localAppDataService;
  final LearnFileService fileService;
  final AiEditActionApplier actionApplier;
  late final InferenceRouter router;
  late final CourseGenerationService generationService;
  late final CourseEditService editService;
  late final TutorService tutorService;
}

class KaiweScope extends InheritedWidget {
  const KaiweScope({required this.services, required super.child, super.key});

  final KaiweServices services;

  static KaiweServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<KaiweScope>();
    assert(scope != null, 'KaiweScope was not found in the widget tree.');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(KaiweScope oldWidget) =>
      services != oldWidget.services;
}
