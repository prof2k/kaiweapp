import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/apple_inference_client.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/ai/prompts/prompt_templates.dart';
import 'package:kaiwe/data/services/student_media_capture_service.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/playground/screens/playground_screen.dart';
import 'package:kaiwe/playground/view_models/playground_view_model.dart';
import 'package:kaiwe/shared/widgets/course_hero_header.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('lesson text, quiz choices and feedback render course markup', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const block = LessonBlock(
      id: 'fraction-check',
      type: LessonBlockType.multipleChoice,
      question: QuestionBlock(
        id: 'fraction-question',
        question: 'What does a *fraction* describe?',
        options: [
          r'**Whole** $\rightarrow$ complete',
          'Equal parts of a whole',
        ],
        correctIndex: 1,
        hint: 'Think about equal parts.',
        explanations: {
          0: r'**Try again:** fraction $\to$ equal parts.',
          1: 'Yes. Fractions describe equal parts of a whole.',
        },
      ),
    );
    final package = _packageWithLessons(const [
      LessonDraft(
        id: 'fraction-lesson',
        title: 'Fractions',
        blocks: [
          LessonBlock(
            id: 'fraction-intro',
            type: LessonBlockType.paragraph,
            text: '## Teaching Sequence\n\n- **Divide** into equal parts.',
          ),
          LessonBlock(
            id: 'takeaway',
            type: LessonBlockType.highlight,
            text: 'Look for equal parts.',
          ),
          block,
        ],
      ),
      LessonDraft(id: 'next-lesson', title: 'Equivalent fractions', blocks: []),
    ]);
    final client = _FirebaseTestClient(
      route: InferenceRoute.appleFoundationModels,
    );
    final services = KaiweServices(
      inferenceRouter: InferenceRouter(clients: [client]),
    );
    final viewModel = PlaygroundViewModel(
      package: package,
      tutorService: services.tutorService,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: services,
          child: StudentLessonScreen(
            viewModel: viewModel,
            initialLessonIndex: 0,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final wrongChoice = find.byKey(
      const ValueKey('playground-choice:fraction-check:0'),
    );
    expect(find.text('Teaching Sequence'), findsOneWidget);
    expect(find.text('Divide into equal parts.'), findsOneWidget);
    expect(wrongChoice, findsNothing);
    await _understand(tester);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    _expectLessonCardBelowHeader(tester);
    expect(find.text('Do you have a question?'), findsOneWidget);
    expect(find.text('Look for equal parts.'), findsOneWidget);
    expect(find.text('Teaching Sequence'), findsNothing);
    await _tapVisible(tester, find.widgetWithText(ExpansionTile, 'Notes'));
    expect(find.text('Teaching Sequence'), findsOneWidget);
    expect(wrongChoice, findsNothing);
    await _understand(tester);
    expect(find.text('Think about equal parts.'), findsNothing);
    await _tapVisible(tester, find.text('Hint'));
    expect(find.text('Think about equal parts.'), findsOneWidget);
    await _tapVisible(tester, find.text('Ask Fyre'));
    await tester.pump(const Duration(milliseconds: 400));
    final composer = find
        .widgetWithText(TextField, 'Ask for a hint...')
        .hitTestable();
    await tester.enterText(composer.last, 'What should I think about?');
    await tester.tap(find.byIcon(Icons.arrow_upward).hitTestable().last);
    await tester.pump(const Duration(milliseconds: 100));
    expect(client.lastRequest?.systemPrompt, PromptTemplates.quizHelp);
    expect(
      client.lastRequest?.context.keys,
      containsAll(['question', 'options']),
    );
    expect(client.lastRequest?.context.keys, isNot(contains('correctIndex')));
    await tester.tap(find.byTooltip('Close Fyre').hitTestable().last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('What does a fraction describe?'), findsOneWidget);
    expect(
      find.descendant(of: wrongChoice, matching: find.text('Whole → complete')),
      findsOneWidget,
    );
    await Scrollable.ensureVisible(tester.element(wrongChoice), alignment: .5);
    await tester.pump();
    expect(wrongChoice.hitTestable(), findsOneWidget);
    await tester.tap(wrongChoice);
    await tester.pump(const Duration(milliseconds: 100));

    expect(viewModel.selectedChoiceIndexes(block), {0});
    expect(viewModel.isBlockCorrect(block), isFalse);
    expect(viewModel.feedbackBlockId, block.id);
    expect(
      find.byKey(const ValueKey('playground-feedback:fraction-check')),
      findsOneWidget,
    );
    expect(find.text('Try again: fraction → equal parts.'), findsOneWidget);
    expect(
      find.descendant(of: wrongChoice, matching: find.byIcon(Icons.close)),
      findsOneWidget,
    );
    expect(find.text('Unlocked'), findsNothing);
    final correctChoice = find.byKey(
      const ValueKey('playground-choice:fraction-check:1'),
    );
    await _tapVisible(tester, correctChoice);
    expect(find.text('Unlocked'), findsOneWidget);
    expect(find.text('Module 2 · Equivalent fractions'), findsOneWidget);
    expect(viewModel.isLessonUnlocked(1), isTrue);
    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    _expectLessonCardBelowHeader(tester);
    expect(viewModel.selectedLessonIndex, 1);
    expect(viewModel.selectedStage, LessonStage.notes);
  });

  testWidgets('multi-select choices toggle and submit as one set', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1280, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const block = LessonBlock(
      id: 'multi-check',
      type: LessonBlockType.multipleChoice,
      question: QuestionBlock(
        id: 'multi-question',
        question: 'Which are unit fractions?',
        options: ['1/2', '2/3', '1/4'],
        correctIndex: 0,
        questionType: 'multipleChoice',
        correctIndexes: [0, 2],
        hint: 'A unit fraction has one as its numerator.',
      ),
    );
    final package = _packageWithLessons(const [
      LessonDraft(id: 'multi-lesson', title: 'Unit fractions', blocks: [block]),
    ]);
    final client = _FirebaseTestClient();
    final services = KaiweServices(
      inferenceRouter: InferenceRouter(clients: [client]),
    );
    final viewModel = PlaygroundViewModel(
      package: package,
      tutorService: services.tutorService,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: services,
          child: StudentLessonScreen(
            viewModel: viewModel,
            initialLessonIndex: 0,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await viewModel.advanceLessonStage();
    await viewModel.advanceLessonStage();
    await tester.pump();

    final firstChoice = find.byKey(
      const ValueKey('playground-choice:multi-check:0'),
    );
    final secondCorrectChoice = find.byKey(
      const ValueKey('playground-choice:multi-check:2'),
    );
    await tester.ensureVisible(firstChoice);
    await tester.tap(firstChoice);
    await tester.pump();
    await tester.ensureVisible(secondCorrectChoice);
    await tester.tap(secondCorrectChoice);
    await tester.pump();

    expect(viewModel.selectedChoiceIndexes(block), {0, 2});
    expect(
      find.descendant(of: firstChoice, matching: find.byIcon(Icons.check_box)),
      findsOneWidget,
    );
    expect(viewModel.isBlockCorrect(block), isNull);

    final submit = find.byKey(
      const ValueKey('playground-multi-submit:multi-check'),
    );
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump(const Duration(milliseconds: 100));

    expect(viewModel.isBlockCorrect(block), isTrue);
    expect(viewModel.isBlockComplete(block), isTrue);
    expect(client.requestCount, 0);
    await tester.pump();
    expect(find.text('Course complete'), findsOneWidget);
  });

  testWidgets(
    'tutor streams one cloud bubble when Apple fails before its first chunk',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final package = _packageWithLessons(const [
        LessonDraft(id: 'help-lesson', title: 'Fraction help', blocks: []),
      ]);
      final reply = StreamController<InferenceStreamChunk>(sync: true);
      final client = _FirebaseTestClient(tutorReply: reply.stream);
      final apple = _FirebaseTestClient(
        route: InferenceRoute.appleFoundationModels,
        failure: const InferenceUnavailableException('Device busy.'),
      );
      final services = KaiweServices(
        inferenceRouter: InferenceRouter(
          clients: [
            AppleInferenceClient(
              systemModel: apple,
              cloudModel: client,
              allowCloud: () => true,
            ),
          ],
        ),
      );
      final viewModel = PlaygroundViewModel(
        package: package,
        tutorService: services.tutorService,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: KaiweScope(
            services: services,
            child: StudentLessonScreen(
              viewModel: viewModel,
              initialLessonIndex: 0,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      await tester.enterText(find.byType(TextField), 'Can you explain halves?');
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pump();
      expect(apple.requestCount, 1);
      expect(client.requestCount, 1);
      expect(find.text('On-device'), findsNothing);
      expect(find.text('Continuing in the cloud…'), findsNothing);
      reply.add(
        const InferenceStreamChunk(
          route: InferenceRoute.firebaseAI,
          textDelta: 'One',
          accumulatedText: 'One',
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump();
      expect(find.text('One'), findsOneWidget);
      expect(find.text('Cloud'), findsOneWidget);
      reply.add(
        const InferenceStreamChunk(
          route: InferenceRoute.firebaseAI,
          textDelta: ' half',
          accumulatedText: 'One half',
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump();
      expect(find.text('One'), findsNothing);
      expect(find.text('One half'), findsOneWidget);
      reply.add(
        const InferenceStreamChunk(
          route: InferenceRoute.firebaseAI,
          textDelta: '',
          accumulatedText: 'One half',
          done: true,
        ),
      );
      unawaited(reply.close());
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump();
      expect(find.text('One half'), findsOneWidget);
      expect(find.text('Cloud'), findsOneWidget);
      expect(client.requestCount, 1);
      expect(client.lastRequest?.context['currentLessonId'], 'help-lesson');
      expect(viewModel.kaiweAiHelpInteractionCount, 1);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'audio answer control records, stops, and submits injected bytes',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(1280, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const block = LessonBlock(
        id: 'audio-check',
        type: LessonBlockType.audioResponse,
        prompt: 'Explain the pattern aloud.',
      );
      final package = _packageWithLessons(const [
        LessonDraft(id: 'audio-lesson', title: 'Pattern talk', blocks: [block]),
      ]);
      final client = _FirebaseTestClient(correct: true);
      final services = KaiweServices(
        inferenceRouter: InferenceRouter(clients: [client]),
      );
      final captureService = _WidgetMediaCaptureService(
        StudentMediaCapture(
          kind: StudentMediaKind.audio,
          name: 'spoken-answer.wav',
          mimeType: 'audio/wav',
          bytes: Uint8List.fromList(const [4, 3, 2, 1]),
        ),
      );
      final viewModel = PlaygroundViewModel(
        package: package,
        tutorService: services.tutorService,
        mediaCaptureService: captureService,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: KaiweScope(
            services: services,
            child: StudentLessonScreen(
              viewModel: viewModel,
              initialLessonIndex: 0,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      await viewModel.advanceLessonStage();
      await viewModel.advanceLessonStage();
      await tester.pump();

      final audioAction = find.byKey(
        const ValueKey('playground-audio:audio-check'),
      );
      await tester.ensureVisible(audioAction);
      expect(find.text('Record answer'), findsOneWidget);
      await tester.tap(audioAction);
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Stop & submit'), findsOneWidget);
      expect(viewModel.isRecordingAudio(block), isTrue);
      expect(client.requestCount, 0);

      await tester.tap(audioAction);
      await tester.pump(const Duration(milliseconds: 200));

      expect(client.lastRequest?.attachments.single.bytes, [4, 3, 2, 1]);
      expect(viewModel.isBlockComplete(block), isTrue);
      expect(find.text('Evaluated'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('lesson route defers selection notifications until after build', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = _packageWithLessons(const [
      LessonDraft(id: 'lesson-1', title: 'First lesson', blocks: []),
      LessonDraft(id: 'lesson-2', title: 'Second lesson', blocks: []),
    ]);
    final services = KaiweServices(
      inferenceRouter: const InferenceRouter(clients: []),
    );
    final viewModel = PlaygroundViewModel(
      package: package,
      tutorService: services.tutorService,
    );
    viewModel.markSelectedLessonUnderstood();
    viewModel.advanceSelectedLesson();
    viewModel.selectLesson(0);
    expect(viewModel.isLessonUnlocked(1), isTrue);

    await tester.pumpWidget(
      KaiweScope(
        services: services,
        child: MaterialApp(
          home: AnimatedBuilder(
            animation: viewModel,
            builder: (context, _) {
              return Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => StudentLessonScreen(
                            viewModel: viewModel,
                            initialLessonIndex: 1,
                          ),
                        ),
                      );
                    },
                    child: const Text('Open lesson'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open lesson'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(viewModel.selectedLessonIndex, 1);
  });
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 650));
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 650));
  await tester.pump();
}

Future<void> _understand(WidgetTester tester) =>
    _tapVisible(tester, find.text('I understand'));

LearnPackage _packageWithLessons(List<LessonDraft> lessons) {
  final source = buildSampleFractionsPackage();
  return source.copyWith(course: source.course.copyWith(lessons: lessons));
}

class _FirebaseTestClient implements InferenceClient {
  _FirebaseTestClient({
    this.correct = false,
    this.route = InferenceRoute.firebaseAI,
    this.tutorReply,
    this.failure,
  });

  final bool correct;
  final Exception? failure;
  final Stream<InferenceStreamChunk>? tutorReply;
  int requestCount = 0;
  InferenceRequest? lastRequest;

  @override
  Future<bool> get isAvailable async => true;

  @override
  final InferenceRoute route;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    requestCount++;
    lastRequest = request;
    return InferenceResponse(
      route: route,
      text: correct ? 'Correct.' : 'Cloud help is available.',
      structured: correct
          ? const {'message': 'Correct.', 'correct': true}
          : const {},
    );
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    if (failure case final error?) {
      requestCount++;
      throw error;
    }
    if (tutorReply case final stream?) {
      requestCount++;
      lastRequest = request;
      yield* stream;
      return;
    }
    final result = await complete(request);
    yield InferenceStreamChunk(
      route: route,
      textDelta: result.text,
      accumulatedText: result.text,
      structured: result.structured,
      done: true,
    );
  }
}

class _WidgetMediaCaptureService implements StudentMediaCaptureService {
  _WidgetMediaCaptureService(this.audioCapture);

  final StudentMediaCapture audioCapture;
  bool recording = false;

  @override
  Future<StudentMediaAvailability> audioAvailability() async {
    return const StudentMediaAvailability.available();
  }

  @override
  Future<StudentMediaAvailability> imageAvailability() async {
    return const StudentMediaAvailability.available();
  }

  @override
  Future<void> startAudioRecording() async {
    recording = true;
  }

  @override
  Future<StudentMediaCapture> stopAudioRecording() async {
    recording = false;
    return audioCapture;
  }

  @override
  Future<void> cancelAudioRecording() async {
    recording = false;
  }

  @override
  Future<StudentMediaCapture?> selectImage() async => null;

  @override
  Future<void> dispose() async {}
}

void _expectLessonCardBelowHeader(WidgetTester tester) {
  final header = find.descendant(
    of: find.byType(StudentLessonScreen),
    matching: find.byType(SliverPersistentHeader),
  );
  final card = find
      .ancestor(
        of: find.byKey(const ValueKey('playground-lesson-card-content')),
        matching: find.byType(Container),
      )
      .first;
  final headerEnd = tester
      .getBottomLeft(
        find.descendant(of: header, matching: find.byType(CourseHeroHeader)),
      )
      .dy;
  expect(tester.getTopLeft(card).dy - headerEnd, closeTo(16, 1));
}
