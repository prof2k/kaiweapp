import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/studio/models/studio_course.dart';
import 'package:kaiwe/studio/screens/draft_editor_screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'teacher reviews a plan and sees parallel module generation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final sourcePackage = buildSampleFractionsPackage();
      final package = sourcePackage.copyWith(
        course: sourcePackage.course.copyWith(lessons: const []),
      );
      final client = _TeacherAuthoringInferenceClient();
      addTearDown(client.releaseModules);
      final services = KaiweServices(
        inferenceRouter: InferenceRouter(clients: [client]),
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
      await _pumpFrames(tester, 6);

      expect(find.text('Add your existing lesson notes.'), findsOneWidget);
      await tester.tap(find.text('Add Text'));
      await _pumpFrames(tester, 3);
      await tester.enterText(
        find.byType(TextField).last,
        'Fractions show equal parts of a whole, such as sharing an orange.',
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

      expect(find.textContaining('Fractions show equal parts'), findsOneWidget);
      await tester.tap(find.text('Generate Lesson Plan'));
      await _pumpUntil(
        tester,
        () => find.text('Proceed').evaluate().isNotEmpty,
      );

      expect(find.text('Wholes and Parts'), findsWidgets);
      expect(find.text('Halves'), findsWidgets);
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
      await tester.runAsync(
        () => client.modulesStarted.timeout(const Duration(seconds: 10)),
      );
      await _pumpFrames(tester, 2);

      expect(client.maxConcurrentModules, 2);
      expect(
        find.byKey(const ValueKey('module-build-overview')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('module-generation-card:0')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('module-generation-card:1')),
        findsOneWidget,
      );

      client.releaseModules();
      await tester.runAsync(
        () => client.modulesCompleted.timeout(const Duration(seconds: 10)),
      );
      await _pumpUntil(
        tester,
        () => find
            .byKey(const ValueKey('module-build-overview'))
            .evaluate()
            .isEmpty,
      );

      expect(find.text('Wholes and Parts'), findsWidgets);
      expect(find.text('Halves'), findsWidgets);
      expect(services.repository.packages.single.course.lessons, hasLength(2));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

Future<void> _bringIntoTapArea(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _pumpFrames(tester, 1);
  final scrollable = Scrollable.of(tester.element(finder));
  final center = tester.getCenter(finder, warnIfMissed: false);
  const targetY = 650.0;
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

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    if (condition()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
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

class _TeacherAuthoringInferenceClient implements InferenceClient {
  final Completer<void> _moduleRelease = Completer<void>();
  final Completer<void> _modulesStarted = Completer<void>();
  final Completer<void> _modulesCompleted = Completer<void>();
  int activeModules = 0;
  int maxConcurrentModules = 0;
  int completedModules = 0;

  Future<void> get modulesStarted => _modulesStarted.future;

  Future<void> get modulesCompleted => _modulesCompleted.future;

  void releaseModules() {
    if (!_moduleRelease.isCompleted) _moduleRelease.complete();
  }

  @override
  Future<bool> get isAvailable async => true;

  @override
  InferenceRoute get route => InferenceRoute.openRouter;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) {
    throw StateError('This test expects streaming inference only.');
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    if (request.purpose == 'generate_lesson_plan') {
      const structured = <String, Object?>{
        'lessonPlan':
            '## Fractions Around Us\n\nUse familiar sharing examples to explain equal parts.',
        'objectives': [
          'Identify equal parts of a whole.',
          'Compare halves with a whole.',
        ],
        'goals': ['Use familiar objects and short checks for understanding.'],
        'subModules': ['Wholes and Parts', 'Halves'],
      };
      yield InferenceStreamChunk(
        route: route,
        textDelta: '{}',
        accumulatedText: '{}',
        structured: structured,
        done: true,
      );
      return;
    }

    if (request.purpose != 'generate_submodule') {
      throw StateError('Unexpected request purpose: ${request.purpose}');
    }

    final second = request.prompt.contains('"id": "submodule-2"');
    final number = second ? 2 : 1;
    final title = second ? 'Halves' : 'Wholes and Parts';
    activeModules++;
    if (activeModules > maxConcurrentModules) {
      maxConcurrentModules = activeModules;
    }
    if (activeModules == 2 && !_modulesStarted.isCompleted) {
      _modulesStarted.complete();
    }

    final partial =
        '{"id":"submodule-$number","title":"$title","content":['
        '{"id":"submodule-$number-intro","type":"markdown",'
        '"content":"## $title\\n\\nDrafting a familiar sharing example';
    try {
      yield InferenceStreamChunk(
        route: route,
        textDelta: partial,
        accumulatedText: partial,
      );
      await _moduleRelease.future;
      final completeText = '$partial."}]}';
      yield InferenceStreamChunk(
        route: route,
        textDelta: '."}]}',
        accumulatedText: completeText,
        structured: {
          'id': 'submodule-$number',
          'title': title,
          'content': [
            {
              'id': 'submodule-$number-intro',
              'type': 'markdown',
              'content':
                  '## $title\n\nShare one orange equally to see $title in action.',
              'config': null,
            },
          ],
        },
        done: true,
      );
    } finally {
      activeModules--;
      completedModules++;
      if (completedModules == 2 && !_modulesCompleted.isCompleted) {
        _modulesCompleted.complete();
      }
    }
  }
}
