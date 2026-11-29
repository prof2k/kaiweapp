import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:kaiwe/data/repositories/draft_editor_progress_store.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/studio/models/studio_course.dart';
import 'package:kaiwe/studio/screens/draft_editor_screen.dart';

void main() {
  testWidgets('published course restores its plan without regeneration', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sourcePackage = buildSampleFractionsPackage();
    final package = sourcePackage.copyWith(
      manifest: sourcePackage.manifest.copyWith(
        status: LearnPackageStatus.published,
      ),
    );
    final progressStore = MemoryDraftEditorProgressStore({
      package.manifest.packageId: DraftEditorProgress(
        packageId: package.manifest.packageId,
        currentStep: 2,
        maxUnlockedStep: 6,
        completedSteps: const {1},
      ),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(draftEditorProgressStore: progressStore),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await _pumpAsyncFrames(tester, 8);

    expect(find.byKey(const ValueKey('native-editor-page')), findsOneWidget);
    expect(find.text('Generate Lesson Plan'), findsNothing);
    expect(find.text('Proceed'), findsOneWidget);
  });

  testWidgets('missing Cerebras setup opens a modal without an inline error', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sourcePackage = buildSampleFractionsPackage();
    final package = sourcePackage.copyWith(
      course: sourcePackage.course.copyWith(lessons: const []),
    );
    final progressStore = MemoryDraftEditorProgressStore({
      package.manifest.packageId: DraftEditorProgress(
        packageId: package.manifest.packageId,
        currentStep: 2,
        maxUnlockedStep: 2,
        completedSteps: const {1},
      ),
    });
    final services = KaiweServices(
      modelRuntimeSettingsStore: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.cerebras,
          allowNonLocalModels: true,
          cloudProvider: CloudModelProvider.cerebras,
          studioActiveModelId: KaiweModelIds.cerebrasGemma4,
        ),
      ),
      draftEditorProgressStore: progressStore,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: services,
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await _pumpAsyncFrames(tester, 8);
    final generate = find.text('Generate Lesson Plan');
    await tester.ensureVisible(generate);
    await tester.tap(generate);
    await _pumpUntil(
      tester,
      () => find.text('Connect Cerebras').evaluate().isNotEmpty,
    );

    expect(find.text('Connect Cerebras'), findsOneWidget);
    expect(find.text('Open Settings'), findsOneWidget);
    expect(find.textContaining('Save an OpenRouter API key'), findsNothing);
  });

  testWidgets('interrupted partial lesson plan remains retryable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final sourcePackage = buildSampleFractionsPackage();
    final package = sourcePackage.copyWith(
      course: sourcePackage.course.copyWith(lessons: const []),
    );
    final progressStore = MemoryDraftEditorProgressStore({
      package.manifest.packageId: DraftEditorProgress(
        packageId: package.manifest.packageId,
        currentStep: 2,
        maxUnlockedStep: 2,
        completedSteps: const {1},
      ),
    });
    final services = KaiweServices(
      inferenceRouter: InferenceRouter(
        clients: [const _InterruptedLessonPlanClient()],
      ),
      draftEditorProgressStore: progressStore,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: services,
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await _pumpAsyncFrames(tester, 8);

    final generate = find.text('Generate Lesson Plan');
    expect(generate, findsOneWidget);
    await tester.ensureVisible(generate);
    await tester.tap(generate);
    await _pumpUntil(
      tester,
      () => find
          .text('OpenRouter could not complete this request')
          .evaluate()
          .isNotEmpty,
    );

    expect(
      find.text('OpenRouter could not complete this request'),
      findsOneWidget,
    );
    expect(
      find.text('The lesson-plan stream was interrupted for this test.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Proceed'), findsNothing);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Generate Lesson Plan'), findsOneWidget);
    final restored = progressStore.loadProgress(package.manifest.packageId);
    expect(restored.lessonPlanStatus, DraftLessonPlanStatus.failed);
    expect(restored.lessonPlanJson, isEmpty);
    expect(restored.completedSteps, isNot(contains(2)));
  });

  testWidgets('reviewed lesson-plan edits restore before Proceed', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final sourcePackage = buildSampleFractionsPackage();
    final package = sourcePackage.copyWith(
      course: sourcePackage.course.copyWith(lessons: const []),
    );
    final progressStore = MemoryDraftEditorProgressStore({
      package.manifest.packageId: DraftEditorProgress(
        packageId: package.manifest.packageId,
        currentStep: 2,
        maxUnlockedStep: 2,
        completedSteps: const {1},
        lessonPlanJson: _readyLessonPlanJson,
        lessonPlanStatus: DraftLessonPlanStatus.ready,
      ),
    });

    Future<void> pumpEditor() async {
      await tester.pumpWidget(
        MaterialApp(
          home: KaiweScope(
            services: KaiweServices(draftEditorProgressStore: progressStore),
            child: DraftEditorScreen(
              course: StudioCourse.fromLearnPackage(package),
              package: package,
            ),
          ),
        ),
      );
      await _pumpAsyncFrames(tester, 8);
    }

    await pumpEditor();
    expect(find.byKey(const ValueKey('clean-markdown-editor')), findsNothing);
    expect(find.byKey(const ValueKey('native-editor-page')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('native-editor-block-card')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('native-editor-blocks')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('native-editor-block-card')),
      findsWidgets,
    );

    final paragraph = find.text('Fractions describe equal parts of a whole.');
    await tester.ensureVisible(paragraph);
    await tester.pumpAndSettle();
    await tester.tap(paragraph);
    await tester.pump(const Duration(milliseconds: 250));

    final editor = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.controller?.text ==
              'Fractions describe equal parts of a whole.',
    );
    expect(editor, findsOneWidget);
    await tester.enterText(
      editor,
      'Reviewed fractions connect equal parts to sharing oranges.',
    );
    await _pumpUntil(
      tester,
      () =>
          (progressStore
                          .loadProgress(package.manifest.packageId)
                          .lessonPlanJson['lessonPlan']
                      as String? ??
                  '')
              .contains('Reviewed fractions'),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await pumpEditor();
    final restoredParagraph = find.text(
      'Reviewed fractions connect equal parts to sharing oranges.',
    );
    await tester.ensureVisible(restoredParagraph);
    await tester.pumpAndSettle();
    await tester.tap(restoredParagraph);
    await tester.pump(const Duration(milliseconds: 250));

    final restoredEditor = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.controller?.text.contains('Reviewed fractions') == true,
    );
    expect(restoredEditor, findsOneWidget);
    expect(find.text('Proceed'), findsOneWidget);
  });

  testWidgets('failed review save keeps a ready plan retryable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final sourcePackage = buildSampleFractionsPackage();
    final package = sourcePackage.copyWith(
      course: sourcePackage.course.copyWith(lessons: const []),
    );
    final readyProgress = DraftEditorProgress(
      packageId: package.manifest.packageId,
      currentStep: 2,
      maxUnlockedStep: 2,
      completedSteps: const {1},
      lessonPlanJson: _readyLessonPlanJson,
      lessonPlanStatus: DraftLessonPlanStatus.ready,
    );
    final progressStore = _FailingDraftEditorProgressStore(readyProgress);

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(draftEditorProgressStore: progressStore),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await _pumpAsyncFrames(tester, 8);

    final proceed = find.text('Proceed');
    await tester.ensureVisible(proceed);
    await tester.pumpAndSettle();
    await tester.tap(proceed);
    await _pumpUntil(
      tester,
      () => find
          .text('Could not save the reviewed lesson plan. Try again.')
          .evaluate()
          .isNotEmpty,
    );

    expect(find.text('Proceed'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(progressStore.saveAttempts, 1);
    final restored = progressStore.loadProgress(package.manifest.packageId);
    expect(restored.lessonPlanStatus, DraftLessonPlanStatus.ready);
    expect(restored.lessonPlanJson, isNotEmpty);
  });
}

const _readyLessonPlanJson = <String, dynamic>{
  'title': 'Fractions',
  'subject': 'Mathematics',
  'grade': 'Primary 3',
  'curriculum': 'NERDC (Nigeria)',
  'language': 'English',
  'lessonPlan':
      '## Fractions Around Us\n\nFractions describe equal parts of a whole.',
  'objectives': [
    'Students will be able to identify equal parts of a whole.',
    'Students will be able to compare halves and quarters.',
  ],
  'goals': ['Use familiar sharing examples.'],
  'subModules': ['Wholes and Parts', 'Halves'],
};

class _InterruptedLessonPlanClient implements InferenceClient {
  const _InterruptedLessonPlanClient();

  @override
  InferenceRoute get route => InferenceRoute.openRouter;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) {
    throw UnsupportedError('The interrupted stream must not be repaired.');
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    final partial = jsonEncode({
      'lessonPlan':
          '## Fractions Around Us\n\nA plausible partial plan that must not unlock Proceed.',
      'objectives': [
        'Students will be able to identify equal parts of a whole.',
        'Students will be able to compare halves and quarters.',
      ],
      'goals': ['Use familiar sharing examples.'],
      'subModules': ['Wholes and Parts', 'Halves'],
    });
    yield InferenceStreamChunk(
      route: route,
      textDelta: partial,
      accumulatedText: partial,
    );
    throw const InferenceUnavailableException(
      'The lesson-plan stream was interrupted for this test.',
    );
  }
}

class _FailingDraftEditorProgressStore implements DraftEditorProgressStore {
  _FailingDraftEditorProgressStore(this._progress);

  final DraftEditorProgress _progress;
  int saveAttempts = 0;

  @override
  DraftEditorProgress loadProgress(String packageId) => _progress;

  @override
  Future<void> saveProgress(DraftEditorProgress progress) async {
    saveAttempts++;
    throw StateError('Simulated lesson-plan checkpoint failure.');
  }
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var attempt = 0; attempt < 60; attempt++) {
    if (condition()) return;
    await _pumpAsyncFrames(tester, 1);
  }
  throw StateError('Timed out waiting for lesson-plan recovery state.');
}

Future<void> _pumpAsyncFrames(WidgetTester tester, int count) async {
  for (var frame = 0; frame < count; frame++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}
