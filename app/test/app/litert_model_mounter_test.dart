import 'dart:io';

import 'package:flutter_gemma/flutter_gemma.dart' as gemma;
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/flutter_gemma_local_client.dart';
import 'package:kaiwe/app/model_runtime/litert_model_mounter.dart';
import 'package:kaiwe/app/model_runtime/model_download_manager.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:kaiwe/data/services/model_artifact_integrity_service.dart';

void main() {
  test(
    'selecting a LiteRT-LM package prepares the Flutter Gemma runtime',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'kaiwe-litert-test',
      );
      addTearDown(() => tempDir.delete(recursive: true));
      final modelFile = File('${tempDir.path}/gemma.litertlm');
      await modelFile.writeAsBytes([1, 2, 3]);
      final repository = ModelRuntimeSettingsRepository();
      final runtime = _TrackingRuntime();
      final mounter = LiteRtModelMounter(
        settingsRepository: repository,
        runtime: runtime,
      );

      final status = await mounter.mountDownloadedModel(
        model: _liteRtLmModel,
        snapshot: ModelDownloadSnapshot(
          status: ModelDownloadStatus.downloaded,
          totalBytes: 3,
          localPath: modelFile.path,
        ),
      );

      expect(status, LiteRtRuntimeStatus.ready);
      expect(runtime.prepareCalls, 1);
      expect(runtime.lastModelType, gemma.ModelType.gemmaIt);
      expect(runtime.lastFileType, gemma.ModelFileType.litertlm);
      expect(repository.settings.provider, ModelProvider.liteRtLm);
      expect(repository.settings.selectedModelId, _liteRtLmModel.id);
      expect(repository.settings.liteRtModelPath, modelFile.path);
      expect(repository.settings.liteRtStatus, LiteRtRuntimeStatus.ready);
    },
  );

  test('tflite models still use interpreter mounting', () async {
    final tempDir = await Directory.systemTemp.createTemp('kaiwe-tflite-test');
    addTearDown(() => tempDir.delete(recursive: true));
    final modelFile = File('${tempDir.path}/gemma.tflite');
    await modelFile.writeAsBytes([1, 2, 3]);
    final repository = ModelRuntimeSettingsRepository();
    final runtime = _TrackingRuntime();
    final mounter = LiteRtModelMounter(
      settingsRepository: repository,
      runtime: runtime,
    );

    final status = await mounter.mountDownloadedModel(
      model: _tfliteModel,
      snapshot: ModelDownloadSnapshot(
        status: ModelDownloadStatus.downloaded,
        totalBytes: 3,
        localPath: modelFile.path,
      ),
    );

    expect(status, LiteRtRuntimeStatus.ready);
    expect(runtime.prepareCalls, 1);
    expect(runtime.lastFileType, gemma.ModelFileType.binary);
    expect(repository.settings.liteRtStatus, LiteRtRuntimeStatus.ready);
  });

  test('Flutter Gemma load failures are saved honestly', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'kaiwe-gemma-failed-test',
    );
    addTearDown(() => tempDir.delete(recursive: true));
    final modelFile = File('${tempDir.path}/gemma.litertlm');
    await modelFile.writeAsBytes([1, 2, 3]);
    final repository = ModelRuntimeSettingsRepository();
    final runtime = _TrackingRuntime(
      prepareStatus: const FlutterGemmaLocalStatus(
        ready: false,
        status: 'failed',
        message: 'Flutter Gemma could not load this model.',
      ),
    );
    final mounter = LiteRtModelMounter(
      settingsRepository: repository,
      runtime: runtime,
    );

    final status = await mounter.mountDownloadedModel(
      model: _liteRtLmModel,
      snapshot: ModelDownloadSnapshot(
        status: ModelDownloadStatus.downloaded,
        totalBytes: 3,
        localPath: modelFile.path,
      ),
    );

    expect(status, LiteRtRuntimeStatus.failed);
    expect(runtime.prepareCalls, 1);
    expect(repository.settings.provider, ModelProvider.liteRtLm);
    expect(repository.settings.selectedModelId, _liteRtLmModel.id);
    expect(repository.settings.liteRtModelPath, modelFile.path);
    expect(repository.settings.liteRtStatus, LiteRtRuntimeStatus.failed);
    expect(
      repository.settings.liteRtStatusMessage,
      'Flutter Gemma could not load this model.',
    );
  });

  test('mountDownloadedModel reports missing file honestly', () async {
    final repository = ModelRuntimeSettingsRepository();
    final mounter = LiteRtModelMounter(
      settingsRepository: repository,
      runtime: _TrackingRuntime(),
    );

    final status = await mounter.mountDownloadedModel(
      model: _liteRtLmModel,
      snapshot: const ModelDownloadSnapshot(
        status: ModelDownloadStatus.downloaded,
      ),
    );

    expect(status, LiteRtRuntimeStatus.modelMissing);
    expect(repository.settings.liteRtStatus, LiteRtRuntimeStatus.modelMissing);
  });

  test('browser model URLs mount without desktop file access', () async {
    final repository = ModelRuntimeSettingsRepository();
    final runtime = _TrackingRuntime();
    final mounter = LiteRtModelMounter(
      settingsRepository: repository,
      runtime: runtime,
      useWebModelStorage: true,
    );
    const source = 'https://example.com/gemma-test.litertlm?download=true';

    final status = await mounter.mountDownloadedModel(
      model: _liteRtLmModel,
      snapshot: const ModelDownloadSnapshot(
        status: ModelDownloadStatus.downloaded,
        totalBytes: 3,
        localPath: source,
      ),
    );

    expect(status, LiteRtRuntimeStatus.ready);
    expect(runtime.prepareCalls, 1);
    expect(runtime.lastFileType, gemma.ModelFileType.litertlm);
    expect(repository.settings.liteRtModelPath, source);
  });

  test('hash mismatch is rejected before runtime selection', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'kaiwe-litert-integrity-test',
    );
    addTearDown(() => tempDir.delete(recursive: true));
    final modelFile = File('${tempDir.path}/gemma.litertlm');
    await modelFile.writeAsBytes([1, 2, 4]);
    final repository = ModelRuntimeSettingsRepository();
    final runtime = _TrackingRuntime();
    final mounter = LiteRtModelMounter(
      settingsRepository: repository,
      runtime: runtime,
      integrityService: const ModelArtifactIntegrityService(
        manifests: {
          'gemma-test': ModelArtifactManifest(
            byteLength: 3,
            sha256:
                '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81',
          ),
        },
      ),
    );

    final status = await mounter.mountDownloadedModel(
      model: _liteRtLmModel,
      snapshot: ModelDownloadSnapshot(
        status: ModelDownloadStatus.downloaded,
        totalBytes: 3,
        localPath: modelFile.path,
      ),
    );

    expect(status, LiteRtRuntimeStatus.failed);
    expect(runtime.prepareCalls, 0);
    expect(repository.settings.provider, ModelProvider.auto);
    expect(repository.settings.selectedModelId, isEmpty);
    expect(repository.settings.liteRtModelPath, isEmpty);
    expect(repository.settings.liteRtStatusMessage, contains('SHA-256'));
  });
}

const _liteRtLmModel = DownloadableModel(
  id: 'gemma-test',
  name: 'Gemma Test',
  fileName: 'gemma-test.litertlm',
  sizeBytes: 3,
  minimumRamGb: 1,
  description: 'Test model',
  capabilityLabel: 'Text',
  runtime: DownloadableModelRuntime.liteRtLmPackage,
);

const _tfliteModel = DownloadableModel(
  id: 'gemma-tflite-test',
  name: 'Gemma TFLite Test',
  fileName: 'gemma-test.tflite',
  sizeBytes: 3,
  minimumRamGb: 1,
  description: 'Test model',
  capabilityLabel: 'Text',
  runtime: DownloadableModelRuntime.tfliteInterpreter,
);

class _TrackingRuntime implements FlutterGemmaLocalRuntime {
  _TrackingRuntime({
    this.prepareStatus = const FlutterGemmaLocalStatus(
      ready: true,
      status: 'ready',
      message: 'Mounted.',
    ),
  });

  final FlutterGemmaLocalStatus prepareStatus;
  int prepareCalls = 0;
  gemma.ModelType? lastModelType;
  gemma.ModelFileType? lastFileType;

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
    lastModelType = modelType;
    lastFileType = fileType;
    return prepareStatus;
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
    yield const FlutterGemmaLocalStreamChunk(textDelta: 'ready', done: false);
    yield const FlutterGemmaLocalStreamChunk(textDelta: '', done: true);
  }
}
