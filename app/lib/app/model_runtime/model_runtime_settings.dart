import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ai/inference/inference_client.dart';

enum CloudModelProvider {
  openRouter('open_router', 'OpenRouter'),
  cerebras('cerebras', 'Cerebras');

  const CloudModelProvider(this.storageValue, this.label);

  final String storageValue;
  final String label;

  static CloudModelProvider fromStorageValue(String? value) {
    return CloudModelProvider.values.firstWhere(
      (provider) => provider.storageValue == value,
      orElse: () => CloudModelProvider.openRouter,
    );
  }
}

enum KaiweModelAudience { studio, playground }

abstract final class KaiweModelIds {
  static const openRouterStudio = 'openrouter:openai/gpt-5.6-sol';
  static const openRouterPlayground = 'openrouter:openai/gpt-5.6-luna';
  static const cerebrasGemma4 = 'cerebras:gemma-4-31b';
  static const localGemmaE2b = 'local:gemma-4-e2b';
  static const localGemmaE4b = 'local:gemma-4-e4b';

  static const local = [localGemmaE2b, localGemmaE4b];

  static bool isOnline(String id) {
    return id.startsWith('openrouter:') || id.startsWith('cerebras:');
  }

  static bool isLocal(String id) => id.startsWith('local:');

  static String providerModelId(String id) {
    final separator = id.indexOf(':');
    return separator == -1 ? id : id.substring(separator + 1);
  }

  static InferenceRoute routeFor(String id) {
    if (id.startsWith('cerebras:')) return InferenceRoute.cerebras;
    if (id.startsWith('openrouter:')) return InferenceRoute.openRouter;
    return InferenceRoute.liteRtLmLocal;
  }
}

KaiweModelAudience modelAudienceForPurpose(String? purpose) {
  return switch (purpose) {
    'tutor_assessment' || 'student_tutor' => KaiweModelAudience.playground,
    _ => KaiweModelAudience.studio,
  };
}

enum ModelProvider {
  auto('auto', 'Auto'),
  liteRtLm('litert_lm', 'Flutter Gemma local'),
  openRouter('open_router', 'OpenRouter'),
  cerebras('cerebras', 'Cerebras'),
  cactusLocal('cactus_local', 'Cactus local'),
  ollamaLocal('ollama_local', 'Ollama local');

  const ModelProvider(this.storageValue, this.label);

  final String storageValue;
  final String label;

  static ModelProvider fromStorageValue(String? value) {
    return ModelProvider.values.firstWhere(
      (provider) => provider.storageValue == value,
      orElse: () => ModelProvider.auto,
    );
  }

  InferenceRoute? get route {
    return switch (this) {
      ModelProvider.auto => null,
      ModelProvider.liteRtLm => InferenceRoute.liteRtLmLocal,
      ModelProvider.openRouter => InferenceRoute.openRouter,
      ModelProvider.cerebras => InferenceRoute.cerebras,
      ModelProvider.cactusLocal => InferenceRoute.cactusLocal,
      ModelProvider.ollamaLocal => InferenceRoute.ollamaLocal,
    };
  }
}

enum LiteRtRuntimeStatus {
  notConfigured('not_configured', 'Not configured'),
  modelMissing('model_missing', 'Model missing'),
  notLoaded('not_loaded', 'Model selected'),
  loading('loading', 'Loading'),
  ready('ready', 'Ready'),
  failed('failed', 'Failed'),
  unsupported('unsupported', 'Unsupported');

  const LiteRtRuntimeStatus(this.storageValue, this.label);

  final String storageValue;
  final String label;

  static LiteRtRuntimeStatus fromStorageValue(String? value) {
    return LiteRtRuntimeStatus.values.firstWhere(
      (status) => status.storageValue == value,
      orElse: () => LiteRtRuntimeStatus.notConfigured,
    );
  }
}

class ModelRuntimeSettings {
  const ModelRuntimeSettings({
    this.provider = ModelProvider.auto,
    this.allowNonLocalModels = false,
    this.allowFirebaseCloudInference = false,
    this.cloudProvider = CloudModelProvider.openRouter,
    this.studioActiveModelId = KaiweModelIds.openRouterStudio,
    this.playgroundActiveModelId = KaiweModelIds.openRouterPlayground,
    this.selectedModelId = '',
    this.openRouterApiKey = '',
    this.cerebrasApiKey = '',
    this.liteRtModelPath = '',
    this.liteRtStatus = LiteRtRuntimeStatus.notConfigured,
    this.liteRtStatusMessage = '',
  });

  final ModelProvider provider;
  final bool allowNonLocalModels;
  final bool allowFirebaseCloudInference;
  final CloudModelProvider cloudProvider;
  final String studioActiveModelId;
  final String playgroundActiveModelId;
  final String selectedModelId;
  final String openRouterApiKey;
  final String cerebrasApiKey;
  final String liteRtModelPath;
  final LiteRtRuntimeStatus liteRtStatus;
  final String liteRtStatusMessage;

  bool get liteRtConfigured => liteRtModelPath.trim().isNotEmpty;

  String activeModelIdFor(KaiweModelAudience audience) {
    return audience == KaiweModelAudience.studio
        ? studioActiveModelId
        : playgroundActiveModelId;
  }

  String effectiveModelIdForPurpose(String? purpose) {
    final active = activeModelIdFor(modelAudienceForPurpose(purpose));
    if (allowNonLocalModels || !KaiweModelIds.isOnline(active)) return active;
    final selectedLocal = selectedModelId.trim();
    if (selectedLocal.isNotEmpty) return 'local:$selectedLocal';
    return modelAudienceForPurpose(purpose) == KaiweModelAudience.playground
        ? KaiweModelIds.localGemmaE2b
        : KaiweModelIds.localGemmaE4b;
  }

  InferenceRoute routeForPurpose(String? purpose) {
    return KaiweModelIds.routeFor(effectiveModelIdForPurpose(purpose));
  }

  String providerModelIdForPurpose(String? purpose) {
    return KaiweModelIds.providerModelId(effectiveModelIdForPurpose(purpose));
  }

  ModelRuntimeSettings copyWith({
    ModelProvider? provider,
    bool? allowNonLocalModels,
    bool? allowFirebaseCloudInference,
    CloudModelProvider? cloudProvider,
    String? studioActiveModelId,
    String? playgroundActiveModelId,
    String? selectedModelId,
    String? openRouterApiKey,
    String? cerebrasApiKey,
    String? liteRtModelPath,
    LiteRtRuntimeStatus? liteRtStatus,
    String? liteRtStatusMessage,
  }) {
    return ModelRuntimeSettings(
      provider: provider ?? this.provider,
      allowNonLocalModels: allowNonLocalModels ?? this.allowNonLocalModels,
      allowFirebaseCloudInference:
          allowFirebaseCloudInference ?? this.allowFirebaseCloudInference,
      cloudProvider: cloudProvider ?? this.cloudProvider,
      studioActiveModelId: studioActiveModelId ?? this.studioActiveModelId,
      playgroundActiveModelId:
          playgroundActiveModelId ?? this.playgroundActiveModelId,
      selectedModelId: selectedModelId ?? this.selectedModelId,
      openRouterApiKey: openRouterApiKey ?? this.openRouterApiKey,
      cerebrasApiKey: cerebrasApiKey ?? this.cerebrasApiKey,
      liteRtModelPath: liteRtModelPath ?? this.liteRtModelPath,
      liteRtStatus: liteRtStatus ?? this.liteRtStatus,
      liteRtStatusMessage: liteRtStatusMessage ?? this.liteRtStatusMessage,
    );
  }
}

abstract interface class ModelRuntimeSettingsStore {
  ModelRuntimeSettings loadSettings();

  Future<void> saveSettings(ModelRuntimeSettings settings);
}

class SharedPreferencesModelRuntimeSettingsStore
    implements ModelRuntimeSettingsStore {
  SharedPreferencesModelRuntimeSettingsStore(this._preferences);

  static Future<SharedPreferencesModelRuntimeSettingsStore> load(
    SharedPreferences preferences,
  ) async {
    return SharedPreferencesModelRuntimeSettingsStore(preferences);
  }

  static const _providerKey = 'kaiwe.model_runtime.provider';
  static const _selectedModelIdKey = 'kaiwe.model_runtime.selected_model_id';
  static const _allowNonLocalModelsKey =
      'kaiwe.model_runtime.allow_non_local_models';
  static const _allowFirebaseCloudInferenceKey =
      'kaiwe.model_runtime.allow_firebase_cloud_inference';
  static const _cloudProviderKey = 'kaiwe.model_runtime.cloud_provider';
  static const _studioActiveModelIdKey =
      'kaiwe.model_runtime.studio_active_model_id';
  static const _playgroundActiveModelIdKey =
      'kaiwe.model_runtime.playground_active_model_id';
  static const _openRouterApiKeyKey = 'kaiwe.model_runtime.openrouter.api_key';
  static const _cerebrasApiKeyKey = 'kaiwe.model_runtime.cerebras.api_key';
  static const _liteRtModelPathKey = 'kaiwe.model_runtime.litert.model_path';
  static const _liteRtStatusKey = 'kaiwe.model_runtime.litert.status';
  static const _liteRtStatusMessageKey =
      'kaiwe.model_runtime.litert.status_message';

  final SharedPreferences _preferences;
  @override
  ModelRuntimeSettings loadSettings() {
    final provider = ModelProvider.fromStorageValue(
      _preferences.getString(_providerKey),
    );
    final selectedModelId =
        _preferences.getString(_selectedModelIdKey)?.trim() ?? '';
    final storedAllowNonLocal = _preferences.getBool(_allowNonLocalModelsKey);
    return ModelRuntimeSettings(
      provider: provider,
      allowNonLocalModels:
          storedAllowNonLocal ??
          provider == ModelProvider.openRouter ||
              provider == ModelProvider.cerebras ||
              (_preferences
                      .getString(_openRouterApiKeyKey)
                      ?.trim()
                      .isNotEmpty ??
                  false) ||
              (_preferences.getString(_cerebrasApiKeyKey)?.trim().isNotEmpty ??
                  false),
      allowFirebaseCloudInference:
          _preferences.getBool(_allowFirebaseCloudInferenceKey) ?? false,
      cloudProvider: CloudModelProvider.fromStorageValue(
        _preferences.getString(_cloudProviderKey) ??
            (provider == ModelProvider.cerebras ? 'cerebras' : null),
      ),
      studioActiveModelId:
          _preferences.getString(_studioActiveModelIdKey)?.trim() ??
          _legacyActiveModelId(
            provider: provider,
            selectedModelId: selectedModelId,
            audience: KaiweModelAudience.studio,
          ),
      playgroundActiveModelId:
          _preferences.getString(_playgroundActiveModelIdKey)?.trim() ??
          _legacyActiveModelId(
            provider: provider,
            selectedModelId: selectedModelId,
            audience: KaiweModelAudience.playground,
          ),
      selectedModelId: selectedModelId,
      openRouterApiKey:
          _preferences.getString(_openRouterApiKeyKey)?.trim() ?? '',
      cerebrasApiKey: _preferences.getString(_cerebrasApiKeyKey)?.trim() ?? '',
      liteRtModelPath:
          _preferences.getString(_liteRtModelPathKey)?.trim() ?? '',
      liteRtStatus: LiteRtRuntimeStatus.fromStorageValue(
        _preferences.getString(_liteRtStatusKey),
      ),
      liteRtStatusMessage:
          _preferences.getString(_liteRtStatusMessageKey)?.trim() ?? '',
    );
  }

  @override
  Future<void> saveSettings(ModelRuntimeSettings settings) async {
    final apiKey = settings.openRouterApiKey.trim();
    final cerebrasApiKey = settings.cerebrasApiKey.trim();
    await _preferences.setString(_providerKey, settings.provider.storageValue);
    await _preferences.setBool(
      _allowNonLocalModelsKey,
      settings.allowNonLocalModels,
    );
    await _preferences.setBool(
      _allowFirebaseCloudInferenceKey,
      settings.allowFirebaseCloudInference,
    );
    await _preferences.setString(
      _cloudProviderKey,
      settings.cloudProvider.storageValue,
    );
    await _preferences.setString(
      _studioActiveModelIdKey,
      settings.studioActiveModelId.trim(),
    );
    await _preferences.setString(
      _playgroundActiveModelIdKey,
      settings.playgroundActiveModelId.trim(),
    );
    await _preferences.setString(
      _selectedModelIdKey,
      settings.selectedModelId.trim(),
    );
    await _preferences.setString(
      _liteRtModelPathKey,
      settings.liteRtModelPath.trim(),
    );
    await _preferences.setString(
      _liteRtStatusKey,
      settings.liteRtStatus.storageValue,
    );
    await _preferences.setString(
      _liteRtStatusMessageKey,
      settings.liteRtStatusMessage.trim(),
    );
    if (apiKey.isEmpty) {
      await _preferences.remove(_openRouterApiKeyKey);
    } else {
      await _preferences.setString(_openRouterApiKeyKey, apiKey);
    }
    if (cerebrasApiKey.isEmpty) {
      await _preferences.remove(_cerebrasApiKeyKey);
    } else {
      await _preferences.setString(_cerebrasApiKeyKey, cerebrasApiKey);
    }
  }

  static String _legacyActiveModelId({
    required ModelProvider provider,
    required String selectedModelId,
    required KaiweModelAudience audience,
  }) {
    if (provider == ModelProvider.liteRtLm && selectedModelId.isNotEmpty) {
      return 'local:$selectedModelId';
    }
    if (provider == ModelProvider.cerebras) {
      return KaiweModelIds.cerebrasGemma4;
    }
    return audience == KaiweModelAudience.studio
        ? KaiweModelIds.openRouterStudio
        : KaiweModelIds.openRouterPlayground;
  }
}

class MemoryModelRuntimeSettingsStore implements ModelRuntimeSettingsStore {
  MemoryModelRuntimeSettingsStore([
    this._settings = const ModelRuntimeSettings(),
  ]);

  ModelRuntimeSettings _settings;

  @override
  ModelRuntimeSettings loadSettings() => _settings;

  @override
  Future<void> saveSettings(ModelRuntimeSettings settings) async {
    _settings = settings;
  }
}

class ModelRuntimeSettingsRepository extends ChangeNotifier {
  ModelRuntimeSettingsRepository({ModelRuntimeSettingsStore? store})
    : _store = store ?? MemoryModelRuntimeSettingsStore() {
    _settings = _store.loadSettings();
  }

  final ModelRuntimeSettingsStore _store;
  Future<void> _saveQueue = Future<void>.value();
  late ModelRuntimeSettings _settings;

  ModelRuntimeSettings get settings => _settings;

  Future<void> setSessionCloudApiKey({
    required CloudModelProvider provider,
    required KaiweModelAudience audience,
    required String apiKey,
  }) {
    final activeModelId = provider == CloudModelProvider.cerebras
        ? KaiweModelIds.cerebrasGemma4
        : audience == KaiweModelAudience.studio
        ? KaiweModelIds.openRouterStudio
        : KaiweModelIds.openRouterPlayground;
    var next = _settings.copyWith(
      provider: provider == CloudModelProvider.cerebras
          ? ModelProvider.cerebras
          : ModelProvider.openRouter,
      allowNonLocalModels: true,
      cloudProvider: provider,
      openRouterApiKey: provider == CloudModelProvider.openRouter
          ? apiKey.trim()
          : _settings.openRouterApiKey,
      cerebrasApiKey: provider == CloudModelProvider.cerebras
          ? apiKey.trim()
          : _settings.cerebrasApiKey,
    );
    next = audience == KaiweModelAudience.studio
        ? next.copyWith(studioActiveModelId: activeModelId)
        : next.copyWith(playgroundActiveModelId: activeModelId);
    _settings = next;
    notifyListeners();
    return _enqueueSave(next);
  }

  Future<void> saveSettings(ModelRuntimeSettings settings) async {
    // Session credentials are owned by the live repository. A slower
    // preference write must never replace a key entered while that write was
    // in flight.
    final next = settings.copyWith(
      openRouterApiKey: _settings.openRouterApiKey,
      cerebrasApiKey: _settings.cerebrasApiKey,
    );
    _settings = next;
    notifyListeners();
    await _enqueueSave(next);
  }

  void clearSessionCloudApiKeys() {
    _settings = _settings.copyWith(openRouterApiKey: '', cerebrasApiKey: '');
    notifyListeners();
  }

  Future<void> _enqueueSave(ModelRuntimeSettings snapshot) {
    final write = _saveQueue.then((_) => _store.saveSettings(snapshot));
    _saveQueue = write.catchError((Object error, StackTrace stackTrace) {
      debugPrint('Could not save model settings: $error');
    });
    return write;
  }
}
