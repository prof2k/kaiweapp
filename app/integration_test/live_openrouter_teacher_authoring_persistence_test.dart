import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/inference/openrouter_gemma_client.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:kaiwe/data/repositories/draft_editor_progress_store.dart';
import 'package:kaiwe/data/repositories/learn_package_store.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/studio/models/studio_course.dart';
import 'package:kaiwe/studio/screens/draft_editor_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _runLive = bool.fromEnvironment(
  'KAIWE_RUN_LIVE_OPENROUTER_TEACHER_AUTHORING',
);
const _definedApiKey = String.fromEnvironment('OPENROUTER_API_KEY');
const _surfaceSize = Size(1600, 1600);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'live teacher authoring persists and restores without new inference',
    (tester) async {
      final apiKey = await _loadApiKey();
      expect(
        apiKey,
        isNotEmpty,
        reason:
            'Save an OpenRouter key in Kaiwe Settings or pass '
            '--dart-define=OPENROUTER_API_KEY=your_key.',
      );

      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final liveClient = _ObservedOpenRouterClient(
        OpenRouterGemmaClient(apiKeyOverride: apiKey),
      );
      addTearDown(liveClient.releaseModules);

      await tester.binding.setSurfaceSize(_surfaceSize);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final sourcePackage = buildSampleFractionsPackage();
      final package = sourcePackage.copyWith(
        course: sourcePackage.course.copyWith(lessons: const []),
      );
      final services = _buildServices(
        preferences: preferences,
        inferenceClient: liveClient,
      );
      await services.repository.addPackage(package);

      await _pumpEditor(tester, services, package);

      expect(find.text('Add your existing lesson notes.'), findsOneWidget);
      await tester.tap(find.text('Add Text'));
      await _pumpFrames(tester, 3);
      await tester.enterText(
        find.byType(TextField).last,
        'Teach fractions through sharing one orange equally. Create exactly '
        'two concise submodules: equal parts and halves. Each module needs a '
        'short explanation and a multiple-choice understanding check.',
      );
      await tester.tap(find.text('Add Text').last);
      await _pumpFrames(tester, 5);
      expect(find.text('Typed notes'), findsOneWidget);

      final addContentNext = find.text('Next').last;
      await _bringIntoTapArea(tester, addContentNext);
      await tester.tap(addContentNext);
      await _pumpUntil(
        tester,
        () => find.text('Generate Lesson Plan').evaluate().isNotEmpty,
      );

      await tester.tap(find.text('Generate Lesson Plan'));
      await _pumpUntil(
        tester,
        () => find.text('Proceed').evaluate().isNotEmpty,
        timeout: const Duration(minutes: 4),
      );

      final generatedPlanProgress = services.draftEditorProgressStore
          .loadProgress(package.manifest.packageId);
      final plannedSubmodules =
          generatedPlanProgress.lessonPlanJson['subModules'] as List<dynamic>;
      expect(liveClient.lessonPlanRequests, greaterThanOrEqualTo(1));
      expect(
        generatedPlanProgress.lessonPlanStatus,
        DraftLessonPlanStatus.ready,
      );
      expect(plannedSubmodules.length, greaterThanOrEqualTo(2));

      final proceed = find.text('Proceed');
      await _bringIntoTapArea(tester, proceed);
      await tester.tap(proceed);
      await _pumpUntil(
        tester,
        () => find
            .text('Define the objectives of this course.')
            .evaluate()
            .isNotEmpty,
      );

      final objectivesNext = find.text('Next').last;
      await _bringIntoTapArea(tester, objectivesNext);
      await tester.tap(objectivesNext);
      await _pumpFrames(tester, 2);
      await tester.runAsync(
        () => liveClient.twoModulesStarted.timeout(const Duration(minutes: 2)),
      );
      await _pumpFrames(tester, 8);

      expect(liveClient.maxConcurrentModules, greaterThanOrEqualTo(2));
      expect(
        find.byKey(const ValueKey('module-build-overview')),
        findsOneWidget,
      );
      final firstCard = find.byKey(const ValueKey('module-generation-card:0'));
      final secondCard = find.byKey(const ValueKey('module-generation-card:1'));
      expect(firstCard, findsOneWidget);
      expect(secondCard, findsOneWidget);
      final viewport = Offset.zero & _surfaceSize;
      expect(tester.getRect(firstCard).overlaps(viewport), isTrue);
      expect(tester.getRect(secondCard).overlaps(viewport), isTrue);

      liveClient.releaseModules();
      await _pumpUntil(
        tester,
        () => find
            .byKey(const ValueKey('module-build-overview'))
            .evaluate()
            .isEmpty,
        timeout: const Duration(minutes: 8),
      );

      final generatedPackage = services.repository.userPackages.singleWhere(
        (candidate) =>
            candidate.manifest.packageId == package.manifest.packageId,
      );
      expect(
        generatedPackage.course.lessons,
        hasLength(plannedSubmodules.length),
      );
      expect(liveClient.submoduleRequests, plannedSubmodules.length);
      expect(
        generatedPackage.course.lessons.every(
          (lesson) => lesson.blocks.isNotEmpty,
        ),
        isTrue,
      );
      expect(
        services.draftEditorProgressStore
            .loadProgress(package.manifest.packageId)
            .generatedLessonsBySubmoduleId,
        hasLength(plannedSubmodules.length),
      );

      for (var index = 0; index < plannedSubmodules.length; index++) {
        final label = index == plannedSubmodules.length - 1
            ? 'Complete Modules'
            : 'Next Lesson';
        await _pumpUntil(tester, () => find.text(label).evaluate().isNotEmpty);
        final action = find.text(label).last;
        await _bringIntoTapArea(tester, action);
        await tester.tap(action);
        await _pumpFrames(tester, 5);
      }
      await _pumpUntil(
        tester,
        () => find
            .text('Tune mastery, language, and classroom behavior.')
            .evaluate()
            .isNotEmpty,
      );
      await _pumpUntil(
        tester,
        () => services.draftEditorProgressStore
            .loadProgress(package.manifest.packageId)
            .completedSteps
            .contains(4),
      );

      final inferenceRequestsBeforeRestore = liveClient.totalRequests;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final failOnInference = _FailOnInferenceClient();
      final freshServices = _buildServices(
        preferences: await SharedPreferences.getInstance(),
        inferenceClient: failOnInference,
      );
      final restoredPackage = freshServices.repository.userPackages.singleWhere(
        (candidate) =>
            candidate.manifest.packageId == package.manifest.packageId,
      );
      final restoredProgress = freshServices.draftEditorProgressStore
          .loadProgress(package.manifest.packageId);

      expect(
        restoredPackage.course.lessons,
        hasLength(plannedSubmodules.length),
      );
      expect(
        restoredProgress.generatedLessonsBySubmoduleId,
        hasLength(plannedSubmodules.length),
      );
      expect(restoredProgress.currentStep, 5);
      expect(restoredProgress.completedSteps, contains(4));

      await _pumpEditor(tester, freshServices, restoredPackage);
      expect(
        find.text('Tune mastery, language, and classroom behavior.'),
        findsOneWidget,
      );
      await tester.tap(find.text('4. Modules'));
      await _pumpFrames(tester, 8);

      for (final lesson in restoredPackage.course.lessons.take(2)) {
        expect(find.text(lesson.title), findsWidgets);
      }
      expect(find.byKey(const ValueKey('module-build-overview')), findsNothing);
      expect(failOnInference.totalRequests, 0);
      expect(liveClient.totalRequests, inferenceRequestsBeforeRestore);
    },
    skip: !_runLive,
    timeout: const Timeout(Duration(minutes: 15)),
  );
}

KaiweServices _buildServices({
  required SharedPreferences preferences,
  required InferenceClient inferenceClient,
}) {
  return KaiweServices(
    inferenceRouter: InferenceRouter(
      clients: [inferenceClient],
      preferredRoute: () => InferenceRoute.openRouter,
      allowFallback: () => false,
    ),
    learnPackageStore: SharedPreferencesLearnPackageStore(preferences),
    draftEditorProgressStore: SharedPreferencesDraftEditorProgressStore(
      preferences,
    ),
  );
}

Future<void> _pumpEditor(
  WidgetTester tester,
  KaiweServices services,
  LearnPackage package,
) async {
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
  await _pumpFrames(tester, 8);
}

Future<void> _bringIntoTapArea(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _pumpFrames(tester, 1);
  final scrollable = Scrollable.of(tester.element(finder));
  final center = tester.getCenter(finder, warnIfMissed: false);
  const targetY = 900.0;
  final nextOffset = (scrollable.position.pixels + center.dy - targetY)
      .clamp(
        scrollable.position.minScrollExtent,
        scrollable.position.maxScrollExtent,
      )
      .toDouble();
  scrollable.position.jumpTo(nextOffset);
  await _pumpFrames(tester, 2);
  expect(finder.hitTestable(), findsOneWidget);
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (condition()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  throw StateError('Timed out waiting for the teacher authoring UI.');
}

Future<void> _pumpFrames(WidgetTester tester, int count) async {
  for (var frame = 0; frame < count; frame++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Future<String> _loadApiKey() async {
  final defined = _definedApiKey.trim();
  if (defined.isNotEmpty) return defined;
  final preferences = await SharedPreferences.getInstance();
  final store = await SharedPreferencesModelRuntimeSettingsStore.load(
    preferences,
  );
  return store.loadSettings().openRouterApiKey.trim();
}

class _ObservedOpenRouterClient implements InferenceClient {
  _ObservedOpenRouterClient(this._delegate);

  final OpenRouterGemmaClient _delegate;
  final Completer<void> _twoModulesStarted = Completer<void>();
  final Completer<void> _moduleRelease = Completer<void>();
  int lessonPlanRequests = 0;
  int submoduleRequests = 0;
  int activeModules = 0;
  int maxConcurrentModules = 0;
  int totalRequests = 0;

  Future<void> get twoModulesStarted => _twoModulesStarted.future;

  void releaseModules() {
    if (!_moduleRelease.isCompleted) _moduleRelease.complete();
  }

  @override
  Future<bool> get isAvailable => _delegate.isAvailable;

  @override
  InferenceRoute get route => _delegate.route;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) {
    totalRequests++;
    if (request.purpose == 'generate_lesson_plan') lessonPlanRequests++;
    return _delegate.complete(request);
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    totalRequests++;
    if (request.purpose == 'generate_lesson_plan') {
      lessonPlanRequests++;
      yield* _delegate.completeStream(request);
      return;
    }
    if (request.purpose != 'generate_submodule') {
      yield* _delegate.completeStream(request);
      return;
    }

    submoduleRequests++;
    activeModules++;
    if (activeModules > maxConcurrentModules) {
      maxConcurrentModules = activeModules;
    }
    if (activeModules >= 2 && !_twoModulesStarted.isCompleted) {
      _twoModulesStarted.complete();
    }
    try {
      await _moduleRelease.future;
      yield* _delegate.completeStream(request);
    } finally {
      activeModules--;
    }
  }
}

class _FailOnInferenceClient implements InferenceClient {
  int totalRequests = 0;

  @override
  Future<bool> get isAvailable async => true;

  @override
  InferenceRoute get route => InferenceRoute.openRouter;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) {
    totalRequests++;
    throw StateError('Restoration unexpectedly requested new inference.');
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    totalRequests++;
    throw StateError('Restoration unexpectedly requested new inference.');
  }
}
