import 'package:flutter/foundation.dart';

import 'litert_model_mounter.dart';
import 'model_download_manager.dart';
import 'model_runtime_settings.dart';

enum DefaultModelSetupOutcome {
  ready,
  alreadyReady,
  downloadedButNotActivated,
  downloadFailed,
  activationFailed,
}

class DefaultModelSetupCoordinator {
  DefaultModelSetupCoordinator({
    required ModelDownloadManager downloadManager,
    required LiteRtModelMounter modelMounter,
    required ModelRuntimeSettingsRepository settingsRepository,
    required DownloadableModel defaultModel,
  }) : _downloadManager = downloadManager,
       _modelMounter = modelMounter,
       _settingsRepository = settingsRepository,
       _defaultModel = defaultModel;

  final ModelDownloadManager _downloadManager;
  final LiteRtModelMounter _modelMounter;
  final ModelRuntimeSettingsRepository _settingsRepository;
  final DownloadableModel _defaultModel;
  Future<DefaultModelSetupOutcome>? _setup;

  Future<DefaultModelSetupOutcome> ensureInstalled() {
    return _setup ??= _run();
  }

  Future<DefaultModelSetupOutcome> _run() async {
    try {
      await _downloadManager.initialized;
      var snapshot = _downloadManager.snapshotFor(_defaultModel);
      if (_isReady(snapshot, _settingsRepository.settings)) {
        return DefaultModelSetupOutcome.alreadyReady;
      }

      if (snapshot.status != ModelDownloadStatus.downloaded) {
        await _downloadManager.download(_defaultModel);
        snapshot = _downloadManager.snapshotFor(_defaultModel);
      }
      if (snapshot.status != ModelDownloadStatus.downloaded) {
        return DefaultModelSetupOutcome.downloadFailed;
      }

      final settingsBeforeActivation = _settingsRepository.settings;
      if (!_canClaimDefault(settingsBeforeActivation)) {
        return DefaultModelSetupOutcome.downloadedButNotActivated;
      }

      final status = await _modelMounter.mountDownloadedModel(
        model: _defaultModel,
        snapshot: snapshot,
        activate: false,
      );
      if (status != LiteRtRuntimeStatus.ready) {
        return DefaultModelSetupOutcome.activationFailed;
      }
      if (!_canClaimDefault(_settingsRepository.settings)) {
        return DefaultModelSetupOutcome.downloadedButNotActivated;
      }

      final localModelId = 'local:${_defaultModel.id}';
      await _settingsRepository.saveSettings(
        _settingsRepository.settings.copyWith(
          provider: ModelProvider.liteRtLm,
          allowNonLocalModels: false,
          studioActiveModelId: localModelId,
          playgroundActiveModelId: localModelId,
          selectedModelId: _defaultModel.id,
        ),
      );
      return DefaultModelSetupOutcome.ready;
    } catch (error, stackTrace) {
      debugPrint('Automatic Gemma setup failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return DefaultModelSetupOutcome.activationFailed;
    }
  }

  bool _isReady(ModelDownloadSnapshot snapshot, ModelRuntimeSettings settings) {
    final localModelId = 'local:${_defaultModel.id}';
    return snapshot.status == ModelDownloadStatus.downloaded &&
        settings.selectedModelId == _defaultModel.id &&
        settings.liteRtStatus == LiteRtRuntimeStatus.ready &&
        settings.studioActiveModelId == localModelId &&
        settings.playgroundActiveModelId == localModelId;
  }

  bool _canClaimDefault(ModelRuntimeSettings settings) {
    if (settings.allowNonLocalModels) return false;
    final selectedModelId = settings.selectedModelId.trim();
    return selectedModelId.isEmpty || selectedModelId == _defaultModel.id;
  }
}
