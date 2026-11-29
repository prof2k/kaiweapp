import '../../data/repositories/course_revision_repository.dart';
import '../../data/repositories/draft_editor_progress_store.dart';
import '../../data/repositories/learn_package_repository.dart';
import '../../data/repositories/playground_progress_store.dart';
import '../model_runtime/model_runtime_settings.dart';

class LocalAppDataDeletionException implements Exception {
  const LocalAppDataDeletionException(this.failedCategories);

  final List<String> failedCategories;

  @override
  String toString() => 'Could not delete: ${failedCategories.join(', ')}.';
}

class LocalAppDataService {
  LocalAppDataService({
    required LearnPackageRepository packageRepository,
    required CourseRevisionRepository courseRevisionRepository,
    required DraftEditorProgressStore draftEditorProgressStore,
    required ModelRuntimeSettingsRepository modelRuntimeSettingsRepository,
    Future<void> Function()? clearPlaygroundProgress,
  }) : _packageRepository = packageRepository,
       _courseRevisionRepository = courseRevisionRepository,
       _draftEditorProgressStore = draftEditorProgressStore,
       _modelRuntimeSettingsRepository = modelRuntimeSettingsRepository,
       _clearPlaygroundProgress =
           clearPlaygroundProgress ??
           SharedPreferencesPlaygroundProgressStore().clearAllProgress;

  final LearnPackageRepository _packageRepository;
  final CourseRevisionRepository _courseRevisionRepository;
  final DraftEditorProgressStore _draftEditorProgressStore;
  final ModelRuntimeSettingsRepository _modelRuntimeSettingsRepository;
  final Future<void> Function() _clearPlaygroundProgress;

  Future<void> deleteLocalAppData() async {
    final failedCategories = <String>[];

    await _attempt(
      'course revisions',
      _courseRevisionRepository.clearAllHistory,
      failedCategories,
    );
    await _attempt(
      'Studio draft progress',
      _clearDraftEditorProgress,
      failedCategories,
    );
    await _attempt(
      'learning progress',
      _clearPlaygroundProgress,
      failedCategories,
    );
    await _attempt(
      'saved courses',
      _packageRepository.clearLocalData,
      failedCategories,
    );
    await _attempt('model preferences', () async {
      _modelRuntimeSettingsRepository.clearSessionCloudApiKeys();
      await _modelRuntimeSettingsRepository.saveSettings(
        const ModelRuntimeSettings(),
      );
    }, failedCategories);

    if (failedCategories.isNotEmpty) {
      throw LocalAppDataDeletionException(List.unmodifiable(failedCategories));
    }
  }

  Future<void> _clearDraftEditorProgress() {
    final store = _draftEditorProgressStore;
    if (store is SharedPreferencesDraftEditorProgressStore) {
      return store.clearAllProgress();
    }
    if (store is MemoryDraftEditorProgressStore) {
      return store.clearAllProgress();
    }
    throw UnsupportedError(
      'The configured Studio progress store cannot clear all progress.',
    );
  }

  Future<void> _attempt(
    String category,
    Future<void> Function() operation,
    List<String> failedCategories,
  ) async {
    try {
      await operation();
    } catch (_) {
      failedCategories.add(category);
    }
  }
}
