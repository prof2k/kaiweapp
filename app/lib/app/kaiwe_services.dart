import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ai/inference/apple_foundation_models_client.dart';
import '../ai/inference/apple_inference_client.dart';
import '../ai/inference/cactus_gemma_client.dart';
import '../ai/inference/cerebras_inference_client.dart';
import '../ai/inference/firebase_ai_client.dart';
import '../ai/inference/flutter_gemma_local_client.dart';
import '../ai/inference/inference_client.dart';
import '../ai/inference/inference_router.dart';
import '../ai/inference/ollama_gemma_client.dart';
import '../ai/inference/openrouter_gemma_client.dart';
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
import 'model_runtime/default_model_setup_coordinator.dart';
import 'model_runtime/kaiwe_model_catalog.dart';
import 'model_runtime/litert_model_mounter.dart';
import 'model_runtime/model_download_manager.dart';
import 'model_runtime/model_runtime_settings.dart';
import 'privacy/local_app_data_service.dart';
import 'user/kaiwe_user_profile_repository.dart';
import 'user/kaiwe_user_profile_store.dart';

class KaiweServices {
  KaiweServices({
    KaiweUserProfileStore? userProfileStore,
    ModelRuntimeSettingsStore? modelRuntimeSettingsStore,
    ModelDownloadStore? modelDownloadStore,
    FlutterGemmaLocalRuntime? localGemmaRuntime,
    InferenceRouter? inferenceRouter,
    this.useNativeFirebase = false,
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
    final localRuntime = localGemmaRuntime ?? PluginFlutterGemmaLocalRuntime();
    final FlutterGemmaNetworkModelInstaller? networkInstaller =
        localRuntime is FlutterGemmaNetworkModelInstaller
        ? localRuntime as FlutterGemmaNetworkModelInstaller
        : null;
    modelDownloadManager = ModelDownloadManager(
      store: modelDownloadStore ?? MemoryModelDownloadStore(),
      webModelInstaller: networkInstaller == null
          ? null
          : ({required model, required onProgress}) =>
                networkInstaller.installNetworkModel(
                  url: model.downloadUrl!,
                  modelId: model.id,
                  fileName: model.fileName,
                  onProgress: onProgress,
                ),
    );
    liteRtModelMounter = LiteRtModelMounter(
      settingsRepository: modelRuntimeSettingsRepository,
      runtime: localRuntime,
    );
    defaultModelSetupCoordinator = DefaultModelSetupCoordinator(
      downloadManager: modelDownloadManager,
      modelMounter: liteRtModelMounter,
      settingsRepository: modelRuntimeSettingsRepository,
      defaultModel: KaiweModelCatalog.smallestLocalModel,
    );
    final firebaseClient = inferenceRouter == null
        ? createFirebaseAIClient(
            allowCloud: () => modelRuntimeSettingsRepository
                .settings
                .allowFirebaseCloudInference,
          )
        : null;
    firebaseCloudConfigured = firebaseClient != null;
    usesFirebaseAI = firebaseCloudConfigured || useNativeFirebase;
    final localClient = FlutterGemmaLocalClient(
      settingsRepository: modelRuntimeSettingsRepository,
      runtime: localRuntime,
    );
    router =
        inferenceRouter ??
        (useNativeFirebase
            ? InferenceRouter(
                clients: [
                  AppleInferenceClient(
                    systemModel: const AppleFoundationModelsClient(),
                    downloadedModel: localClient,
                    cloudModel: firebaseClient,
                  ),
                ],
              )
            : null) ??
        (!usesFirebaseAI
            ? null
            : InferenceRouter(clients: [?firebaseClient])) ??
        InferenceRouter(
          clients: [
            localClient,
            OpenRouterGemmaClient(
              apiKeyLookup: () =>
                  modelRuntimeSettingsRepository.settings.openRouterApiKey,
              modelLookup: (request) => modelRuntimeSettingsRepository.settings
                  .providerModelIdForPurpose(request.purpose),
            ),
            CerebrasInferenceClient(
              apiKeyLookup: () =>
                  modelRuntimeSettingsRepository.settings.cerebrasApiKey,
              modelLookup: (request) => modelRuntimeSettingsRepository.settings
                  .providerModelIdForPurpose(request.purpose),
            ),
            const CactusGemmaClient(),
            const OllamaGemmaClient(),
          ],
          preferredRouteForRequest: (request) => modelRuntimeSettingsRepository
              .settings
              .routeForPurpose(request.purpose),
          allowFallback: () =>
              modelRuntimeSettingsRepository.settings.liteRtConfigured,
          fallbackRouteAllowed: (route) =>
              route == InferenceRoute.liteRtLmLocal ||
              route == InferenceRoute.cactusLocal ||
              route == InferenceRoute.ollamaLocal,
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
    final services = KaiweServices(
      userProfileStore: SharedPreferencesUserProfileStore(preferences),
      modelRuntimeSettingsStore: modelRuntimeSettingsStore,
      modelDownloadStore: SharedPreferencesModelDownloadStore(preferences),
      learnPackageStore: learnPackageStore,
      courseRevisionStore: SharedPreferencesCourseRevisionStore(preferences),
      draftEditorProgressStore: SharedPreferencesDraftEditorProgressStore(
        preferences,
      ),
      useNativeFirebase:
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.iOS),
      samplePackages: samplePackages,
    );
    unawaited(services._startPlatformModelSetup());
    return services;
  }

  Future<void> _startPlatformModelSetup() async {
    if (usesFirebaseAI &&
        !kIsWeb &&
        await const AppleFoundationModelsClient().isAvailable) {
      return;
    }
    startDefaultModelSetup();
  }

  void startDefaultModelSetup() {
    if (kIsWeb && usesFirebaseAI) return;
    unawaited(defaultModelSetupCoordinator.ensureInstalled());
  }

  final KaiweUserProfileRepository userProfileRepository;
  final ModelRuntimeSettingsRepository modelRuntimeSettingsRepository;
  late final ModelDownloadManager modelDownloadManager;
  late final LiteRtModelMounter liteRtModelMounter;
  late final DefaultModelSetupCoordinator defaultModelSetupCoordinator;
  final LearnPackageRepository repository;
  final CourseRevisionRepository courseRevisionRepository;
  final DraftEditorProgressStore draftEditorProgressStore;
  late final LocalAppDataService localAppDataService;
  final LearnFileService fileService;
  final AiEditActionApplier actionApplier;
  final bool useNativeFirebase;
  late final bool usesFirebaseAI;
  late final bool firebaseCloudConfigured;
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
