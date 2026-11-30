import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../ai/inference/inference_client.dart';
import '../../ai/inference/inference_policy.dart';
import '../../ai/services/tutor_service.dart';
import '../../app/user/kaiwe_user_profile.dart';
import '../../data/repositories/playground_progress_store.dart';
import '../../data/services/student_media_capture_service.dart';
import '../../data/services/student_progress_report_service.dart';
import '../../domain/models/course_draft.dart';
import '../../domain/models/course_revision.dart';
import '../../domain/models/learn_package.dart';
import '../../domain/models/lesson_block.dart';
import '../../domain/models/student_progress_report.dart';

enum LessonStage { notes, summary, quiz }

class PlaygroundViewModel extends ChangeNotifier {
  PlaygroundViewModel({
    required LearnPackage package,
    required TutorService tutorService,
    PlaygroundProgressStore? progressStore,
    StudentMediaCaptureService? mediaCaptureService,
    StudentProgressReportService? progressReportService,
    StudentProgressReportGateway? progressReportGateway,
    KaiweUserProfile? learnerProfile,
    DateTime Function()? clock,
  }) : _package = package,
       _tutorService = tutorService,
       _progressStore =
           progressStore ?? SharedPreferencesPlaygroundProgressStore(),
       _mediaCaptureService =
           mediaCaptureService ?? PluginStudentMediaCaptureService(),
       _progressReportService =
           progressReportService ?? const StudentProgressReportService(),
       _progressReportGateway =
           progressReportGateway ?? const PluginStudentProgressReportGateway(),
       _learnerProfile = learnerProfile,
       _clock = clock ?? DateTime.now {
    if (package.course.lessons.isNotEmpty) {
      _unlockedLessonIds.add(package.course.lessons.first.id);
    }
  }

  final TutorService _tutorService;
  final PlaygroundProgressStore _progressStore;
  final StudentMediaCaptureService _mediaCaptureService;
  final StudentProgressReportService _progressReportService;
  final StudentProgressReportGateway _progressReportGateway;
  final KaiweUserProfile? _learnerProfile;
  final DateTime Function() _clock;
  LearnPackage _package;
  int _selectedLessonIndex = 0;
  bool _working = false;
  String? _feedback;
  String? _feedbackBlockId;
  String? _routeLabel;
  InferenceRoute? _feedbackRoute;
  InferenceCancellationToken? _evaluationToken;
  String? _assessmentFeedbackBlockId;
  String? _feedbackStatus;
  bool _feedbackNeedsCloud = false;
  Future<void> Function()? _retryFeedback;
  String? _recordingAudioBlockId;
  String? _capturingMediaBlockId;
  bool _reportWorking = false;
  String? _reportStatusMessage;
  bool _reportStatusIsError = false;
  DateTime? _progressUpdatedAt;
  final Set<String> _unlockedLessonIds = {};
  final Set<String> _understoodLessonIds = {};
  final _lessonStages = <String, LessonStage>{};
  final _reachedStages = <String, LessonStage>{};

  LessonStage get selectedStage => lessonStage(_selectedLessonIndex);

  LessonStage lessonStage(int index) =>
      _lessonStages[_package.course.lessons[index].id] ?? LessonStage.notes;
  LessonStage get reachedStage =>
      _reachedStages[_selectedLessonId] ?? LessonStage.notes;

  Future<void> showLessonStage(LessonStage stage) async {
    if (stage.index > reachedStage.index || stage == selectedStage) return;
    _lessonStages[_selectedLessonId] = stage;
    _unlockFollowingLessonIfMastered();
    final write = _persistProgress();
    notifyListeners();
    await write;
  }

  Future<void> advanceLessonStage() async {
    if (selectedStage == LessonStage.quiz) return;
    final next = LessonStage.values[selectedStage.index + 1];
    if (next.index > reachedStage.index) {
      _reachedStages[_selectedLessonId] = next;
    }
    if (next == LessonStage.quiz) _understoodLessonIds.add(_selectedLessonId);
    await showLessonStage(next);
  }

  void _unlockFollowingLessonIfMastered() {
    if (reachedStage != LessonStage.quiz || !selectedLessonReadyToAdvance) {
      return;
    }
    final nextIndex = _selectedLessonIndex + 1;
    if (nextIndex < _package.course.lessons.length) {
      _unlockedLessonIds.add(_package.course.lessons[nextIndex].id);
    }
  }

  final Map<String, Set<String>> _completedBlocksByLesson = {};
  final Map<String, Set<String>> _waivedBlocksByLesson = {};
  final Map<String, Map<String, bool>> _blockCorrectnessByLesson = {};
  final Map<String, Map<String, int>> _blockAttemptsByLesson = {};
  final Map<String, DateTime> _lessonUpdatedAt = {};
  final Map<String, Set<int>> _selectedChoiceIndexes = {};
  final Map<String, int> _aiHelpInteractionsByLesson = {};
  Future<void> _writeTail = Future.value();
  Future<void> _latestWrite = Future.value();
  int _mediaCaptureGeneration = 0;
  bool _disposed = false;

  LearnPackage get package => _package;
  int get selectedLessonIndex => _selectedLessonIndex;
  bool get working => _working;
  String? get feedback => _feedback;
  String? get feedbackBlockId => _feedbackBlockId;
  String? get routeLabel => _routeLabel;
  InferenceRoute? get feedbackRoute => _feedbackRoute;
  bool get _hasAssessmentFeedback =>
      _assessmentFeedbackBlockId != null &&
      _assessmentFeedbackBlockId == _feedbackBlockId;
  String? get feedbackStatus => _hasAssessmentFeedback ? _feedbackStatus : null;
  bool get feedbackNeedsCloud => _hasAssessmentFeedback && _feedbackNeedsCloud;
  Future<void> Function()? get retryFeedback =>
      _hasAssessmentFeedback && !_working ? _retryFeedback : null;
  bool get evaluating => _evaluationToken != null;
  bool get reportWorking => _reportWorking;
  String? get reportStatusMessage => _reportStatusMessage;
  bool get reportStatusIsError => _reportStatusIsError;
  bool isRecordingAudio(LessonBlock block) =>
      _recordingAudioBlockId == block.id;
  bool isCapturingMedia(LessonBlock block) =>
      _capturingMediaBlockId == block.id;
  int get unlockedLessonCount => _package.course.lessons
      .where((lesson) => _unlockedLessonIds.contains(lesson.id))
      .length;
  double get courseProgress => _package.course.lessons.isEmpty
      ? 0
      : completedLessonCount / _package.course.lessons.length;
  int get completedLessonCount => _package.course.lessons
      .asMap()
      .entries
      .where((entry) => isLessonComplete(entry.key))
      .length;
  int get kaiweAiHelpInteractionCount => _aiHelpInteractionsByLesson.values
      .fold(0, (total, count) => total + count);
  double get masteryThreshold => _package.course.masteryRule.threshold;
  int get requiredCorrectAnswers =>
      _package.course.masteryRule.requiredCorrectAnswers;

  LessonDraft get selectedLesson =>
      _package.course.lessons[_selectedLessonIndex];

  bool isLessonUnlocked(int index) =>
      _unlockedLessonIds.contains(_package.course.lessons[index].id);
  bool isLessonUnderstood(int index) =>
      _understoodLessonIds.contains(_package.course.lessons[index].id);
  int aiHelpInteractionsForLesson(int index) =>
      _aiHelpInteractionsByLesson[_package.course.lessons[index].id] ?? 0;

  bool isBlockComplete(LessonBlock block) {
    if (isBlockWaived(block)) return false;
    final correctness = _blockCorrectnessByLesson[_selectedLessonId];
    if (correctness?.containsKey(block.id) ?? false) {
      return correctness![block.id] ?? false;
    }
    return _completedBlocksByLesson[_selectedLessonId]?.contains(block.id) ??
        false;
  }

  bool? isBlockCorrect(LessonBlock block) =>
      _blockCorrectnessByLesson[_selectedLessonId]?[block.id];

  bool isBlockWaived(LessonBlock block) =>
      _waivedBlocksByLesson[_selectedLessonId]?.contains(block.id) ?? false;

  bool isMultiSelectQuestion(LessonBlock block) {
    final question = block.question;
    if (question == null) return false;
    final type = question.questionType.trim().toLowerCase();
    return question.correctIndexes.length > 1 ||
        type == 'multiselect' ||
        type == 'multiple_select' ||
        type == 'multiple-select';
  }

  Set<int> selectedChoiceIndexes(LessonBlock block) =>
      Set.unmodifiable(_selectedChoiceIndexes[block.id] ?? const <int>{});

  bool get selectedLessonReadyToAdvance =>
      lessonMasteryStatus(_selectedLessonIndex).readyToAdvance;

  bool get selectedLessonComplete => isLessonComplete(_selectedLessonIndex);

  PlaygroundLessonMasteryStatus lessonMasteryStatus(int lessonIndex) {
    final lesson = _package.course.lessons[lessonIndex];
    final waived = _waivedBlocksByLesson[lesson.id] ?? const <String>{};
    final interactiveBlocks = _interactiveBlocks(
      lesson,
    ).where((block) => !waived.contains(block.id)).toList();
    final completed = _completedBlocksByLesson[lesson.id] ?? {};
    final correctness = _blockCorrectnessByLesson[lesson.id] ?? {};
    final attempts = _blockAttemptsByLesson[lesson.id] ?? {};
    final assessedBlockIds = <String>{
      ...completed,
      ...correctness.keys,
      ...attempts.entries
          .where((entry) => entry.value > 0)
          .map((entry) => entry.key),
    };
    final correctCount = interactiveBlocks
        .where(
          (block) => correctness.containsKey(block.id)
              ? correctness[block.id] ?? false
              : completed.contains(block.id),
        )
        .length;
    final assessedInteractiveCount = interactiveBlocks
        .where((block) => assessedBlockIds.contains(block.id))
        .length;
    final requiredCorrect = interactiveBlocks.isEmpty
        ? 0
        : requiredCorrectAnswers.clamp(0, interactiveBlocks.length).toInt();
    final score = interactiveBlocks.isEmpty
        ? 1.0
        : correctCount / interactiveBlocks.length;
    final checksComplete =
        interactiveBlocks.isEmpty ||
        assessedInteractiveCount == interactiveBlocks.length;
    final masteryReached =
        score >= masteryThreshold && correctCount >= requiredCorrect;
    final understood = isLessonUnderstood(lessonIndex);
    return PlaygroundLessonMasteryStatus(
      score: score,
      correctCount: correctCount,
      requiredCorrectCount: requiredCorrect,
      completedChecks: assessedInteractiveCount,
      totalChecks: interactiveBlocks.length,
      understood: understood,
      checksComplete: checksComplete,
      masteryReached: masteryReached,
      readyToAdvance: understood && checksComplete && masteryReached,
    );
  }

  bool isLessonComplete(int lessonIndex) =>
      lessonMasteryStatus(lessonIndex).readyToAdvance;

  void updatePackage(LearnPackage package) {
    if (_hasActiveMediaCapture) {
      unawaited(_cancelAudioCaptureForNavigation());
    }
    final identityChanged =
        _package.manifest.packageId != package.manifest.packageId ||
        _package.course.id != package.course.id ||
        CourseRevision.packageFingerprint(_package) !=
            CourseRevision.packageFingerprint(package);
    final selectedLessonId = _package.course.lessons.isEmpty
        ? null
        : _selectedLessonId;
    _package = package;
    if (identityChanged) {
      _selectedLessonIndex = 0;
      _unlockedLessonIds.clear();
      _understoodLessonIds.clear();
      _lessonStages.clear();
      _reachedStages.clear();
      _completedBlocksByLesson.clear();
      _waivedBlocksByLesson.clear();
      _blockCorrectnessByLesson.clear();
      _blockAttemptsByLesson.clear();
      _lessonUpdatedAt.clear();
      _progressUpdatedAt = null;
      _selectedChoiceIndexes.clear();
      _aiHelpInteractionsByLesson.clear();
      if (package.course.lessons.isNotEmpty) {
        _unlockedLessonIds.add(package.course.lessons.first.id);
      }
      notifyListeners();
      return;
    }
    final lessonIds = package.course.lessons.map((lesson) => lesson.id).toSet();
    final selectedIndex = package.course.lessons.indexWhere(
      (lesson) => lesson.id == selectedLessonId,
    );
    _selectedLessonIndex = selectedIndex < 0 ? 0 : selectedIndex;
    _unlockedLessonIds.removeWhere((lessonId) => !lessonIds.contains(lessonId));
    _understoodLessonIds.removeWhere(
      (lessonId) => !lessonIds.contains(lessonId),
    );
    _completedBlocksByLesson.removeWhere(
      (lessonId, _) => !lessonIds.contains(lessonId),
    );
    _waivedBlocksByLesson.removeWhere(
      (lessonId, _) => !lessonIds.contains(lessonId),
    );
    _blockCorrectnessByLesson.removeWhere(
      (lessonId, _) => !lessonIds.contains(lessonId),
    );
    _blockAttemptsByLesson.removeWhere(
      (lessonId, _) => !lessonIds.contains(lessonId),
    );
    _lessonUpdatedAt.removeWhere(
      (lessonId, _) => !lessonIds.contains(lessonId),
    );
    _aiHelpInteractionsByLesson.removeWhere(
      (lessonId, _) => !lessonIds.contains(lessonId),
    );
    for (final lesson in package.course.lessons) {
      final blockIds = lesson.blocks.map((block) => block.id).toSet();
      _completedBlocksByLesson[lesson.id]?.removeWhere(
        (blockId) => !blockIds.contains(blockId),
      );
      _blockCorrectnessByLesson[lesson.id]?.removeWhere(
        (blockId, _) => !blockIds.contains(blockId),
      );
      _blockAttemptsByLesson[lesson.id]?.removeWhere(
        (blockId, _) => !blockIds.contains(blockId),
      );
      _waivedBlocksByLesson[lesson.id]?.removeWhere(
        (blockId) => !blockIds.contains(blockId),
      );
    }
    if (package.course.lessons.isNotEmpty) {
      _unlockedLessonIds.add(package.course.lessons.first.id);
    }
    notifyListeners();
  }

  Future<void> selectLesson(int index) async {
    if (!isLessonUnlocked(index) || _selectedLessonIndex == index) {
      return;
    }
    if (_hasActiveMediaCapture) {
      await _cancelAudioCaptureForNavigation();
    }
    if (_disposed) return;
    stopEvaluation(notify: false);
    _selectedLessonIndex = index;
    _assessmentFeedbackBlockId = null;
    _retryFeedback = null;
    _feedback = null;
    _feedbackRoute = null;
    _feedbackBlockId = null;
    notifyListeners();
    await _persistProgress();
  }

  Future<void> markSelectedLessonUnderstood() {
    _understoodLessonIds.add(_selectedLessonId);
    _touchSelectedLesson();
    if (!evaluating) {
      _feedback = null;
      _feedbackRoute = null;
      _feedbackBlockId = null;
    }
    final write = _persistProgress();
    notifyListeners();
    return write;
  }

  Future<void> recordKaiweAiInteraction() {
    _aiHelpInteractionsByLesson.update(
      _selectedLessonId,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
    _touchSelectedLesson();
    final write = _persistProgress();
    notifyListeners();
    return write;
  }

  Future<void> answerMultipleChoice(
    LessonBlock block,
    int selectedIndex,
  ) async {
    final question = block.question;
    if (question == null) return;
    if (isMultiSelectQuestion(block)) {
      toggleMultipleChoiceSelection(block, selectedIndex);
      return;
    }
    final locallyCorrect = question.correctIndex == selectedIndex;
    _selectedChoiceIndexes[block.id] = {selectedIndex};
    _recordBlockResult(block, locallyCorrect);
    final explanation = question.explanations[selectedIndex]?.trim() ?? '';
    _feedback = explanation.isNotEmpty
        ? explanation
        : locallyCorrect
        ? 'Nice. This check is complete.'
        : 'Not quite. Try again or open the hint.';
    _feedbackBlockId = block.id;
    _routeLabel = 'Checked on device';
    _feedbackRoute = null;
    await _persistProgress();
    notifyListeners();
  }

  void toggleMultipleChoiceSelection(LessonBlock block, int selectedIndex) {
    final question = block.question;
    if (question == null ||
        !isMultiSelectQuestion(block) ||
        selectedIndex < 0 ||
        selectedIndex >= question.options.length ||
        isBlockComplete(block)) {
      return;
    }
    final selected = _selectedChoiceIndexes.putIfAbsent(
      block.id,
      () => <int>{},
    );
    if (!selected.add(selectedIndex)) selected.remove(selectedIndex);
    _feedback = null;
    _feedbackRoute = null;
    _feedbackBlockId = null;
    _routeLabel = null;
    notifyListeners();
  }

  Future<void> submitMultipleChoice(LessonBlock block) async {
    final question = block.question;
    if (question == null || !isMultiSelectQuestion(block)) return;
    final selected = _selectedChoiceIndexes[block.id] ?? const <int>{};
    if (selected.isEmpty) {
      _feedback = 'Select at least one answer before checking.';
      _feedbackBlockId = block.id;
      notifyListeners();
      return;
    }
    final expected = question.correctIndexes.isNotEmpty
        ? question.correctIndexes.toSet()
        : {question.correctIndex};
    final locallyCorrect =
        selected.length == expected.length && selected.containsAll(expected);
    _recordBlockResult(block, locallyCorrect);
    if (locallyCorrect) {
      final explanations = selected
          .map((index) => question.explanations[index]?.trim() ?? '')
          .where((explanation) => explanation.isNotEmpty)
          .toSet();
      _feedback = explanations.isEmpty
          ? 'Nice. This check is complete.'
          : explanations.join('\n');
    } else {
      _feedback = 'Not quite. Try again or open the hint.';
    }
    _feedbackBlockId = block.id;
    _routeLabel = 'Checked on device';
    _feedbackRoute = null;
    await _persistProgress();
    notifyListeners();
  }

  Future<void> answerText(LessonBlock block, String answer) {
    return _evaluate(
      block: block,
      textAnswer: answer,
      assessmentContext: _assessmentContext(),
    );
  }

  Future<void> answerAudio(LessonBlock block) async {
    if (_disposed || _working || _capturingMediaBlockId != null) return;
    if (isRecordingAudio(block)) {
      await _stopAndEvaluateAudio(block);
      return;
    }
    if (_recordingAudioBlockId != null) {
      _feedback =
          'Stop the audio answer already recording before starting another.';
      _feedbackBlockId = block.id;
      _routeLabel = 'Recording in progress';
      notifyListeners();
      return;
    }

    _capturingMediaBlockId = block.id;
    final captureGeneration = _mediaCaptureGeneration;
    _feedback = null;
    _feedbackRoute = null;
    _feedbackBlockId = null;
    _routeLabel = null;
    notifyListeners();
    try {
      final availability = await _mediaCaptureService.audioAvailability();
      if (!availability.available) {
        throw StudentMediaCaptureException(availability.message!);
      }
      if (!_isCurrentMediaCapture(captureGeneration)) return;
      await _mediaCaptureService.startAudioRecording();
      if (!_isCurrentMediaCapture(captureGeneration)) {
        await _mediaCaptureService.cancelAudioRecording();
        return;
      }
      _recordingAudioBlockId = block.id;
      _feedback = 'Recording your audio answer. Stop when you are finished.';
      _feedbackBlockId = block.id;
      _routeLabel = 'Microphone active';
    } on StudentMediaCaptureException catch (error) {
      if (_isCurrentMediaCapture(captureGeneration)) {
        _showCaptureFailure(error, block);
      }
    } catch (_) {
      if (_isCurrentMediaCapture(captureGeneration)) {
        _showCaptureFailure(
          StudentMediaCaptureException(
            'Kaiwe could not start the microphone. Check microphone access and '
            'try again.',
          ),
          block,
        );
      }
    } finally {
      if (_isCurrentMediaCapture(captureGeneration)) {
        _capturingMediaBlockId = null;
        notifyListeners();
      }
    }
  }

  Future<void> answerImage(LessonBlock block) async {
    if (_working || _capturingMediaBlockId != null) return;
    if (_recordingAudioBlockId != null) {
      _feedback =
          'Stop the audio answer already recording before choosing an image.';
      _feedbackBlockId = block.id;
      _routeLabel = 'Recording in progress';
      notifyListeners();
      return;
    }

    _capturingMediaBlockId = block.id;
    _feedback = null;
    _feedbackRoute = null;
    _feedbackBlockId = null;
    _routeLabel = null;
    notifyListeners();
    try {
      final availability = await _mediaCaptureService.imageAvailability();
      if (!availability.available) {
        throw StudentMediaCaptureException(availability.message!);
      }
      final capture = await _mediaCaptureService.selectImage();
      if (capture == null) {
        _feedback = 'Image selection canceled. No answer was submitted.';
        _feedbackBlockId = block.id;
        _routeLabel = 'Image selection canceled';
        return;
      }
      _capturingMediaBlockId = null;
      await _evaluateMedia(block, capture);
    } on StudentMediaCaptureException catch (error) {
      _showCaptureFailure(error, block);
    } catch (_) {
      _showCaptureFailure(
        StudentMediaCaptureException(
          'Kaiwe could not open the image chooser. Check file access and try '
          'again.',
        ),
        block,
      );
    } finally {
      _capturingMediaBlockId = null;
      notifyListeners();
    }
  }

  Future<void> _stopAndEvaluateAudio(LessonBlock block) async {
    _capturingMediaBlockId = block.id;
    _feedback = 'Preparing your audio answer for evaluation...';
    _feedbackBlockId = block.id;
    _routeLabel = 'Processing recording';
    notifyListeners();
    try {
      final capture = await _mediaCaptureService.stopAudioRecording();
      _recordingAudioBlockId = null;
      _capturingMediaBlockId = null;
      await _evaluateMedia(block, capture);
    } on StudentMediaCaptureException catch (error) {
      _recordingAudioBlockId = null;
      _showCaptureFailure(error, block);
    } catch (_) {
      _recordingAudioBlockId = null;
      _showCaptureFailure(
        StudentMediaCaptureException(
          'Kaiwe could not finish that recording. Record the answer again.',
        ),
        block,
      );
    } finally {
      _capturingMediaBlockId = null;
      notifyListeners();
    }
  }

  Future<void> _evaluateMedia(LessonBlock block, StudentMediaCapture capture) {
    return _evaluate(
      block: block,
      attachments: [
        InferenceAttachment(
          name: capture.name,
          mimeType: capture.mimeType,
          bytes: capture.bytes,
        ),
      ],
      assessmentContext: _assessmentContext(),
    );
  }

  void _showCaptureFailure(
    StudentMediaCaptureException error,
    LessonBlock block,
  ) {
    _feedback = error.message;
    _feedbackBlockId = block.id;
    _routeLabel = 'Media capture unavailable';
  }

  Future<void> advanceSelectedLesson() async {
    if (!selectedLessonReadyToAdvance) {
      final status = lessonMasteryStatus(_selectedLessonIndex);
      _feedbackBlockId = null;
      _feedback = status.masteryReached
          ? 'Mark that you understand this lesson before moving on.'
          : 'Review this lesson and try the checks again. Fyre can help explain the parts that feel unclear.';
      notifyListeners();
      return;
    }
    final nextIndex = _selectedLessonIndex + 1;
    if (nextIndex < _package.course.lessons.length) {
      if (_hasActiveMediaCapture) {
        await _cancelAudioCaptureForNavigation();
      }
      if (_disposed) return;
      _unlockedLessonIds.add(_package.course.lessons[nextIndex].id);
      _selectedLessonIndex = nextIndex;
      _feedback = null;
      _feedbackRoute = null;
      _feedbackBlockId = null;
    } else {
      _feedback = 'You finished this lesson pack. Nice work.';
      _feedbackBlockId = null;
    }
    notifyListeners();
    await _persistProgress();
  }

  Future<void> _evaluate({
    required LessonBlock block,
    String? textAnswer,
    int? selectedIndex,
    String? audioAssetPath,
    String? imageAssetPath,
    List<InferenceAttachment> attachments = const [],
    Map<String, Object?> assessmentContext = const {},
  }) async {
    if (_disposed || _evaluationToken != null) return;
    final token = _evaluationToken = InferenceCancellationToken();
    _working = true;
    _feedback = null;
    _feedbackRoute = null;
    _feedbackStatus = 'Checking your answer…';
    _feedbackNeedsCloud = false;
    _feedbackBlockId = block.id;
    _assessmentFeedbackBlockId = block.id;
    _retryFeedback = () => _evaluate(
      block: block,
      textAnswer: textAnswer,
      selectedIndex: selectedIndex,
      audioAssetPath: audioAssetPath,
      imageAssetPath: imageAssetPath,
      attachments: attachments,
      assessmentContext: assessmentContext,
    );
    notifyListeners();
    try {
      final result = await _tutorService.evaluate(
        block: block,
        textAnswer: textAnswer,
        selectedIndex: selectedIndex,
        audioAssetPath: audioAssetPath,
        imageAssetPath: imageAssetPath,
        attachments: attachments,
        assessmentContext: assessmentContext,
        cancellationToken: token,
        onProgress: textAnswer == null
            ? null
            : (progress) {
                if (_disposed || _evaluationToken != token || progress.done) {
                  return;
                }
                if (progress.continuingInCloud) {
                  _feedbackStatus = continuingInCloudMessage;
                } else {
                  _feedbackStatus = null;
                  _feedback = progress.text;
                  _feedbackRoute = progress.route;
                }
                notifyListeners();
              },
      );
      if (_disposed || _evaluationToken != token) return;
      _feedbackStatus = null;
      _retryFeedback = null;
      _feedback = result.message;
      _feedbackBlockId = block.id;
      _feedbackRoute = result.route;
      _routeLabel = result.route.label;
      _recordBlockResult(block, result.correct);
    } catch (error) {
      if (_disposed || _evaluationToken != token) return;
      _feedbackNeedsCloud = error is CloudInferenceRequiredException;
      _feedbackRoute = null;
      final canGradeLocally = selectedIndex != null && block.question != null;
      final locallyCorrect =
          canGradeLocally && block.question!.correctIndex == selectedIndex;
      final inferenceUnavailable = error is InferenceUnavailableException;
      if (inferenceUnavailable && !canGradeLocally) {
        _recordBlockWaiver(block);
      } else if (canGradeLocally ||
          (textAnswer == null && attachments.isEmpty)) {
        _recordBlockResult(block, locallyCorrect);
      }
      _feedback = inferenceUnavailable && !canGradeLocally
          ? '${inferenceErrorMessage(error)} You can skip this check and keep learning.'
          : canGradeLocally
          ? locallyCorrect
                ? 'Nice. This check is complete.'
                : 'Not quite. Try again or open the hint.'
          : attachments.isNotEmpty
          ? 'Kaiwe captured your answer but could not evaluate it. Nothing was '
                'marked complete. ${inferenceErrorMessage(error)}'
          : inferenceErrorMessage(error);
      _feedbackStatus = null;
      _feedbackBlockId = block.id;
      _routeLabel = 'Inference unavailable';
    } finally {
      if (_evaluationToken == token) {
        _evaluationToken = null;
        _working = false;
        if (!_disposed) notifyListeners();
      }
    }
    await _persistProgress();
  }

  void stopEvaluation({bool notify = true}) {
    final token = _evaluationToken;
    if (token == null) return;
    token.cancel();
    _evaluationToken = null;
    _working = false;
    _feedbackStatus = 'Answer check stopped.';
    if (notify && !_disposed) notifyListeners();
  }

  void _recordBlockResult(LessonBlock block, bool correct) {
    final lessonId = _selectedLessonId;
    _blockAttemptsByLesson
        .putIfAbsent(lessonId, () => <String, int>{})
        .update(block.id, (count) => count + 1, ifAbsent: () => 1);
    _blockCorrectnessByLesson.putIfAbsent(
      lessonId,
      () => <String, bool>{},
    )[block.id] = correct;
    final completed = _completedBlocksByLesson.putIfAbsent(
      lessonId,
      () => <String>{},
    );
    completed.add(block.id);
    _waivedBlocksByLesson[lessonId]?.remove(block.id);
    _touchSelectedLesson();
    _unlockFollowingLessonIfMastered();
  }

  void _recordBlockWaiver(LessonBlock block) {
    final lessonId = _selectedLessonId;
    _waivedBlocksByLesson.putIfAbsent(lessonId, () => <String>{}).add(block.id);
    _completedBlocksByLesson[lessonId]?.remove(block.id);
    _blockCorrectnessByLesson[lessonId]?.remove(block.id);
    _blockAttemptsByLesson
        .putIfAbsent(lessonId, () => <String, int>{})
        .update(block.id, (count) => count + 1, ifAbsent: () => 1);
    _touchSelectedLesson();
    _unlockFollowingLessonIfMastered();
  }

  void _touchSelectedLesson() {
    final now = _clock().toUtc();
    _lessonUpdatedAt[_selectedLessonId] = now;
    _progressUpdatedAt = now;
  }

  Map<String, Object?> _assessmentContext() {
    final course = _package.course;
    final lesson = selectedLesson;
    return {
      'courseTitle': course.title,
      'courseSubject': course.subject,
      'courseGrade': course.grade,
      'courseCurriculum': course.curriculum,
      'courseOverview': course.overview,
      'courseObjectives': course.objectives,
      'tutorGoals': course.tutorGoals.map((goal) => goal.toJson()).toList(),
      'masteryRule': course.masteryRule.toJson(),
      'lessonId': lesson.id,
      'lessonTitle': lesson.title,
      'lessonContext': lesson.toJson(),
    };
  }

  List<LessonBlock> _interactiveBlocks(LessonDraft lesson) {
    return lesson.blocks
        .where(
          (block) => switch (block.type) {
            LessonBlockType.multipleChoice ||
            LessonBlockType.textInput ||
            LessonBlockType.audioResponse ||
            LessonBlockType.imageResponse => true,
            _ => false,
          },
        )
        .toList();
  }

  Future<void> restoreProgress() async {
    await _writeTail;
    final progress = await _progressStore.loadProgress(_progressCourse);
    final lessonIds = _package.course.lessons
        .map((lesson) => lesson.id)
        .toSet();
    _unlockedLessonIds
      ..clear()
      ..addAll(
        progress?.unlockedLessonIds.where(lessonIds.contains) ?? const [],
      );
    if (_package.course.lessons.isNotEmpty) {
      _unlockedLessonIds.add(_package.course.lessons.first.id);
    }
    _understoodLessonIds
      ..clear()
      ..addAll(
        progress?.understoodLessonIds.where(lessonIds.contains) ?? const [],
      );
    _completedBlocksByLesson.clear();
    _waivedBlocksByLesson.clear();
    _blockCorrectnessByLesson.clear();
    _blockAttemptsByLesson.clear();
    _lessonUpdatedAt.clear();
    _aiHelpInteractionsByLesson.clear();
    _selectedChoiceIndexes.clear();
    _lessonStages.clear();
    _reachedStages.clear();
    for (final lesson in _package.course.lessons) {
      final savedLesson = progress?.lessons[lesson.id];
      if (savedLesson == null) continue;
      final stage = LessonStage.values
          .where((value) => value.name == savedLesson.stage)
          .firstOrNull;
      final reached = LessonStage.values
          .where((value) => value.name == savedLesson.reachedStage)
          .firstOrNull;
      if (stage != null) _lessonStages[lesson.id] = stage;
      if (reached != null) _reachedStages[lesson.id] = reached;
      final blockIds = lesson.blocks.map((block) => block.id).toSet();
      final completed = savedLesson.completedBlockIds.intersection(blockIds);
      final waived = savedLesson.waivedBlockIds.intersection(blockIds);
      if (waived.isNotEmpty) {
        _waivedBlocksByLesson[lesson.id] = waived;
      }
      final correctness = <String, bool>{};
      for (final entry in savedLesson.blockCorrectness.entries) {
        if (blockIds.contains(entry.key)) {
          correctness[entry.key] = entry.value;
        }
      }
      if (correctness.isNotEmpty) {
        _blockCorrectnessByLesson[lesson.id] = correctness;
      }
      final attempts = <String, int>{};
      for (final entry in savedLesson.blockAttemptCounts.entries) {
        if (blockIds.contains(entry.key) && entry.value > 0) {
          attempts[entry.key] = entry.value;
        }
      }
      if (attempts.isNotEmpty) {
        _blockAttemptsByLesson[lesson.id] = attempts;
      }
      final assessed = <String>{
        ...completed,
        ...correctness.keys,
        ...attempts.keys,
      }..removeAll(waived);
      if (assessed.isNotEmpty) {
        _completedBlocksByLesson[lesson.id] = assessed;
      }
      final lessonUpdatedAt = savedLesson.updatedAt;
      if (lessonUpdatedAt != null) {
        _lessonUpdatedAt[lesson.id] = lessonUpdatedAt;
      }
      if (savedLesson.aiHelpInteractions > 0) {
        _aiHelpInteractionsByLesson[lesson.id] = savedLesson.aiHelpInteractions;
      }
    }
    _progressUpdatedAt = progress?.updatedAt;
    final selectedLessonId = progress?.selectedLessonId;
    final selectedIndex = _package.course.lessons.indexWhere(
      (lesson) =>
          lesson.id == selectedLessonId &&
          _unlockedLessonIds.contains(lesson.id),
    );
    if (selectedIndex >= 0) {
      _selectedLessonIndex = selectedIndex;
    } else if (_selectedLessonIndex >= _package.course.lessons.length ||
        (_package.course.lessons.isNotEmpty &&
            !_unlockedLessonIds.contains(_selectedLessonId))) {
      _selectedLessonIndex = 0;
    }
    notifyListeners();
  }

  Future<void> _persistProgress() async {
    _progressUpdatedAt = _clock().toUtc();
    final snapshot = _progressSnapshot;
    final write = _writeTail.then((_) => _progressStore.saveProgress(snapshot));
    _writeTail = write.then<void>((_) {}, onError: (_, _) {});
    _latestWrite = write;
    await write;
  }

  Future<void> flushProgress() => _latestWrite;

  Future<void> saveProgressReport() => _deliverProgressReport(
    (document) => _progressReportGateway.save(document),
  );

  Future<void> shareProgressReport({Rect? sharePositionOrigin}) {
    return _deliverProgressReport(
      (document) => _progressReportGateway.share(
        document,
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }

  Future<void> _deliverProgressReport(
    Future<ProgressReportDeliveryResult> Function(
      StudentProgressReportDocument document,
    )
    deliver,
  ) async {
    if (_reportWorking) return;
    _reportWorking = true;
    _reportStatusMessage = null;
    _reportStatusIsError = false;
    notifyListeners();
    try {
      await flushProgress();
      final persisted =
          await _progressStore.loadProgress(_progressCourse) ??
          _progressSnapshot;
      final report = _progressReportService.buildReport(
        package: _package,
        progress: persisted,
        generatedAt: _clock(),
        learnerProfile: _learnerProfile,
      );
      final result = await deliver(_progressReportService.render(report));
      switch (result.status) {
        case ProgressReportDeliveryStatus.saved:
          _reportStatusMessage = result.location == null
              ? 'Progress report downloaded.'
              : 'Progress report saved to ${result.location}.';
          break;
        case ProgressReportDeliveryStatus.shared:
          _reportStatusMessage = 'Progress report shared.';
          break;
        case ProgressReportDeliveryStatus.cancelled:
          _reportStatusMessage = 'Progress report export canceled.';
          break;
        case ProgressReportDeliveryStatus.unavailable:
          _reportStatusMessage =
              'Sharing is unavailable on this device. Download the report instead.';
          _reportStatusIsError = true;
          break;
      }
    } catch (error) {
      _reportStatusMessage = 'Could not export progress report: $error';
      _reportStatusIsError = true;
    } finally {
      _reportWorking = false;
      notifyListeners();
    }
  }

  PlaygroundProgressIdentity get _progressIdentity =>
      PlaygroundProgressIdentity(
        packageId: _package.manifest.packageId,
        courseId: _package.course.id,
        contentFingerprint: CourseRevision.packageFingerprint(_package),
      );

  PlaygroundProgressCourse get _progressCourse => PlaygroundProgressCourse(
    identity: _progressIdentity,
    lessons: _package.course.lessons.map(
      (lesson) => PlaygroundLessonDefinition(
        lessonId: lesson.id,
        blockIds: lesson.blocks.map((block) => block.id),
      ),
    ),
  );

  PlaygroundProgressSnapshot get _progressSnapshot {
    final lessons = <String, PlaygroundLessonProgress>{};
    for (final lesson in _package.course.lessons) {
      final completed = _completedBlocksByLesson[lesson.id] ?? const {};
      final waived = _waivedBlocksByLesson[lesson.id] ?? const {};
      final correctness =
          _blockCorrectnessByLesson[lesson.id] ?? const <String, bool>{};
      final attempts =
          _blockAttemptsByLesson[lesson.id] ?? const <String, int>{};
      final interactions = _aiHelpInteractionsByLesson[lesson.id] ?? 0;
      final updatedAt = _lessonUpdatedAt[lesson.id];
      if (_lessonStages.containsKey(lesson.id) ||
          completed.isNotEmpty ||
          waived.isNotEmpty ||
          correctness.isNotEmpty ||
          attempts.isNotEmpty ||
          interactions > 0 ||
          updatedAt != null) {
        lessons[lesson.id] = PlaygroundLessonProgress(
          stage: _lessonStages[lesson.id]?.name,
          reachedStage: _reachedStages[lesson.id]?.name,
          completedBlockIds: completed,
          waivedBlockIds: waived,
          blockCorrectness: correctness,
          blockAttemptCounts: attempts,
          aiHelpInteractions: interactions,
          updatedAt: updatedAt,
        );
      }
    }
    return PlaygroundProgressSnapshot(
      identity: _progressIdentity,
      selectedLessonId: _package.course.lessons.isEmpty
          ? null
          : _selectedLessonId,
      unlockedLessonIds: _unlockedLessonIds,
      understoodLessonIds: _understoodLessonIds,
      lessons: lessons,
      updatedAt: _progressUpdatedAt,
    );
  }

  String get _selectedLessonId =>
      _package.course.lessons[_selectedLessonIndex].id;

  bool _isCurrentMediaCapture(int generation) =>
      !_disposed && generation == _mediaCaptureGeneration;

  bool get _hasActiveMediaCapture =>
      _recordingAudioBlockId != null || _capturingMediaBlockId != null;

  Future<void> _cancelAudioCaptureForNavigation() async {
    _mediaCaptureGeneration++;
    final hadActiveCapture = _hasActiveMediaCapture;
    _recordingAudioBlockId = null;
    _capturingMediaBlockId = null;
    if (!hadActiveCapture) return;
    try {
      await _mediaCaptureService.cancelAudioRecording();
    } catch (_) {
      // Navigation must not be blocked by recorder cleanup failures.
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _evaluationToken?.cancel();
    _mediaCaptureGeneration++;
    _recordingAudioBlockId = null;
    _capturingMediaBlockId = null;
    unawaited(_mediaCaptureService.dispose());
    super.dispose();
  }
}

class PlaygroundLessonMasteryStatus {
  const PlaygroundLessonMasteryStatus({
    required this.score,
    required this.correctCount,
    required this.requiredCorrectCount,
    required this.completedChecks,
    required this.totalChecks,
    required this.understood,
    required this.checksComplete,
    required this.masteryReached,
    required this.readyToAdvance,
  });

  final double score;
  final int correctCount;
  final int requiredCorrectCount;
  final int completedChecks;
  final int totalChecks;
  final bool understood;
  final bool checksComplete;
  final bool masteryReached;
  final bool readyToAdvance;
}
