import '../models/course_draft.dart';
import '../models/learn_asset.dart';
import '../models/learn_package.dart';
import '../models/lesson_block.dart';
import '../models/mastery_rule.dart';
import '../models/tutor_goal.dart';

LearnPackage buildSampleFractionsPackage({
  String title = 'Fractions',
  String subject = 'Mathematics',
  String grade = 'Primary 3',
  String curriculum = 'NERDC (Nigeria)',
  String language = 'Yoruba + English fallback',
}) {
  final course = CourseDraft(
    id: 'fractions-primary-3',
    title: title,
    subject: subject,
    grade: grade,
    curriculum: curriculum,
    language: language,
    overview:
        'Kaiwe turns a teacher lesson into a portable, interactive course. This Fractions module introduces parts of a whole, checks understanding, and prepares learners for mastery-based practice with local AI tutoring support.',
    objectives: const [
      'Define a fraction as a part of a whole.',
      'Identify and name fractions such as half and quarter.',
      'Shade or divide shapes into equal parts.',
      'Apply fractions to everyday examples.',
    ],
    lessons: const [
      LessonDraft(
        id: 'lesson-1',
        title: 'Introduction',
        blocks: [
          LessonBlock(
            id: 'intro-heading',
            type: LessonBlockType.heading,
            title: 'Introduction',
            text: 'Fractions help us talk about fair shares.',
          ),
          LessonBlock(
            id: 'intro-paragraph',
            type: LessonBlockType.paragraph,
            text:
                'When we share food, paper, or shapes into equal pieces, each piece can be described with a fraction.',
          ),
        ],
      ),
      LessonDraft(
        id: 'lesson-2',
        title: 'What is a fraction?',
        blocks: [
          LessonBlock(
            id: 'fraction-heading',
            type: LessonBlockType.heading,
            title: 'What is a fraction?',
          ),
          LessonBlock(
            id: 'fraction-story',
            type: LessonBlockType.paragraph,
            text:
                'Have you ever shared a banana, an orange, or a biscuit with someone? When you cut something into two or more equal pieces, each piece is called a fraction.',
          ),
          LessonBlock(
            id: 'fraction-highlight',
            type: LessonBlockType.highlight,
            title: 'Highlight',
            text: 'A fraction is a part of a whole.',
          ),
          LessonBlock(
            id: 'whole-and-part',
            type: LessonBlockType.paragraph,
            title: 'Whole and Part',
            text:
                'A whole means one complete thing, like one full cake, one apple, or one piece of paper. A part is one equal piece when the whole is divided.',
          ),
          LessonBlock(
            id: 'key-definitions',
            type: LessonBlockType.definitions,
            title: 'Key Definitions',
            items: {
              'Whole': 'A complete thing',
              'Part': 'One equal piece of a whole',
              'Fraction': 'A number that shows equal parts of a whole',
            },
          ),
          LessonBlock(
            id: 'question-fraction-meaning',
            type: LessonBlockType.multipleChoice,
            question: QuestionBlock(
              id: 'question-fraction-meaning-prompt',
              question: 'What is a fraction?',
              options: [
                'A whole number',
                'A part of a whole',
                'A type of colour',
              ],
              correctIndex: 1,
              hint:
                  'A fraction names one or more equal parts of something whole.',
              explanations: {
                0: 'A whole number counts complete things, not equal parts.',
                1: 'Yes. Fractions describe equal parts of a whole.',
                2: 'Colours can be sorted or mixed, but they are not fractions.',
              },
            ),
          ),
          LessonBlock(
            id: 'question-own-words',
            type: LessonBlockType.textInput,
            prompt: 'Explain in your own words what a fraction means.',
          ),
          LessonBlock(
            id: 'question-say-answer',
            type: LessonBlockType.audioResponse,
            prompt: 'Say one real-life example of a fraction.',
          ),
          LessonBlock(
            id: 'question-photo-work',
            type: LessonBlockType.imageResponse,
            prompt: 'Take a photo of a shape divided into equal parts.',
          ),
        ],
      ),
    ],
    masteryRule: const MasteryRule(threshold: .8, requiredCorrectAnswers: 2),
    tutorGoals: const [
      TutorGoal(
        id: 'goal-understand-parts',
        description: 'Help the pupil understand fractions as equal parts.',
        successCriteria:
            'The pupil can identify a fraction and explain it with a real object.',
      ),
    ],
  );

  return LearnPackage(
    manifest: LearnManifest(
      packageId: course.id,
      version: '1.0.0',
      entrypoint: 'course.json',
      createdBy: 'Kaiwe Studio',
      assets: const [
        LearnAsset(
          path: 'assets/fraction-circle.txt',
          mediaType: 'text/plain',
          description:
              'Sample asset verifying .learn bundles carry local files.',
        ),
      ],
    ),
    course: course,
    assetBytes: const {
      'assets/fraction-circle.txt': [
        70,
        114,
        97,
        99,
        116,
        105,
        111,
        110,
        32,
        97,
        115,
        115,
        101,
        116,
      ],
    },
  );
}
