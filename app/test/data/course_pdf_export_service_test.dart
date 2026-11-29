import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/data/services/course_pdf_export_service.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/models/mastery_rule.dart';
import 'package:kaiwe/domain/models/tutor_goal.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('builds a printable PDF from course content', () async {
    final package = buildSampleFractionsPackage();
    final bytes = await const CoursePdfExportService().buildPdf(package.course);

    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('splits long lesson and quiz content across PDF pages', () async {
    final longText = List.filled(
      80,
      'Direct and indirect speech needs repeated examples with tense shifts, '
      'pronoun changes, reporting verbs, and punctuation notes.',
    ).join(' ');
    final course = CourseDraft(
      id: 'long-course',
      title: 'Tenses',
      subject: 'English',
      grade: 'Grade 7',
      curriculum: 'General',
      language: 'English',
      overview: longText,
      objectives: const ['Recognize tense shifts in reported speech.'],
      lessons: [
        LessonDraft(
          id: 'lesson-1',
          title: 'Reported Speech',
          blocks: [
            LessonBlock(
              id: 'highlight-1',
              type: LessonBlockType.highlight,
              text: longText,
            ),
            LessonBlock(
              id: 'quiz-1',
              type: LessonBlockType.multipleChoice,
              question: QuestionBlock(
                id: 'question-1',
                question: longText,
                options: [longText, longText, longText, longText],
                correctIndex: 0,
                hint: 'Track the reporting verb and tense shift.',
              ),
            ),
          ],
        ),
      ],
      masteryRule: const MasteryRule(threshold: 0.8, requiredCorrectAnswers: 1),
      tutorGoals: const [
        TutorGoal(
          id: 'goal-1',
          description: 'Give feedback on tense shifts.',
          successCriteria: 'The learner explains the tense change.',
        ),
      ],
    );

    final bytes = await const CoursePdfExportService().buildPdf(course);

    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
