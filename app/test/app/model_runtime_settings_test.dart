import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'Firebase cloud permission is separate from existing providers',
    () async {
      SharedPreferences.setMockInitialValues({
        'kaiwe.model_runtime.allow_non_local_models': true,
      });
      final preferences = await SharedPreferences.getInstance();
      final store = SharedPreferencesModelRuntimeSettingsStore(preferences);
      final settings = store.loadSettings();

      expect(settings.allowNonLocalModels, isTrue);
      expect(settings.allowFirebaseCloudInference, isFalse);

      await store.saveSettings(
        settings.copyWith(allowFirebaseCloudInference: true),
      );

      expect(store.loadSettings().allowFirebaseCloudInference, isTrue);
    },
  );

  test('provider settings and API keys persist across launches', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final store = SharedPreferencesModelRuntimeSettingsStore(preferences);

    await store.saveSettings(
      const ModelRuntimeSettings(
        provider: ModelProvider.liteRtLm,
        allowNonLocalModels: true,
        cloudProvider: CloudModelProvider.cerebras,
        studioActiveModelId: KaiweModelIds.cerebrasGemma4,
        playgroundActiveModelId: KaiweModelIds.openRouterPlayground,
        openRouterApiKey: 'sk-or-test',
        cerebrasApiKey: 'csk-test',
        liteRtModelPath: '/data/local/tmp/llm/gemma.tflite',
        liteRtStatus: LiteRtRuntimeStatus.ready,
        liteRtStatusMessage: 'Ready on device.',
      ),
    );

    final loaded = store.loadSettings();

    expect(loaded.provider, ModelProvider.liteRtLm);
    expect(loaded.allowNonLocalModels, isTrue);
    expect(loaded.cloudProvider, CloudModelProvider.cerebras);
    expect(loaded.studioActiveModelId, KaiweModelIds.cerebrasGemma4);
    expect(loaded.playgroundActiveModelId, KaiweModelIds.openRouterPlayground);
    expect(loaded.openRouterApiKey, 'sk-or-test');
    expect(loaded.cerebrasApiKey, 'csk-test');
    expect(loaded.liteRtModelPath, '/data/local/tmp/llm/gemma.tflite');
    expect(loaded.liteRtStatus, LiteRtRuntimeStatus.ready);
    expect(loaded.liteRtStatusMessage, 'Ready on device.');
    expect(
      preferences.getString('kaiwe.model_runtime.openrouter.api_key'),
      'sk-or-test',
    );
    expect(
      preferences.getString('kaiwe.model_runtime.cerebras.api_key'),
      'csk-test',
    );

    final relaunched = await SharedPreferencesModelRuntimeSettingsStore.load(
      preferences,
    );
    final relaunchedSettings = relaunched.loadSettings();
    expect(relaunchedSettings.allowNonLocalModels, isTrue);
    expect(relaunchedSettings.cloudProvider, CloudModelProvider.cerebras);
    expect(relaunchedSettings.openRouterApiKey, 'sk-or-test');
    expect(relaunchedSettings.cerebrasApiKey, 'csk-test');
  });

  test('an existing locally saved API key is restored', () async {
    SharedPreferences.setMockInitialValues({
      'kaiwe.model_runtime.provider': 'open_router',
      'kaiwe.model_runtime.openrouter.api_key': 'sk-or-legacy',
    });
    final preferences = await SharedPreferences.getInstance();

    final store = await SharedPreferencesModelRuntimeSettingsStore.load(
      preferences,
    );

    expect(store.loadSettings().openRouterApiKey, 'sk-or-legacy');
    expect(
      preferences.getString('kaiwe.model_runtime.openrouter.api_key'),
      'sk-or-legacy',
    );
  });

  test('a Cerebras key immediately activates the Studio route', () async {
    final repository = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.liteRtLm,
          selectedModelId: 'gemma-4-e4b',
          studioActiveModelId: KaiweModelIds.localGemmaE4b,
        ),
      ),
    );

    await repository.setSessionCloudApiKey(
      provider: CloudModelProvider.cerebras,
      audience: KaiweModelAudience.studio,
      apiKey: 'csk-session-value',
    );

    expect(repository.settings.cerebrasApiKey, 'csk-session-value');
    expect(repository.settings.provider, ModelProvider.cerebras);
    expect(repository.settings.allowNonLocalModels, isTrue);
    expect(
      repository.settings.routeForPurpose('generate_lesson_plan'),
      InferenceRoute.cerebras,
    );
    expect(
      repository.settings.providerModelIdForPurpose('generate_lesson_plan'),
      'gemma-4-31b',
    );
  });

  test('editing a Cerebras key autosaves it for the next launch', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final repository = ModelRuntimeSettingsRepository(
      store: SharedPreferencesModelRuntimeSettingsStore(preferences),
    );

    await repository.setSessionCloudApiKey(
      provider: CloudModelProvider.cerebras,
      audience: KaiweModelAudience.studio,
      apiKey: 'csk-autosaved-value',
    );

    final relaunched = await SharedPreferencesModelRuntimeSettingsStore.load(
      preferences,
    );
    expect(relaunched.loadSettings().cerebrasApiKey, 'csk-autosaved-value');
  });

  test('an in-flight preference save cannot erase an autosaved key', () async {
    final store = _DelayedModelRuntimeSettingsStore();
    final repository = ModelRuntimeSettingsRepository(store: store);

    final save = repository.saveSettings(
      repository.settings.copyWith(
        allowNonLocalModels: true,
        cloudProvider: CloudModelProvider.cerebras,
        provider: ModelProvider.cerebras,
        studioActiveModelId: KaiweModelIds.cerebrasGemma4,
      ),
    );
    await store.saveStarted.future;

    final keySave = repository.setSessionCloudApiKey(
      provider: CloudModelProvider.cerebras,
      audience: KaiweModelAudience.studio,
      apiKey: 'csk-entered-during-save',
    );
    store.finishSave.complete();
    await Future.wait([save, keySave]);

    expect(repository.settings.cerebrasApiKey, 'csk-entered-during-save');
    expect(store.savedSettings?.cerebrasApiKey, 'csk-entered-during-save');
    expect(
      repository.settings.routeForPurpose('generate_lesson_plan'),
      InferenceRoute.cerebras,
    );
  });

  test('active models are scoped to Studio and Playground purposes', () {
    const settings = ModelRuntimeSettings(
      allowNonLocalModels: true,
      studioActiveModelId: KaiweModelIds.openRouterStudio,
      playgroundActiveModelId: KaiweModelIds.cerebrasGemma4,
    );

    expect(
      settings.routeForPurpose('generate_lesson_plan'),
      InferenceRoute.openRouter,
    );
    expect(
      settings.providerModelIdForPurpose('generate_lesson_plan'),
      'openai/gpt-5.6-sol',
    );
    expect(settings.routeForPurpose('student_tutor'), InferenceRoute.cerebras);
    expect(
      settings.providerModelIdForPurpose('tutor_assessment'),
      'gemma-4-31b',
    );
  });

  test('disabling non-local models forces the configured local model', () {
    const settings = ModelRuntimeSettings(
      allowNonLocalModels: false,
      studioActiveModelId: KaiweModelIds.openRouterStudio,
      selectedModelId: 'gemma-4-e4b',
    );

    expect(
      settings.routeForPurpose('generate_lesson_plan'),
      InferenceRoute.liteRtLmLocal,
    );
    expect(
      settings.providerModelIdForPurpose('generate_lesson_plan'),
      'gemma-4-e4b',
    );
  });
}

class _DelayedModelRuntimeSettingsStore implements ModelRuntimeSettingsStore {
  final saveStarted = Completer<void>();
  final finishSave = Completer<void>();
  int saveCalls = 0;
  ModelRuntimeSettings? savedSettings;

  @override
  ModelRuntimeSettings loadSettings() => const ModelRuntimeSettings();

  @override
  Future<void> saveSettings(ModelRuntimeSettings settings) async {
    saveCalls++;
    if (saveCalls == 1) {
      saveStarted.complete();
      await finishSave.future;
    }
    savedSettings = settings;
  }
}
