import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/services/tutor_service.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile.dart';
import 'package:kaiwe/data/repositories/playground_progress_store.dart';
import 'package:kaiwe/data/services/student_progress_report_service.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/models/student_progress_report.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/playground/view_models/playground_view_model.dart';

void main() {
  test('records exact attempts and exports the persisted snapshot', () async {
    var now = DateTime.utc(2026, 7, 13, 15, 20);
    const quiz = LessonBlock(
      id: 'quiz-1',
      type: LessonBlockType.multipleChoice,
      question: QuestionBlock(
        id: 'question-1',
        question: 'Which fraction equals one half?',
        options: ['1/3', '1/2'],
        correctIndex: 1,
        hint: 'Compare equal parts.',
      ),
    );
    final package = _packageWithLessons(const [
      LessonDraft(id: 'lesson-1', title: 'Equal parts', blocks: [quiz]),
    ]);
    final store = _MemoryProgressStore();
    final gateway = _ReportGateway();
    final viewModel = PlaygroundViewModel(
      package: package,
      tutorService: const TutorService(router: InferenceRouter(clients: [])),
      progressStore: store,
      progressReportGateway: gateway,
      learnerProfile: const KaiweUserProfile(
        firstName: 'Amara',
        lastName: 'Okafor',
        role: KaiweUserRole.pupil,
      ),
      clock: () => now,
    );

    await viewModel.answerMultipleChoice(quiz, 0);
    now = DateTime.utc(2026, 7, 13, 15, 25);
    await viewModel.answerMultipleChoice(quiz, 1);
    await viewModel.markSelectedLessonUnderstood();
    await viewModel.saveProgressReport();

    expect(store.saved?.lessons['lesson-1']?.blockAttemptCounts, {'quiz-1': 2});
    expect(
      store.saved?.lessons['lesson-1']?.updatedAt,
      DateTime.utc(2026, 7, 13, 15, 25),
    );
    expect(store.saved?.updatedAt, DateTime.utc(2026, 7, 13, 15, 25));
    expect(
      gateway.savedDocument?.markdown,
      contains('Lessons mastered: 1 of 1'),
    );
    expect(
      gateway.savedDocument?.markdown,
      contains('**Learner:** Amara Okafor'),
    );
    expect(
      gateway.savedDocument?.markdown,
      contains('| Which fraction equals one half? | Correct | 2 |'),
    );
    expect(viewModel.reportStatusMessage, 'Progress report downloaded.');
    expect(viewModel.reportStatusIsError, isFalse);
  });

  test(
    'share cancellation stays honest and forwards the share origin',
    () async {
      final gateway = _ReportGateway(
        shareResult: const ProgressReportDeliveryResult(
          ProgressReportDeliveryStatus.cancelled,
        ),
      );
      final package = _packageWithLessons(const []);
      final viewModel = PlaygroundViewModel(
        package: package,
        tutorService: const TutorService(router: InferenceRouter(clients: [])),
        progressStore: _MemoryProgressStore(),
        progressReportGateway: gateway,
        clock: () => DateTime.utc(2026, 7, 13),
      );
      const origin = Rect.fromLTWH(10, 20, 30, 40);

      await viewModel.shareProgressReport(sharePositionOrigin: origin);

      expect(gateway.shareOrigin, origin);
      expect(viewModel.reportStatusMessage, 'Progress report export canceled.');
      expect(viewModel.reportStatusIsError, isFalse);
    },
  );

  test(
    'report delivery failures are visible and do not claim success',
    () async {
      final package = _packageWithLessons(const []);
      final viewModel = PlaygroundViewModel(
        package: package,
        tutorService: const TutorService(router: InferenceRouter(clients: [])),
        progressStore: _MemoryProgressStore(),
        progressReportGateway: _ReportGateway(
          saveError: StateError('disk full'),
        ),
        clock: () => DateTime.utc(2026, 7, 13),
      );

      await viewModel.saveProgressReport();

      expect(viewModel.reportStatusMessage, contains('disk full'));
      expect(viewModel.reportStatusIsError, isTrue);
      expect(viewModel.reportWorking, isFalse);
    },
  );
}

LearnPackage _packageWithLessons(List<LessonDraft> lessons) {
  final source = buildSampleFractionsPackage();
  return source.copyWith(course: source.course.copyWith(lessons: lessons));
}

class _MemoryProgressStore implements PlaygroundProgressStore {
  PlaygroundProgressSnapshot? saved;

  @override
  Future<PlaygroundProgressSnapshot?> loadProgress(
    PlaygroundProgressCourse course,
  ) async {
    return saved;
  }

  @override
  Future<void> saveProgress(PlaygroundProgressSnapshot progress) async {
    saved = progress;
  }
}

class _ReportGateway implements StudentProgressReportGateway {
  _ReportGateway({
    this.shareResult = const ProgressReportDeliveryResult(
      ProgressReportDeliveryStatus.shared,
    ),
    this.saveError,
  });

  final ProgressReportDeliveryResult shareResult;
  final Object? saveError;
  StudentProgressReportDocument? savedDocument;
  Rect? shareOrigin;

  @override
  Future<ProgressReportDeliveryResult> save(
    StudentProgressReportDocument document,
  ) async {
    if (saveError != null) throw saveError!;
    savedDocument = document;
    return const ProgressReportDeliveryResult(
      ProgressReportDeliveryStatus.saved,
    );
  }

  @override
  Future<ProgressReportDeliveryResult> share(
    StudentProgressReportDocument document, {
    Rect? sharePositionOrigin,
  }) async {
    shareOrigin = sharePositionOrigin;
    return shareResult;
  }
}
