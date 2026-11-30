import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ModelRuntimeSettings {
  const ModelRuntimeSettings({this.allowFirebaseCloudInference = true});

  final bool allowFirebaseCloudInference;
}

abstract class ModelRuntimeSettingsStore {
  ModelRuntimeSettings loadSettings();
  Future<void> saveSettings(ModelRuntimeSettings settings);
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

class SharedPreferencesModelRuntimeSettingsStore
    implements ModelRuntimeSettingsStore {
  SharedPreferencesModelRuntimeSettingsStore(this._preferences);

  static const _cloudKey = 'kaiwe.model_runtime.allow_firebase_cloud_inference';
  final SharedPreferences _preferences;

  static Future<SharedPreferencesModelRuntimeSettingsStore> load(
    SharedPreferences preferences,
  ) async {
    // Drop obsolete provider settings, including any previously saved keys.
    for (final key in preferences.getKeys()) {
      if ((key.startsWith('kaiwe.model_runtime.') && key != _cloudKey) ||
          key == 'kaiwe.model_downloads') {
        await preferences.remove(key);
      }
    }
    return SharedPreferencesModelRuntimeSettingsStore(preferences);
  }

  @override
  ModelRuntimeSettings loadSettings() => ModelRuntimeSettings(
    allowFirebaseCloudInference:
        _preferences.getBool(_cloudKey) ??
        const ModelRuntimeSettings().allowFirebaseCloudInference,
  );

  @override
  Future<void> saveSettings(ModelRuntimeSettings settings) async {
    if (!await _preferences.setBool(
      _cloudKey,
      settings.allowFirebaseCloudInference,
    )) {
      throw StateError('Could not save the AI preference.');
    }
  }
}

class ModelRuntimeSettingsRepository extends ChangeNotifier {
  ModelRuntimeSettingsRepository({required ModelRuntimeSettingsStore store})
    : _store = store,
      _settings = store.loadSettings();

  final ModelRuntimeSettingsStore _store;
  ModelRuntimeSettings _settings;

  ModelRuntimeSettings get settings => _settings;

  Future<void> saveSettings(ModelRuntimeSettings settings) async {
    await _store.saveSettings(settings);
    _settings = settings;
    notifyListeners();
  }
}
