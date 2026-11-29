import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/data/repositories/draft_editor_progress_store.dart';

void main() {
  test(
    'lesson plan JSON survives progress serialization and normalization',
    () {
      const progress = DraftEditorProgress(
        packageId: 'fractions-course',
        currentStep: 4,
        maxUnlockedStep: 4,
        completedSteps: {1, 2, 3},
        lessonPlanJson: {
          'title': 'Fractions',
          'objectives': ['Identify equal parts', 'Compare simple fractions'],
          'subModules': ['Wholes and Parts', 'Halves', 'Quarters'],
        },
        generatedLessonsBySubmoduleId: {
          'submodule-1': {
            'id': 'submodule-1',
            'title': 'Wholes and Parts',
            'content': <Map<String, dynamic>>[],
          },
          'submodule-3': {
            'id': 'submodule-3',
            'title': 'Quarters',
            'content': <Map<String, dynamic>>[],
          },
        },
      );

      final restored = DraftEditorProgress.fromJson(
        progress.packageId,
        progress.toJson(),
      ).normalized(moduleCount: 0);

      expect(restored.currentStep, 4);
      expect(restored.completedSteps, {1, 2, 3});
      expect(restored.lessonPlanStatus, DraftLessonPlanStatus.ready);
      expect(restored.lessonPlanJson['subModules'], [
        'Wholes and Parts',
        'Halves',
        'Quarters',
      ]);
      expect(restored.generatedLessonsBySubmoduleId.keys, {
        'submodule-1',
        'submodule-3',
      });
    },
  );

  test('failed lesson-plan checkpoint survives serialization', () {
    const progress = DraftEditorProgress(
      packageId: 'fractions-course',
      currentStep: 2,
      maxUnlockedStep: 2,
      completedSteps: {1},
      lessonPlanStatus: DraftLessonPlanStatus.failed,
    );

    final restored = DraftEditorProgress.fromJson(
      progress.packageId,
      progress.toJson(),
    );

    expect(restored.lessonPlanStatus, DraftLessonPlanStatus.failed);
    expect(restored.lessonPlanJson, isEmpty);
  });
}
