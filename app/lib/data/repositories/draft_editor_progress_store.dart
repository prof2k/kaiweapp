import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

enum DraftLessonPlanStatus { none, generating, failed, ready }

class DraftEditorProgress {
  const DraftEditorProgress({
    required this.packageId,
    this.currentStep = 1,
    this.maxUnlockedStep = 1,
    this.completedSteps = const {},
    this.activeModuleIndex = 0,
    this.completedModuleCount = 0,
    this.lessonPlanJson = const {},
    this.lessonPlanStatus = DraftLessonPlanStatus.none,
    this.generatedLessonsBySubmoduleId = const {},
  });

  final String packageId;
  final int currentStep;
  final int maxUnlockedStep;
  final Set<int> completedSteps;
  final int activeModuleIndex;
  final int completedModuleCount;
  final Map<String, dynamic> lessonPlanJson;
  final DraftLessonPlanStatus lessonPlanStatus;
  final Map<String, Map<String, dynamic>> generatedLessonsBySubmoduleId;

  DraftEditorProgress copyWith({
    int? currentStep,
    int? maxUnlockedStep,
    Set<int>? completedSteps,
    int? activeModuleIndex,
    int? completedModuleCount,
    Map<String, dynamic>? lessonPlanJson,
    DraftLessonPlanStatus? lessonPlanStatus,
    Map<String, Map<String, dynamic>>? generatedLessonsBySubmoduleId,
  }) {
    return DraftEditorProgress(
      packageId: packageId,
      currentStep: currentStep ?? this.currentStep,
      maxUnlockedStep: maxUnlockedStep ?? this.maxUnlockedStep,
      completedSteps: completedSteps ?? this.completedSteps,
      activeModuleIndex: activeModuleIndex ?? this.activeModuleIndex,
      completedModuleCount: completedModuleCount ?? this.completedModuleCount,
      lessonPlanJson: lessonPlanJson ?? this.lessonPlanJson,
      lessonPlanStatus: lessonPlanStatus ?? this.lessonPlanStatus,
      generatedLessonsBySubmoduleId:
          generatedLessonsBySubmoduleId ?? this.generatedLessonsBySubmoduleId,
    );
  }

  DraftEditorProgress normalized({required int moduleCount}) {
    final safeModuleCount = moduleCount < 0 ? 0 : moduleCount;
    final safeCompletedModules = completedModuleCount.clamp(0, safeModuleCount);
    final safeActiveModule = safeModuleCount == 0
        ? 0
        : activeModuleIndex.clamp(0, safeModuleCount - 1);
    final safeMaxUnlocked = maxUnlockedStep.clamp(1, 6);
    return copyWith(
      currentStep: currentStep.clamp(1, safeMaxUnlocked),
      maxUnlockedStep: safeMaxUnlocked,
      completedSteps: completedSteps
          .where((step) => step >= 1 && step <= 6)
          .toSet(),
      activeModuleIndex: safeActiveModule,
      completedModuleCount: safeCompletedModules,
    );
  }

  factory DraftEditorProgress.initial(String packageId) {
    return DraftEditorProgress(packageId: packageId);
  }

  factory DraftEditorProgress.fromJson(
    String packageId,
    Map<String, dynamic> json,
  ) {
    final lessonPlanJson = json['lessonPlanJson'] is Map
        ? Map<String, dynamic>.from(json['lessonPlanJson'] as Map)
        : <String, dynamic>{};
    final savedStatus = json['lessonPlanStatus'] as String?;
    final generatedLessonsBySubmoduleId =
        json['generatedLessonsBySubmoduleId'] is Map
        ? {
            for (final entry
                in (json['generatedLessonsBySubmoduleId'] as Map).entries)
              if (entry.key is String && entry.value is Map)
                entry.key as String: Map<String, dynamic>.from(
                  entry.value as Map,
                ),
          }
        : <String, Map<String, dynamic>>{};
    final lessonPlanStatus =
        lessonPlanJson.isNotEmpty &&
            (savedStatus == null ||
                savedStatus == DraftLessonPlanStatus.none.name)
        ? DraftLessonPlanStatus.ready
        : DraftLessonPlanStatus.values.firstWhere(
            (status) => status.name == savedStatus,
            orElse: () => DraftLessonPlanStatus.none,
          );
    return DraftEditorProgress(
      packageId: packageId,
      currentStep: json['currentStep'] as int? ?? 1,
      maxUnlockedStep: json['maxUnlockedStep'] as int? ?? 1,
      completedSteps:
          (json['completedSteps'] as List<dynamic>? ?? const <dynamic>[])
              .whereType<int>()
              .toSet(),
      activeModuleIndex: json['activeModuleIndex'] as int? ?? 0,
      completedModuleCount: json['completedModuleCount'] as int? ?? 0,
      lessonPlanJson: lessonPlanJson,
      lessonPlanStatus: lessonPlanStatus,
      generatedLessonsBySubmoduleId: generatedLessonsBySubmoduleId,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'currentStep': currentStep,
      'maxUnlockedStep': maxUnlockedStep,
      'completedSteps': completedSteps.toList()..sort(),
      'activeModuleIndex': activeModuleIndex,
      'completedModuleCount': completedModuleCount,
      'lessonPlanStatus': lessonPlanStatus.name,
      if (lessonPlanJson.isNotEmpty) 'lessonPlanJson': lessonPlanJson,
      if (generatedLessonsBySubmoduleId.isNotEmpty)
        'generatedLessonsBySubmoduleId': generatedLessonsBySubmoduleId,
    };
  }
}

abstract interface class DraftEditorProgressStore {
  DraftEditorProgress loadProgress(String packageId);

  Future<void> saveProgress(DraftEditorProgress progress);
}

class SharedPreferencesDraftEditorProgressStore
    implements DraftEditorProgressStore {
  const SharedPreferencesDraftEditorProgressStore(this._preferences);

  static const _progressKey = 'kaiwe.draft_editor.progress';

  final SharedPreferences _preferences;

  @override
  DraftEditorProgress loadProgress(String packageId) {
    final allProgress = _loadAll();
    final progressJson = allProgress[packageId];
    if (progressJson is! Map<String, dynamic>) {
      return DraftEditorProgress.initial(packageId);
    }
    return DraftEditorProgress.fromJson(packageId, progressJson);
  }

  @override
  Future<void> saveProgress(DraftEditorProgress progress) async {
    final allProgress = _loadAll();
    allProgress[progress.packageId] = progress.toJson();
    await _preferences.setString(_progressKey, jsonEncode(allProgress));
  }

  Future<void> clearAllProgress() async {
    await _preferences.remove(_progressKey);
  }

  Map<String, dynamic> _loadAll() {
    final encoded = _preferences.getString(_progressKey);
    if (encoded == null || encoded.isEmpty) return {};
    try {
      final decoded = jsonDecode(encoded);
      return decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      return {};
    }
  }
}

class MemoryDraftEditorProgressStore implements DraftEditorProgressStore {
  MemoryDraftEditorProgressStore([Map<String, DraftEditorProgress>? progress])
    : _progress = Map.of(progress ?? const {});

  final Map<String, DraftEditorProgress> _progress;

  @override
  DraftEditorProgress loadProgress(String packageId) {
    return _progress[packageId] ?? DraftEditorProgress.initial(packageId);
  }

  @override
  Future<void> saveProgress(DraftEditorProgress progress) async {
    _progress[progress.packageId] = progress;
  }

  Future<void> clearAllProgress() async {
    _progress.clear();
  }
}
