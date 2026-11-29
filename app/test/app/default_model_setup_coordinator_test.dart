import 'dart:async';

import 'package:flutter_gemma/flutter_gemma.dart' as gemma;
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/flutter_gemma_local_client.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/app/model_runtime/default_model_setup_coordinator.dart';
import 'package:kaiwe/app/model_runtime/litert_model_mounter.dart';
import 'package:kaiwe/app/model_runtime/model_download_manager.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';

void main() {
  test('downloads and activates the smallest Gemma model once', () async {
    var installCalls = 0;
    final manager = ModelDownloadManager(
      useWebModelStorage: true,
      webModelInstaller: ({required model, required onProgress}) async {
        installCalls += 1;
        onProgress(50);
        onProgress(100);
      },
    );
    final settings = ModelRuntimeSettingsRepository();
    final runtime = _TrackingRuntime();
    final coordinator = DefaultModelSetupCoordinator(
      downloadManager: manager,
      modelMounter: LiteRtModelMounter(
        settingsRepository: settings,
        runtime: runtime,
        useWebModelStorage: true,
      ),
      settingsRepository: settings,
      defaultModel: _model,
    );

    final outcomes = await Future.wait([
      coordinator.ensureInstalled(),
      coordinator.ensureInstalled(),
    ]);

    expect(outcomes, everyElement(DefaultModelSetupOutcome.ready));
    expect(installCalls, 1);
    expect(runtime.prepareCalls, 1);
    expect(manager.snapshotFor(_model).status, ModelDownloadStatus.downloaded);
    expect(settings.settings.provider, ModelProvider.liteRtLm);
    expect(settings.settings.allowNonLocalModels, isFalse);
    expect(settings.settings.selectedModelId, _model.id);
    expect(settings.settings.liteRtStatus, LiteRtRuntimeStatus.ready);
    expect(settings.settings.studioActiveModelId, 'local:${_model.id}');
    expect(settings.settings.playgroundActiveModelId, 'local:${_model.id}');
  });

  test('does not replace a model choice made by the user', () async {
    final manager = ModelDownloadManager(
      useWebModelStorage: true,
      webModelInstaller: ({required model, required onProgress}) async {
        onProgress(100);
      },
    );
    final settings = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.openRouter,
          allowNonLocalModels: true,
          studioActiveModelId: KaiweModelIds.openRouterStudio,
          playgroundActiveModelId: KaiweModelIds.openRouterPlayground,
        ),
      ),
    );
    final runtime = _TrackingRuntime();
    final coordinator = DefaultModelSetupCoordinator(
      downloadManager: manager,
      modelMounter: LiteRtModelMounter(
        settingsRepository: settings,
        runtime: runtime,
        useWebModelStorage: true,
      ),
      settingsRepository: settings,
      defaultModel: _model,
    );

    final outcome = await coordinator.ensureInstalled();

    expect(outcome, DefaultModelSetupOutcome.downloadedButNotActivated);
    expect(runtime.prepareCalls, 0);
    expect(settings.settings.provider, ModelProvider.openRouter);
    expect(settings.settings.selectedModelId, isEmpty);
    expect(
      settings.settings.studioActiveModelId,
      KaiweModelIds.openRouterStudio,
    );
  });

  test(
    'does not claim the default if the user chooses during mounting',
    () async {
      final manager = ModelDownloadManager(
        useWebModelStorage: true,
        webModelInstaller: ({required model, required onProgress}) async {
          onProgress(100);
        },
      );
      final settings = ModelRuntimeSettingsRepository();
      final prepareStarted = Completer<void>();
      final finishPrepare = Completer<void>();
      final runtime = _TrackingRuntime(
        prepareStarted: prepareStarted,
        finishPrepare: finishPrepare,
      );
      final coordinator = DefaultModelSetupCoordinator(
        downloadManager: manager,
        modelMounter: LiteRtModelMounter(
          settingsRepository: settings,
          runtime: runtime,
          useWebModelStorage: true,
        ),
        settingsRepository: settings,
        defaultModel: _model,
      );

      final setup = coordinator.ensureInstalled();
      await prepareStarted.future;
      await settings.saveSettings(
        settings.settings.copyWith(
          provider: ModelProvider.openRouter,
          allowNonLocalModels: true,
          studioActiveModelId: KaiweModelIds.openRouterStudio,
        ),
      );
      finishPrepare.complete();

      expect(await setup, DefaultModelSetupOutcome.downloadedButNotActivated);
      expect(settings.settings.provider, ModelProvider.openRouter);
      expect(settings.settings.allowNonLocalModels, isTrue);
      expect(
        settings.settings.studioActiveModelId,
        KaiweModelIds.openRouterStudio,
      );
      expect(settings.settings.selectedModelId, isEmpty);
    },
  );

  test('reports a background download failure without mounting', () async {
    final manager = ModelDownloadManager(
      useWebModelStorage: true,
      webModelInstaller: ({required model, required onProgress}) async {
        throw StateError('network unavailable');
      },
    );
    final settings = ModelRuntimeSettingsRepository();
    final runtime = _TrackingRuntime();
    final coordinator = DefaultModelSetupCoordinator(
      downloadManager: manager,
      modelMounter: LiteRtModelMounter(
        settingsRepository: settings,
        runtime: runtime,
        useWebModelStorage: true,
      ),
      settingsRepository: settings,
      defaultModel: _model,
    );

    final outcome = await coordinator.ensureInstalled();

    expect(outcome, DefaultModelSetupOutcome.downloadFailed);
    expect(runtime.prepareCalls, 0);
    expect(manager.snapshotFor(_model).status, ModelDownloadStatus.failed);
    expect(settings.settings.selectedModelId, isEmpty);
  });
}

const _model = DownloadableModel(
  id: 'gemma-4-e2b',
  name: 'Gemma 4 E2B',
  fileName: 'gemma-4-e2b-it-web.task',
  sizeBytes: 100,
  minimumRamGb: 1,
  description: 'Smallest Gemma 4 model.',
  capabilityLabel: 'Text',
  runtime: DownloadableModelRuntime.liteRtLmPackage,
  downloadUrl: 'https://example.com/gemma-4-e2b-it-web.task',
);

class _TrackingRuntime implements FlutterGemmaLocalRuntime {
  _TrackingRuntime({this.prepareStarted, this.finishPrepare});

  final Completer<void>? prepareStarted;
  final Completer<void>? finishPrepare;
  int prepareCalls = 0;

  @override
  Future<void> cancel() async {}

  @override
  Future<FlutterGemmaLocalCompletion> complete({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required String systemPrompt,
    required String prompt,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
    required List<InferenceTool> tools,
    required String? toolChoice,
    List<InferenceAttachment> attachments = const [],
  }) async {
    return const FlutterGemmaLocalCompletion(text: 'ready');
  }

  @override
  Future<FlutterGemmaLocalStatus> prepareModel({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
  }) async {
    prepareCalls += 1;
    prepareStarted?.complete();
    await finishPrepare?.future;
    return const FlutterGemmaLocalStatus(
      ready: true,
      status: 'ready',
      message: 'Gemma is ready.',
    );
  }

  @override
  Stream<FlutterGemmaLocalStreamChunk> stream({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required String systemPrompt,
    required String prompt,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
    required List<InferenceTool> tools,
    required String? toolChoice,
    List<InferenceAttachment> attachments = const [],
  }) async* {
    yield const FlutterGemmaLocalStreamChunk(textDelta: '', done: true);
  }
}
