import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_gemma/flutter_gemma.dart' as gemma;

import '../../ai/inference/flutter_gemma_local_client.dart';
import '../../data/services/model_artifact_integrity_service.dart';
import 'model_download_manager.dart';
import 'model_runtime_settings.dart';

class LiteRtModelMounter extends ChangeNotifier {
  LiteRtModelMounter({
    required ModelRuntimeSettingsRepository settingsRepository,
    required FlutterGemmaLocalRuntime runtime,
    ModelArtifactIntegrityService integrityService =
        const ModelArtifactIntegrityService(),
    bool? useWebModelStorage,
  }) : _settingsRepository = settingsRepository,
       _runtime = runtime,
       _integrityService = integrityService,
       _useWebModelStorage = useWebModelStorage ?? kIsWeb;

  final ModelRuntimeSettingsRepository _settingsRepository;
  final FlutterGemmaLocalRuntime _runtime;
  final ModelArtifactIntegrityService _integrityService;
  final bool _useWebModelStorage;

  Future<LiteRtRuntimeStatus> mountDownloadedModel({
    required DownloadableModel model,
    required ModelDownloadSnapshot snapshot,
    bool activate = true,
  }) async {
    final modelPath = snapshot.localPath.trim();
    if (modelPath.isEmpty) {
      await _save(
        model: model,
        modelPath: modelPath,
        status: LiteRtRuntimeStatus.modelMissing,
        message: 'The downloaded model file could not be found.',
        activate: activate,
      );
      return LiteRtRuntimeStatus.modelMissing;
    }
    if (_useWebModelStorage) {
      final uri = Uri.tryParse(modelPath);
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        await _save(
          model: model,
          modelPath: modelPath,
          status: LiteRtRuntimeStatus.modelMissing,
          message: 'The browser model source could not be found.',
          activate: activate,
        );
        return LiteRtRuntimeStatus.modelMissing;
      }
    } else {
      final modelFile = File(modelPath);
      if (!modelFile.existsSync()) {
        await _save(
          model: model,
          modelPath: modelPath,
          status: LiteRtRuntimeStatus.modelMissing,
          message: 'The downloaded model file could not be found.',
          activate: activate,
        );
        return LiteRtRuntimeStatus.modelMissing;
      }
      try {
        await _integrityService.validateFile(
          modelId: model.id,
          file: modelFile,
          fallbackExpectedLength: snapshot.totalBytes,
        );
      } on ModelArtifactIntegrityException catch (error) {
        await _rejectIntegrity(
          model: model,
          modelPath: modelPath,
          error: error,
        );
        return LiteRtRuntimeStatus.failed;
      }
    }

    if (model.runtime == DownloadableModelRuntime.liteRtLmPackage) {
      await _save(
        model: model,
        modelPath: modelPath,
        status: LiteRtRuntimeStatus.loading,
        message: 'Preparing ${model.name} with Flutter Gemma...',
        activate: activate,
      );
      final status = await _runtime.prepareModel(
        modelPath: modelPath,
        modelType: _modelTypeFor(model),
        fileType: _fileTypeFor(modelPath),
        maxTokens: 8192,
        supportImage: model.capabilityLabel.toLowerCase().contains('image'),
        supportAudio: model.capabilityLabel.toLowerCase().contains('audio'),
      );
      final mapped = _mapStatus(status);
      await _save(
        model: model,
        modelPath: modelPath,
        status: mapped,
        message: status.message.isEmpty
            ? _defaultMessage(model: model, status: mapped)
            : status.message,
        activate: activate,
      );
      return mapped;
    }

    if (model.runtime == DownloadableModelRuntime.cloudOnly) {
      await _save(
        model: model,
        modelPath: modelPath,
        status: LiteRtRuntimeStatus.notConfigured,
        message: '${model.name} is available through cloud access.',
        activate: activate,
      );
      return LiteRtRuntimeStatus.notConfigured;
    }

    await _save(
      model: model,
      modelPath: modelPath,
      status: LiteRtRuntimeStatus.loading,
      message: 'Preparing ${model.name}...',
      activate: activate,
    );

    final status = await _runtime.prepareModel(
      modelPath: modelPath,
      modelType: _modelTypeFor(model),
      fileType: _fileTypeFor(modelPath),
      maxTokens: 8192,
      supportImage: model.capabilityLabel.toLowerCase().contains('image'),
      supportAudio: model.capabilityLabel.toLowerCase().contains('audio'),
    );
    final mapped = _mapStatus(status);
    await _save(
      model: model,
      modelPath: modelPath,
      status: mapped,
      message: status.message.isEmpty
          ? _defaultMessage(model: model, status: mapped)
          : status.message,
      activate: activate,
    );
    return mapped;
  }

  Future<void> cancel() => _runtime.cancel();

  Future<void> _rejectIntegrity({
    required DownloadableModel model,
    required String modelPath,
    required ModelArtifactIntegrityException error,
  }) async {
    final current = _settingsRepository.settings;
    final rejectedCurrentSelection =
        current.selectedModelId == model.id ||
        current.liteRtModelPath == modelPath;
    await _settingsRepository.saveSettings(
      current.copyWith(
        provider: rejectedCurrentSelection
            ? ModelProvider.auto
            : current.provider,
        selectedModelId: rejectedCurrentSelection
            ? ''
            : current.selectedModelId,
        liteRtModelPath: rejectedCurrentSelection
            ? ''
            : current.liteRtModelPath,
        liteRtStatus: rejectedCurrentSelection
            ? LiteRtRuntimeStatus.failed
            : current.liteRtStatus,
        liteRtStatusMessage: '${error.message} Download the model again.',
      ),
    );
    notifyListeners();
  }

  Future<void> _save({
    required DownloadableModel model,
    required String modelPath,
    required LiteRtRuntimeStatus status,
    required String message,
    required bool activate,
  }) async {
    final current = _settingsRepository.settings;
    await _settingsRepository.saveSettings(
      current.copyWith(
        provider: activate ? ModelProvider.liteRtLm : current.provider,
        selectedModelId: activate ? model.id : current.selectedModelId,
        liteRtModelPath: modelPath,
        liteRtStatus: status,
        liteRtStatusMessage: message,
      ),
    );
    notifyListeners();
  }

  LiteRtRuntimeStatus _mapStatus(FlutterGemmaLocalStatus status) {
    return switch (status.status) {
      'not_configured' => LiteRtRuntimeStatus.notConfigured,
      'model_missing' => LiteRtRuntimeStatus.modelMissing,
      'not_loaded' => LiteRtRuntimeStatus.notLoaded,
      'loading' => LiteRtRuntimeStatus.loading,
      'ready' => LiteRtRuntimeStatus.ready,
      'failed' => LiteRtRuntimeStatus.failed,
      'unsupported' => LiteRtRuntimeStatus.unsupported,
      _ =>
        status.ready ? LiteRtRuntimeStatus.ready : LiteRtRuntimeStatus.failed,
    };
  }

  gemma.ModelType _modelTypeFor(DownloadableModel model) {
    final id = model.id.toLowerCase();
    final fileName = model.fileName.toLowerCase();
    if (id.contains('gemma-4') || fileName.contains('gemma-4')) {
      return gemma.ModelType.gemma4;
    }
    return gemma.ModelType.gemmaIt;
  }

  gemma.ModelFileType _fileTypeFor(String modelPath) {
    final lower =
        Uri.tryParse(modelPath)?.path.toLowerCase() ?? modelPath.toLowerCase();
    if (lower.endsWith('.bin') || lower.endsWith('.tflite')) {
      return gemma.ModelFileType.binary;
    }
    if (lower.endsWith('.litertlm')) {
      return gemma.ModelFileType.litertlm;
    }
    return gemma.ModelFileType.task;
  }

  String _defaultMessage({
    required DownloadableModel model,
    required LiteRtRuntimeStatus status,
  }) {
    return switch (status) {
      LiteRtRuntimeStatus.ready => '${model.name} is loaded.',
      LiteRtRuntimeStatus.notConfigured => 'No model is selected.',
      LiteRtRuntimeStatus.modelMissing => 'The selected model file is missing.',
      LiteRtRuntimeStatus.notLoaded => '${model.name} is downloaded.',
      LiteRtRuntimeStatus.loading => 'Loading ${model.name}...',
      LiteRtRuntimeStatus.failed => 'Could not load ${model.name}.',
      LiteRtRuntimeStatus.unsupported =>
        'This device does not support the selected Flutter Gemma model.',
    };
  }
}
