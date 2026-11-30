import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/services/tutor_service.dart';
import 'package:kaiwe/data/repositories/playground_progress_store.dart';
import 'package:kaiwe/data/services/student_media_capture_service.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/models/mastery_rule.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/playground/view_models/playground_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('restores the current stage and furthest reached stage', () async {
    SharedPreferences.setMockInitialValues({});
    final package = buildSampleFractionsPackage();
    final service = TutorService(router: const InferenceRouter(clients: []));
    final original = PlaygroundViewModel(
      package: package,
      tutorService: service,
    );
    await original.advanceLessonStage();
    await original.advanceLessonStage();
    await original.showLessonStage(LessonStage.notes);

    final restored = PlaygroundViewModel(
      package: package,
      tutorService: service,
    );
    await restored.restoreProgress();
    expect(restored.selectedStage, LessonStage.notes);
    expect(restored.reachedStage, LessonStage.quiz);
    await restored.showLessonStage(LessonStage.quiz);
    expect(restored.selectedStage, LessonStage.quiz);
  });

  test('multiple-choice checks complete locally without inference', () async {
    SharedPreferences.setMockInitialValues({});
    final source = buildSampleFractionsPackage();
    final lesson = source.course.lessons.firstWhere(
      (candidate) => candidate.blocks.any(
        (block) => block.type == LessonBlockType.multipleChoice,
      ),
    );
    final package = source.copyWith(
      course: source.course.copyWith(lessons: [lesson]),
    );
    final client = _CountingInferenceClient();
    final viewModel = PlaygroundViewModel(
      package: package,
      tutorService: TutorService(router: InferenceRouter(clients: [client])),
    );
    final block = lesson.blocks.firstWhere(
      (candidate) => candidate.type == LessonBlockType.multipleChoice,
    );
    final correctIndex = block.question!.correctIndex;

    expect(viewModel.isMultiSelectQuestion(block), isFalse);
    await viewModel.answerMultipleChoice(block, correctIndex);

    expect(client.requestCount, 0);
    expect(viewModel.isBlockCorrect(block), isTrue);
    expect(viewModel.isBlockComplete(block), isTrue);
    expect(viewModel.routeLabel, 'Checked on device');
    expect(viewModel.feedback, isNotEmpty);
  });

  test('correct text feedback completes the assessment', () async {
    SharedPreferences.setMockInitialValues({});
    const block = LessonBlock(
      id: 'text-check',
      type: LessonBlockType.textInput,
      prompt: 'Explain what a fraction means.',
    );
    final client = _FeedbackInferenceClient(correct: true);
    final viewModel = PlaygroundViewModel(
      package: _packageWithBlocks([block]),
      tutorService: TutorService(router: InferenceRouter(clients: [client])),
    );

    await viewModel.answerText(
      block,
      'A fraction is an equal part of a whole.',
    );

    expect(viewModel.isBlockCorrect(block), isTrue);
    expect(viewModel.isBlockComplete(block), isTrue);
    expect(viewModel.lessonMasteryStatus(0).correctCount, 1);
    expect(client.lastRequest?.context['lessonTitle'], 'Assessment lesson');
    expect(client.lastRequest?.context['courseObjectives'], isNotEmpty);
    expect(client.lastRequest?.context['lessonContext'], isA<Map>());
  });

  test('typed feedback streams before correctness is recorded', () async {
    SharedPreferences.setMockInitialValues({});
    const block = LessonBlock(
      id: 'text-check',
      type: LessonBlockType.textInput,
      prompt: 'Explain what a fraction means.',
    );
    final finish = Completer<void>();
    final client = _FeedbackInferenceClient(
      correct: true,
      finish: finish.future,
    );
    final viewModel = PlaygroundViewModel(
      package: _packageWithBlocks([block]),
      tutorService: TutorService(router: InferenceRouter(clients: [client])),
    );
    final previewShown = Completer<void>();
    viewModel.addListener(() {
      if (viewModel.feedback == 'Part of a' && !previewShown.isCompleted) {
        previewShown.complete();
      }
    });

    final evaluation = viewModel.answerText(block, 'An equal part of a whole.');
    await previewShown.future;
    expect(viewModel.feedbackRoute, InferenceRoute.firebaseAI);
    expect(viewModel.working, isTrue);
    expect(viewModel.lessonMasteryStatus(0).correctCount, 0);
    expect(viewModel.isBlockComplete(block), isFalse);
    finish.complete();
    await evaluation;

    expect(viewModel.feedback, 'Correct.');
    expect(viewModel.working, isFalse);
    expect(viewModel.lessonMasteryStatus(0).correctCount, 1);
  });

  test('incorrect text feedback cannot create false mastery', () async {
    SharedPreferences.setMockInitialValues({});
    const block = LessonBlock(
      id: 'text-check',
      type: LessonBlockType.textInput,
      prompt: 'Explain what a fraction means.',
    );
    final viewModel = PlaygroundViewModel(
      package: _packageWithBlocks([block]),
      tutorService: TutorService(
        router: InferenceRouter(
          clients: [_FeedbackInferenceClient(correct: false)],
        ),
      ),
    );

    await viewModel.answerText(block, 'A fraction is any number.');
    await viewModel.markSelectedLessonUnderstood();

    final mastery = viewModel.lessonMasteryStatus(0);
    expect(viewModel.isBlockCorrect(block), isFalse);
    expect(viewModel.isBlockComplete(block), isFalse);
    expect(mastery.correctCount, 0);
    expect(mastery.completedChecks, 1);
    expect(mastery.checksComplete, isTrue);
    expect(mastery.masteryReached, isFalse);
    expect(mastery.readyToAdvance, isFalse);
    expect(viewModel.selectedLessonReadyToAdvance, isFalse);
  });

  test('recorded audio bytes are evaluated only after stop', () async {
    SharedPreferences.setMockInitialValues({});
    const block = LessonBlock(
      id: 'audio-check',
      type: LessonBlockType.audioResponse,
      prompt: 'Explain the pattern aloud.',
    );
    final client = _FeedbackInferenceClient(correct: true);
    final captureService = _FakeMediaCaptureService(
      audioCapture: StudentMediaCapture(
        kind: StudentMediaKind.audio,
        name: 'answer.wav',
        mimeType: 'audio/wav',
        bytes: Uint8List.fromList(const [1, 2, 3, 4]),
      ),
    );
    final viewModel = PlaygroundViewModel(
      package: _packageWithBlocks(const [block]),
      tutorService: TutorService(router: InferenceRouter(clients: [client])),
      mediaCaptureService: captureService,
    );

    await viewModel.answerAudio(block);

    expect(viewModel.isRecordingAudio(block), isTrue);
    expect(client.lastRequest, isNull);
    expect(viewModel.isBlockCorrect(block), isNull);

    await viewModel.answerAudio(block);

    expect(viewModel.isRecordingAudio(block), isFalse);
    expect(captureService.startAudioCalls, 1);
    expect(captureService.stopAudioCalls, 1);
    expect(client.lastRequest?.attachments, hasLength(1));
    expect(client.lastRequest?.attachments.single.mimeType, 'audio/wav');
    expect(client.lastRequest?.attachments.single.bytes, [1, 2, 3, 4]);
    expect(viewModel.isBlockCorrect(block), isTrue);
    expect(viewModel.isBlockComplete(block), isTrue);
  });

  test('changing lessons cancels the active audio recording', () async {
    const audioBlock = LessonBlock(
      id: 'audio-check',
      type: LessonBlockType.audioResponse,
      prompt: 'Explain the pattern aloud.',
    );
    final package = _packageWithLessons(const [
      LessonDraft(id: 'lesson-1', title: 'First', blocks: [audioBlock]),
      LessonDraft(id: 'lesson-2', title: 'Second', blocks: []),
    ]);
    final store = _ImmediateProgressStore(
      PlaygroundProgressSnapshot(
        identity: PlaygroundProgressIdentity(
          packageId: package.manifest.packageId,
          courseId: package.course.id,
        ),
        selectedLessonId: 'lesson-1',
        unlockedLessonIds: const {'lesson-1', 'lesson-2'},
      ),
    );
    final captureService = _FakeMediaCaptureService();
    final viewModel = PlaygroundViewModel(
      package: package,
      tutorService: const TutorService(router: InferenceRouter(clients: [])),
      progressStore: store,
      mediaCaptureService: captureService,
    );
    await viewModel.restoreProgress();
    await viewModel.answerAudio(audioBlock);

    await viewModel.selectLesson(1);

    expect(captureService.cancelAudioCalls, 1);
    expect(viewModel.isRecordingAudio(audioBlock), isFalse);
    expect(viewModel.selectedLessonIndex, 1);
  });

  test('disposing the controller releases an active recording', () async {
    const audioBlock = LessonBlock(
      id: 'audio-check',
      type: LessonBlockType.audioResponse,
      prompt: 'Explain the pattern aloud.',
    );
    final captureService = _FakeMediaCaptureService();
    final viewModel = PlaygroundViewModel(
      package: _packageWithBlocks(const [audioBlock]),
      tutorService: const TutorService(router: InferenceRouter(clients: [])),
      mediaCaptureService: captureService,
    );
    await viewModel.answerAudio(audioBlock);

    viewModel.dispose();
    await _nextEventLoop();

    expect(captureService.disposeCalls, 1);
  });

  test(
    'canceling image selection does not submit or grade an answer',
    () async {
      SharedPreferences.setMockInitialValues({});
      const block = LessonBlock(
        id: 'image-check',
        type: LessonBlockType.imageResponse,
        prompt: 'Upload a diagram.',
      );
      final client = _CountingInferenceClient();
      final viewModel = PlaygroundViewModel(
        package: _packageWithBlocks(const [block]),
        tutorService: TutorService(router: InferenceRouter(clients: [client])),
        mediaCaptureService: _FakeMediaCaptureService(),
      );

      await viewModel.answerImage(block);

      expect(client.requestCount, 0);
      expect(viewModel.isBlockCorrect(block), isNull);
      expect(viewModel.isBlockComplete(block), isFalse);
      expect(viewModel.feedback, contains('canceled'));
      expect(viewModel.lessonMasteryStatus(0).completedChecks, 0);
    },
  );

  test(
    'unavailable microphone gives actionable feedback without capture',
    () async {
      SharedPreferences.setMockInitialValues({});
      const block = LessonBlock(
        id: 'audio-check',
        type: LessonBlockType.audioResponse,
        prompt: 'Explain the pattern aloud.',
      );
      final client = _CountingInferenceClient();
      final captureService = _FakeMediaCaptureService(
        audioStatus: const StudentMediaAvailability.unavailable(
          'Connect a supported microphone, then try again.',
        ),
      );
      final viewModel = PlaygroundViewModel(
        package: _packageWithBlocks(const [block]),
        tutorService: TutorService(router: InferenceRouter(clients: [client])),
        mediaCaptureService: captureService,
      );

      await viewModel.answerAudio(block);

      expect(captureService.startAudioCalls, 0);
      expect(client.requestCount, 0);
      expect(viewModel.feedback, contains('Connect a supported microphone'));
      expect(viewModel.routeLabel, 'Media capture unavailable');
      expect(viewModel.isBlockCorrect(block), isNull);
    },
  );

  test(
    'an evaluated image is not completed when TutorService marks it wrong',
    () async {
      SharedPreferences.setMockInitialValues({});
      const block = LessonBlock(
        id: 'image-check',
        type: LessonBlockType.imageResponse,
        prompt: 'Upload a correctly labeled diagram.',
      );
      final client = _FeedbackInferenceClient(correct: false);
      final viewModel = PlaygroundViewModel(
        package: _packageWithBlocks(const [block]),
        tutorService: TutorService(router: InferenceRouter(clients: [client])),
        mediaCaptureService: _FakeMediaCaptureService(
          imageCapture: StudentMediaCapture(
            kind: StudentMediaKind.image,
            name: 'diagram.png',
            mimeType: 'image/png',
            bytes: Uint8List.fromList(const [137, 80, 78, 71]),
          ),
        ),
      );

      await viewModel.answerImage(block);

      expect(client.lastRequest?.attachments.single.name, 'diagram.png');
      expect(client.lastRequest?.context['assessmentPrompt'], block.prompt);
      expect(viewModel.isBlockCorrect(block), isFalse);
      expect(viewModel.isBlockComplete(block), isFalse);
      expect(viewModel.lessonMasteryStatus(0).masteryReached, isFalse);
    },
  );

  test(
    'unavailable inference waives an AI-only check without grading it',
    () async {
      SharedPreferences.setMockInitialValues({});
      const block = LessonBlock(
        id: 'image-check',
        type: LessonBlockType.imageResponse,
        prompt: 'Upload a correctly labeled diagram.',
      );
      final viewModel = PlaygroundViewModel(
        package: _packageWithBlocks(const [block]),
        tutorService: const TutorService(router: InferenceRouter(clients: [])),
        mediaCaptureService: _FakeMediaCaptureService(
          imageCapture: StudentMediaCapture(
            kind: StudentMediaKind.image,
            name: 'diagram.png',
            mimeType: 'image/png',
            bytes: Uint8List.fromList(const [137, 80, 78, 71]),
          ),
        ),
      );

      await viewModel.answerImage(block);

      expect(viewModel.isBlockCorrect(block), isNull);
      expect(viewModel.isBlockComplete(block), isFalse);
      expect(viewModel.isBlockWaived(block), isTrue);
      expect(viewModel.feedback, contains('You can skip this check'));
      expect(viewModel.routeLabel, 'Inference unavailable');
      await viewModel.markSelectedLessonUnderstood();
      expect(viewModel.selectedLessonReadyToAdvance, isTrue);

      final restored = PlaygroundViewModel(
        package: _packageWithBlocks(const [block]),
        tutorService: const TutorService(router: InferenceRouter(clients: [])),
      );
      await restored.restoreProgress();
      expect(restored.isBlockWaived(block), isTrue);
      expect(restored.isBlockComplete(block), isFalse);
      expect(restored.selectedLessonReadyToAdvance, isTrue);
    },
  );

  test(
    'multi-select grades the exact submitted set without inference',
    () async {
      SharedPreferences.setMockInitialValues({});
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
      final client = _CountingInferenceClient();
      final viewModel = PlaygroundViewModel(
        package: _packageWithBlocks([block]),
        tutorService: TutorService(router: InferenceRouter(clients: [client])),
      );

      await viewModel.answerMultipleChoice(block, 0);
      await viewModel.answerMultipleChoice(block, 1);
      await viewModel.answerMultipleChoice(block, 2);

      expect(viewModel.selectedChoiceIndexes(block), {0, 1, 2});
      expect(viewModel.isBlockCorrect(block), isNull);
      await viewModel.submitMultipleChoice(block);
      expect(viewModel.isBlockCorrect(block), isFalse);
      expect(viewModel.isBlockComplete(block), isFalse);

      viewModel.toggleMultipleChoiceSelection(block, 1);
      await viewModel.submitMultipleChoice(block);

      expect(viewModel.selectedChoiceIndexes(block), {0, 2});
      expect(viewModel.isBlockCorrect(block), isTrue);
      expect(viewModel.isBlockComplete(block), isTrue);
      expect(client.requestCount, 0);
    },
  );

  test(
    'advances after all four checks are attempted and three are correct',
    () async {
      final blocks = List.generate(
        4,
        (index) => LessonBlock(
          id: 'check-${index + 1}',
          type: LessonBlockType.multipleChoice,
          question: QuestionBlock(
            id: 'question-${index + 1}',
            question: 'Choose the correct answer.',
            options: const ['Correct', 'Incorrect'],
            correctIndex: 0,
            hint: 'Try the other answer.',
          ),
        ),
      );
      final source = buildSampleFractionsPackage();
      final package = source.copyWith(
        course: source.course.copyWith(
          masteryRule: const MasteryRule(
            threshold: .75,
            requiredCorrectAnswers: 3,
          ),
          lessons: [
            LessonDraft(
              id: 'lesson-1',
              title: 'Threshold lesson',
              blocks: blocks,
            ),
            const LessonDraft(id: 'lesson-2', title: 'Next lesson', blocks: []),
          ],
        ),
      );
      final store = _ImmediateProgressStore(null);
      final viewModel = _viewModel(package, store);
      await viewModel.answerMultipleChoice(blocks[0], 0);
      await viewModel.answerMultipleChoice(blocks[1], 0);
      await viewModel.answerMultipleChoice(blocks[2], 0);
      await viewModel.answerMultipleChoice(blocks[3], 1);
      await viewModel.markSelectedLessonUnderstood();

      final restarted = await _restart(package, store);
      final mastery = restarted.lessonMasteryStatus(0);
      expect(mastery.completedChecks, 4);
      expect(mastery.correctCount, 3);
      expect(mastery.score, .75);
      expect(mastery.checksComplete, isTrue);
      expect(mastery.masteryReached, isTrue);
      expect(mastery.readyToAdvance, isTrue);
      expect(restarted.isBlockCorrect(blocks[3]), isFalse);
      expect(restarted.isBlockComplete(blocks[3]), isFalse);
      expect(
        store.committed!.lessons['lesson-1']!.completedBlockIds,
        contains('check-4'),
      );

      await restarted.advanceSelectedLesson();

      expect(restarted.selectedLessonIndex, 1);
      expect(restarted.isLessonUnlocked(1), isTrue);
    },
  );

  test('selecting the active lesson does not notify listeners', () {
    SharedPreferences.setMockInitialValues({});
    final viewModel = PlaygroundViewModel(
      package: _packageWithBlocks(const []),
      tutorService: const TutorService(router: InferenceRouter(clients: [])),
    );
    var notifications = 0;
    viewModel.addListener(() => notifications++);

    viewModel.selectLesson(0);

    expect(notifications, 0);
  });

  test('selected unlocked lesson survives restart', () async {
    final package = _packageWithLessons(const [
      LessonDraft(id: 'lesson-1', title: 'First lesson', blocks: []),
      LessonDraft(id: 'lesson-2', title: 'Second lesson', blocks: []),
    ]);
    final store = _ImmediateProgressStore(
      PlaygroundProgressSnapshot(
        identity: PlaygroundProgressIdentity(
          packageId: package.manifest.packageId,
          courseId: package.course.id,
        ),
        selectedLessonId: 'lesson-1',
        unlockedLessonIds: const {'lesson-1', 'lesson-2'},
      ),
    );
    final viewModel = _viewModel(package, store);
    await viewModel.restoreProgress();

    await viewModel.selectLesson(1);
    final restarted = await _restart(package, store);

    expect(restarted.selectedLessonIndex, 1);
  });

  test(
    'queued writes expose only complete snapshots during rapid actions',
    () async {
      final package = _packageWithLessons(const [
        LessonDraft(id: 'lesson-1', title: 'First lesson', blocks: []),
        LessonDraft(id: 'lesson-2', title: 'Second lesson', blocks: []),
      ]);
      final store = _ControlledProgressStore(_initialProgress(package));
      final viewModel = _viewModel(package, store);
      await viewModel.restoreProgress();

      final understoodWrite = viewModel.markSelectedLessonUnderstood();
      final advanceWrite = viewModel.advanceSelectedLesson();
      final interactionWrite = viewModel.recordKaiweAiInteraction();
      await _nextEventLoop();

      expect(store.saves, hasLength(1));
      expect(store.maxConcurrentSaves, 1);
      var restarted = await _restart(package, store);
      expect(restarted.isLessonUnderstood(0), isFalse);
      expect(restarted.isLessonUnlocked(1), isFalse);
      expect(restarted.selectedLessonIndex, 0);
      expect(restarted.aiHelpInteractionsForLesson(1), 0);

      store.saves[0].release();
      await understoodWrite;
      await _nextEventLoop();
      expect(store.saves, hasLength(2));
      restarted = await _restart(package, store);
      expect(restarted.isLessonUnderstood(0), isTrue);
      expect(restarted.isLessonUnlocked(1), isFalse);
      expect(restarted.selectedLessonIndex, 0);
      expect(restarted.aiHelpInteractionsForLesson(1), 0);

      store.saves[1].release();
      await advanceWrite;
      await _nextEventLoop();
      expect(store.saves, hasLength(3));
      restarted = await _restart(package, store);
      expect(restarted.isLessonUnderstood(0), isTrue);
      expect(restarted.isLessonUnlocked(1), isTrue);
      expect(restarted.selectedLessonIndex, 1);
      expect(restarted.aiHelpInteractionsForLesson(1), 0);

      store.saves[2].release();
      await interactionWrite;
      await viewModel.flushProgress();
      restarted = await _restart(package, store);
      expect(restarted.isLessonUnderstood(0), isTrue);
      expect(restarted.isLessonUnlocked(1), isTrue);
      expect(restarted.selectedLessonIndex, 1);
      expect(restarted.aiHelpInteractionsForLesson(1), 1);
      expect(store.maxConcurrentSaves, 1);
    },
  );

  test(
    'a failed snapshot does not block the newest complete snapshot',
    () async {
      final package = _packageWithLessons(const [
        LessonDraft(id: 'lesson-1', title: 'First lesson', blocks: []),
        LessonDraft(id: 'lesson-2', title: 'Second lesson', blocks: []),
      ]);
      final store = _ControlledProgressStore(
        _initialProgress(package),
        failingSaveNumbers: const {1},
      );
      final viewModel = _viewModel(package, store);
      await viewModel.restoreProgress();

      final failedWrite = viewModel
          .markSelectedLessonUnderstood()
          .then<Object?>((_) => null, onError: (Object error) => error);
      final newestWrite = viewModel.advanceSelectedLesson();
      await _nextEventLoop();
      expect(store.saves, hasLength(1));

      store.saves[0].release();
      expect(await failedWrite, isA<StateError>());
      await _nextEventLoop();
      expect(store.saves, hasLength(2));
      var restarted = await _restart(package, store);
      expect(restarted.isLessonUnderstood(0), isFalse);
      expect(restarted.isLessonUnlocked(1), isFalse);
      expect(restarted.selectedLessonIndex, 0);

      store.saves[1].release();
      await newestWrite;
      await viewModel.flushProgress();
      restarted = await _restart(package, store);
      expect(restarted.isLessonUnderstood(0), isTrue);
      expect(restarted.isLessonUnlocked(1), isTrue);
      expect(restarted.selectedLessonIndex, 1);
      expect(store.maxConcurrentSaves, 1);
    },
  );
}

LearnPackage _packageWithBlocks(List<LessonBlock> blocks) {
  final source = buildSampleFractionsPackage();
  return source.copyWith(
    course: source.course.copyWith(
      lessons: [
        LessonDraft(
          id: 'assessment-lesson',
          title: 'Assessment lesson',
          blocks: blocks,
        ),
      ],
    ),
  );
}

LearnPackage _packageWithLessons(List<LessonDraft> lessons) {
  final source = buildSampleFractionsPackage();
  return source.copyWith(course: source.course.copyWith(lessons: lessons));
}

PlaygroundViewModel _viewModel(
  LearnPackage package,
  PlaygroundProgressStore progressStore,
) {
  return PlaygroundViewModel(
    package: package,
    tutorService: const TutorService(router: InferenceRouter(clients: [])),
    progressStore: progressStore,
  );
}

PlaygroundProgressSnapshot _initialProgress(LearnPackage package) {
  return PlaygroundProgressSnapshot(
    identity: PlaygroundProgressIdentity(
      packageId: package.manifest.packageId,
      courseId: package.course.id,
    ),
    selectedLessonId: package.course.lessons.first.id,
    unlockedLessonIds: {package.course.lessons.first.id},
  );
}

Future<PlaygroundViewModel> _restart(
  LearnPackage package,
  PlaygroundProgressStore progressStore,
) async {
  final restarted = _viewModel(package, progressStore);
  await restarted.restoreProgress();
  return restarted;
}

Future<void> _nextEventLoop() => Future<void>.delayed(Duration.zero);

class _ControlledProgressStore implements PlaygroundProgressStore {
  _ControlledProgressStore(
    this.committed, {
    this.failingSaveNumbers = const {},
  });

  PlaygroundProgressSnapshot? committed;
  final Set<int> failingSaveNumbers;
  final List<_PendingProgressSave> saves = [];
  int _activeSaves = 0;
  int maxConcurrentSaves = 0;

  @override
  Future<PlaygroundProgressSnapshot?> loadProgress(
    PlaygroundProgressCourse course,
  ) async {
    return committed;
  }

  @override
  Future<void> saveProgress(PlaygroundProgressSnapshot progress) async {
    final saveNumber = saves.length + 1;
    final save = _PendingProgressSave(progress);
    saves.add(save);
    _activeSaves++;
    if (_activeSaves > maxConcurrentSaves) {
      maxConcurrentSaves = _activeSaves;
    }
    try {
      await save.released.future;
      if (failingSaveNumbers.contains(saveNumber)) {
        throw StateError('Save $saveNumber failed');
      }
      committed = progress;
    } finally {
      _activeSaves--;
    }
  }
}

class _ImmediateProgressStore implements PlaygroundProgressStore {
  _ImmediateProgressStore(this.committed);

  PlaygroundProgressSnapshot? committed;

  @override
  Future<PlaygroundProgressSnapshot?> loadProgress(
    PlaygroundProgressCourse course,
  ) async {
    return committed;
  }

  @override
  Future<void> saveProgress(PlaygroundProgressSnapshot progress) async {
    committed = progress;
  }
}

class _PendingProgressSave {
  _PendingProgressSave(this.progress);

  final PlaygroundProgressSnapshot progress;
  final Completer<void> released = Completer<void>();

  void release() => released.complete();
}

class _CountingInferenceClient implements InferenceClient {
  int requestCount = 0;

  @override
  Future<bool> get isAvailable async => true;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    requestCount++;
    return InferenceResponse(route: route, text: 'unused');
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) {
    requestCount++;
    return Stream.value(
      InferenceStreamChunk(
        route: route,
        textDelta: '',
        accumulatedText: '',
        done: true,
      ),
    );
  }
}

class _FeedbackInferenceClient implements InferenceClient {
  _FeedbackInferenceClient({required this.correct, this.finish});

  final bool correct;
  final Future<void>? finish;
  InferenceRequest? lastRequest;

  @override
  Future<bool> get isAvailable async => true;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    lastRequest = request;
    return InferenceResponse(
      route: route,
      text: correct ? 'Correct.' : 'Try again.',
      structured: {
        'message': correct ? 'Correct.' : 'Try again.',
        'correct': correct,
      },
    );
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    if (finish case final completion?) {
      const text = '{"message":"Part of a';
      yield InferenceStreamChunk(
        route: route,
        textDelta: text,
        accumulatedText: text,
      );
      await completion;
    }
    final result = await complete(request);
    yield InferenceStreamChunk(
      route: route,
      textDelta: '',
      accumulatedText: result.text,
      structured: result.structured,
      done: true,
    );
  }
}

class _FakeMediaCaptureService implements StudentMediaCaptureService {
  _FakeMediaCaptureService({
    this.audioStatus = const StudentMediaAvailability.available(),
    this.audioCapture,
    this.imageCapture,
  });

  final StudentMediaAvailability audioStatus;
  final StudentMediaCapture? audioCapture;
  final StudentMediaCapture? imageCapture;
  int startAudioCalls = 0;
  int stopAudioCalls = 0;
  int cancelAudioCalls = 0;
  int disposeCalls = 0;

  @override
  Future<StudentMediaAvailability> audioAvailability() async {
    return audioStatus;
  }

  @override
  Future<StudentMediaAvailability> imageAvailability() async {
    return const StudentMediaAvailability.available();
  }

  @override
  Future<void> startAudioRecording() async {
    startAudioCalls++;
  }

  @override
  Future<StudentMediaCapture> stopAudioRecording() async {
    stopAudioCalls++;
    return audioCapture!;
  }

  @override
  Future<void> cancelAudioRecording() async {
    cancelAudioCalls++;
  }

  @override
  Future<StudentMediaCapture?> selectImage() async => imageCapture;

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }
}
