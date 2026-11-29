import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile.dart';
import 'package:kaiwe/data/repositories/playground_progress_store.dart';
import 'package:kaiwe/data/services/student_progress_report_service.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/course_revision.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/models/mastery_rule.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';

void main() {
  test(
    'renders deterministic teacher-readable progress without fake attempts',
    () {
      const completedQuiz = LessonBlock(
        id: 'quiz-complete',
        type: LessonBlockType.multipleChoice,
        question: QuestionBlock(
          id: 'question-complete',
          question: 'Which fraction equals one half?',
          options: ['1/2', '1/3'],
          correctIndex: 0,
          hint: 'Compare the parts.',
        ),
      );
      const legacyQuiz = LessonBlock(
        id: 'quiz-legacy',
        type: LessonBlockType.multipleChoice,
        question: QuestionBlock(
          id: 'question-legacy',
          question: 'Which fraction is larger?',
          options: ['1/4', '1/2'],
          correctIndex: 1,
          hint: 'Use a common whole.',
        ),
      );
      final source = buildSampleFractionsPackage();
      final package = source.copyWith(
        course: source.course.copyWith(
          title: 'Fractions & Fair Shares',
          lessons: const [
            LessonDraft(
              id: 'lesson-complete',
              title: 'Equal parts',
              blocks: [completedQuiz],
            ),
            LessonDraft(
              id: 'lesson-legacy',
              title: 'Compare fractions',
              blocks: [legacyQuiz],
            ),
          ],
        ),
      );
      final progress = PlaygroundProgressSnapshot(
        identity: PlaygroundProgressIdentity(
          packageId: package.manifest.packageId,
          courseId: package.course.id,
        ),
        unlockedLessonIds: const {'lesson-complete', 'lesson-legacy'},
        understoodLessonIds: const {'lesson-complete'},
        updatedAt: DateTime.utc(2026, 7, 13, 15, 30),
        lessons: {
          'lesson-complete': PlaygroundLessonProgress(
            completedBlockIds: const {'quiz-complete'},
            blockCorrectness: const {'quiz-complete': true},
            blockAttemptCounts: const {'quiz-complete': 2},
            gemmaHelpInteractions: 1,
            updatedAt: DateTime.utc(2026, 7, 13, 15, 20),
          ),
          'lesson-legacy': PlaygroundLessonProgress(
            blockCorrectness: const {'quiz-legacy': false},
            updatedAt: DateTime.utc(2026, 7, 12, 18),
          ),
        },
      );
      const service = StudentProgressReportService();

      final report = service.buildReport(
        package: package,
        progress: progress,
        generatedAt: DateTime.utc(2026, 7, 13, 16),
        learnerProfile: const KaiweUserProfile(
          firstName: 'Ada',
          lastName: 'Lovelace',
          role: KaiweUserRole.pupil,
        ),
      );
      final first = service.render(report);
      final second = service.render(report);

      expect(first.fileName, 'fractions-fair-shares-progress.md');
      expect(first.markdown, second.markdown);
      expect(report.learnerName, 'Ada Lovelace');
      expect(report.learnerProfileRole, 'Student');
      expect(report.packageId, package.manifest.packageId);
      expect(report.courseId, package.course.id);
      expect(report.packageVersion, package.manifest.version);
      expect(
        report.contentFingerprint,
        CourseRevision.packageFingerprint(package),
      );
      expect(first.markdown, contains('**Learner:** Ada Lovelace'));
      expect(first.markdown, contains('**Learner profile:** Student'));
      expect(
        first.markdown,
        contains('**Package ID:** ${package.manifest.packageId}'),
      );
      expect(first.markdown, contains('**Course ID:** ${package.course.id}'));
      expect(first.markdown, contains('**Package version:** 1.0.0'));
      expect(
        first.markdown,
        contains('**Content fingerprint:** ${report.contentFingerprint}'),
      );
      expect(first.markdown, contains('Lessons mastered: 1 of 2 (50%)'));
      expect(first.markdown, contains('Practice blocks completed: 2 of 2'));
      expect(first.markdown, contains('Quizzes correct: 1 of 2 assessed'));
      expect(
        first.markdown,
        contains('| Which fraction equals one half? | Correct | 2 |'),
      );
      expect(
        first.markdown,
        contains('| Which fraction is larger? | Incorrect | Not recorded |'),
      );
      expect(first.markdown, contains('2026-07-13 15:30 UTC'));
      expect(
        first.markdown,
        contains('reports only activity saved on this device'),
      );
    },
  );

  test(
    'reports untouched quizzes as zero attempts and no activity timestamp',
    () {
      final source = buildSampleFractionsPackage();
      const quiz = LessonBlock(
        id: 'quiz-new',
        type: LessonBlockType.multipleChoice,
        question: QuestionBlock(
          id: 'question-new',
          question: 'Choose the unit fraction.',
          options: ['1/3', '2/3'],
          correctIndex: 0,
          hint: 'Look at the numerator.',
        ),
      );
      final package = source.copyWith(
        course: source.course.copyWith(
          lessons: const [
            LessonDraft(
              id: 'lesson-new',
              title: 'Unit fractions',
              blocks: [quiz],
            ),
          ],
        ),
      );
      const service = StudentProgressReportService();
      final document = service.render(
        service.buildReport(
          package: package,
          progress: PlaygroundProgressSnapshot(
            identity: PlaygroundProgressIdentity(
              packageId: package.manifest.packageId,
              courseId: package.course.id,
            ),
          ),
          generatedAt: DateTime.utc(2026, 7, 13),
        ),
      );

      expect(
        document.markdown,
        contains('| Choose the unit fraction. | Not attempted | 0 |'),
      );
      expect(
        document.markdown,
        contains('Last recorded activity: Not recorded'),
      );
      expect(document.markdown, contains('**Learner:** Not recorded'));
      expect(document.markdown, contains('**Learner profile:** Not recorded'));
    },
  );

  test('content fingerprint changes when report course content changes', () {
    final source = buildSampleFractionsPackage();
    final changed = source.copyWith(
      course: source.course.copyWith(title: 'Updated fractions course'),
    );
    const service = StudentProgressReportService();

    final originalReport = service.buildReport(
      package: source,
      progress: PlaygroundProgressSnapshot(
        identity: PlaygroundProgressIdentity(
          packageId: source.manifest.packageId,
          courseId: source.course.id,
        ),
      ),
      generatedAt: DateTime.utc(2026, 7, 13),
    );
    final changedReport = service.buildReport(
      package: changed,
      progress: PlaygroundProgressSnapshot(
        identity: PlaygroundProgressIdentity(
          packageId: changed.manifest.packageId,
          courseId: changed.course.id,
        ),
      ),
      generatedAt: DateTime.utc(2026, 7, 13),
    );

    expect(originalReport.contentFingerprint, isNotEmpty);
    expect(
      changedReport.contentFingerprint,
      isNot(originalReport.contentFingerprint),
    );
    expect(
      service.render(changedReport).markdown,
      contains('**Content fingerprint:** ${changedReport.contentFingerprint}'),
    );
  });

  test('reports mastery when all four checks are assessed at 75 percent', () {
    final source = buildSampleFractionsPackage();
    final blocks = List.generate(
      4,
      (index) => LessonBlock(
        id: 'check-${index + 1}',
        type: LessonBlockType.multipleChoice,
        question: QuestionBlock(
          id: 'question-${index + 1}',
          question: 'Check ${index + 1}',
          options: const ['Correct', 'Incorrect'],
          correctIndex: 0,
          hint: 'Try again.',
        ),
      ),
    );
    final package = source.copyWith(
      course: source.course.copyWith(
        masteryRule: const MasteryRule(
          threshold: .75,
          requiredCorrectAnswers: 3,
        ),
        lessons: [
          LessonDraft(
            id: 'threshold-lesson',
            title: 'Threshold lesson',
            blocks: blocks,
          ),
        ],
      ),
    );
    final report = const StudentProgressReportService().buildReport(
      package: package,
      progress: PlaygroundProgressSnapshot(
        identity: PlaygroundProgressIdentity(
          packageId: package.manifest.packageId,
          courseId: package.course.id,
        ),
        understoodLessonIds: const {'threshold-lesson'},
        lessons: {
          'threshold-lesson': PlaygroundLessonProgress(
            completedBlockIds: const {'check-1', 'check-2', 'check-3'},
            blockCorrectness: const {
              'check-1': true,
              'check-2': true,
              'check-3': true,
              'check-4': false,
            },
            blockAttemptCounts: const {
              'check-1': 1,
              'check-2': 1,
              'check-3': 1,
              'check-4': 1,
            },
          ),
        },
      ),
      generatedAt: DateTime.utc(2026, 7, 13),
    );

    expect(report.completedLessons, 1);
    expect(report.completedPracticeBlocks, 4);
    expect(report.lessons.single.completed, isTrue);
    expect(report.lessons.single.completedPracticeBlocks, 4);
    expect(report.lessons.single.correctPracticeBlocks, 3);

    final document = const StudentProgressReportService().render(report);
    expect(document.markdown, contains('Lessons mastered: 1 of 1 (100%)'));
    expect(document.markdown, contains('Practice blocks completed: 4 of 4'));
    expect(document.markdown, contains('Quizzes correct: 3 of 4 assessed'));
    expect(document.markdown, contains('- Status: Mastered'));
  });

  test('reports AI checks waived while inference was unavailable', () {
    final source = buildSampleFractionsPackage();
    const block = LessonBlock(
      id: 'audio-check',
      type: LessonBlockType.audioResponse,
      prompt: 'Explain the idea aloud.',
    );
    final package = source.copyWith(
      course: source.course.copyWith(
        lessons: const [
          LessonDraft(id: 'lesson-ai', title: 'AI check', blocks: [block]),
        ],
      ),
    );
    final report = const StudentProgressReportService().buildReport(
      package: package,
      progress: PlaygroundProgressSnapshot(
        identity: PlaygroundProgressIdentity(
          packageId: package.manifest.packageId,
          courseId: package.course.id,
        ),
        understoodLessonIds: const {'lesson-ai'},
        lessons: {
          'lesson-ai': PlaygroundLessonProgress(
            waivedBlockIds: const {'audio-check'},
            blockAttemptCounts: const {'audio-check': 1},
          ),
        },
      ),
      generatedAt: DateTime.utc(2026, 7, 13),
    );
    final document = const StudentProgressReportService().render(report);

    expect(report.completedLessons, 1);
    expect(report.totalPracticeBlocks, 0);
    expect(report.waivedPracticeBlocks, 1);
    expect(
      document.markdown,
      contains('AI checks skipped while inference was unavailable: 1'),
    );
  });
}
