import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/domain/models/ai_edit_action.dart';
import 'package:kaiwe/domain/models/ai_edit.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/domain/services/ai_edit_action_applier.dart';
import 'package:kaiwe/domain/services/learn_bundle_codec.dart';
import 'package:kaiwe/domain/services/learn_document.dart';

void main() {
  test('AiEditActionApplier updates target block text only', () {
    const applier = AiEditActionApplier();
    final package = buildSampleFractionsPackage();

    final updated = applier.apply(
      package,
      const AiEditAction(
        type: AiEditActionType.updateBlockText,
        targetId: 'fraction-highlight',
        value: 'A fraction is one equal share of a whole.',
        summary: 'Updated highlight',
      ),
    );

    final target = updated.course.lessons.last.blocks.firstWhere(
      (block) => block.text == 'A fraction is one equal share of a whole.',
    );
    final untouched = updated.course.lessons.last.blocks.firstWhere(
      (block) => block.text?.contains('Have you ever shared') ?? false,
    );

    expect(target.text, 'A fraction is one equal share of a whole.');
    expect(untouched.text, package.course.lessons.last.blocks[1].text);
  });

  test('AiEditActionApplier updates a typed content block by stable id', () {
    const applier = AiEditActionApplier();
    final package = buildSampleFractionsPackage();

    final updated = applier.apply(
      package,
      const AiEditAction(
        type: AiEditActionType.updateContentBlock,
        targetId: 'question-own-words',
        value: 'Write one sentence explaining equal parts.',
        summary: 'Updated response prompt',
      ),
    );

    final target = updated.course.lessons.last.blocks.firstWhere(
      (block) => block.prompt == 'Write one sentence explaining equal parts.',
    );

    expect(target.prompt, 'Write one sentence explaining equal parts.');
  });

  test('AiEditActionApplier updates a quiz question by stable id', () {
    const applier = AiEditActionApplier();
    final package = buildSampleFractionsPackage();

    final updated = applier.apply(
      package,
      const AiEditAction(
        type: AiEditActionType.updateQuizQuestion,
        targetId: 'question-fraction-meaning',
        payload: {
          'text': 'Which sentence best explains a fraction?',
          'hint': 'Think about equal parts.',
        },
        summary: 'Updated quiz question',
      ),
    );

    final target = updated.course.lessons.last.blocks.firstWhere(
      (block) =>
          block.question?.question ==
          'Which sentence best explains a fraction?',
    );

    expect(
      target.question!.question,
      'Which sentence best explains a fraction?',
    );
    expect(target.question!.hint, 'Think about equal parts.');
  });

  test(
    'Kaiwe AI quiz update replaces answers and survives .learn round trip',
    () {
      const applier = AiEditActionApplier();
      const bundleCodec = LearnBundleCodec();
      final package = LearnDocument.fromPackage(
        buildSampleFractionsPackage(),
      ).package;
      final originalBlock = package.course.lessons
          .expand((lesson) => lesson.blocks)
          .firstWhere(
            (block) => block.question?.question == 'What is a fraction?',
          );
      final originalQuestion = originalBlock.question!;
      final oldAnswer = originalQuestion.options[originalQuestion.correctIndex];
      const firstNewAnswer = 'A number that names equal shares of a whole';
      const secondNewAnswer =
          'A ratio written with a numerator and denominator';
      final options = [
        firstNewAnswer,
        oldAnswer,
        secondNewAnswer,
        'A label for any complete object',
      ];
      final action = KaiweAiEditAction(
        type: KaiweAiEditActionType.updateQuiz,
        quizId: originalBlock.id,
        questionText: 'Which descriptions correctly define a fraction?',
        quizType: 'multiple_choice',
        options: options,
        answer: '$firstNewAnswer; $secondNewAnswer',
        hint: 'Look for equal parts and fraction notation.',
        explanation: 'Both descriptions capture valid fraction meanings.',
        summary: 'Updated the fraction check.',
      ).toAiEditAction();

      final updated = applier.apply(package, action!);
      final question = updated.course.lessons
          .expand((lesson) => lesson.blocks)
          .firstWhere((block) => block.id == originalBlock.id)
          .question!;

      bool answersPass(QuestionBlock candidate, Iterable<String> answers) {
        final selectedIndexes = answers
            .map(candidate.options.indexOf)
            .where((index) => index >= 0)
            .toSet();
        final correctIndexes = candidate.correctIndexes.isEmpty
            ? {candidate.correctIndex}
            : candidate.correctIndexes.toSet();
        return selectedIndexes.length == correctIndexes.length &&
            selectedIndexes.containsAll(correctIndexes);
      }

      expect(question.questionType, 'multipleChoice');
      expect(question.options, options);
      expect(question.correctIndex, 0);
      expect(question.correctIndexes, [0, 2]);
      expect(answersPass(question, [firstNewAnswer, secondNewAnswer]), isTrue);
      expect(answersPass(question, [oldAnswer]), isFalse);
      expect(question.hint, 'Look for equal parts and fraction notation.');
      expect(question.explanations, {
        0: 'Both descriptions capture valid fraction meanings.',
        2: 'Both descriptions capture valid fraction meanings.',
      });
      expect(question.optionIds.take(3), originalQuestion.optionIds);
      expect(question.optionIds, hasLength(options.length));
      expect(question.optionIds.toSet(), hasLength(options.length));
      expect(question.optionIds.last, matches(RegExp(r'^o-[A-Za-z0-9]{2,}$')));

      final decoded = bundleCodec.decode(bundleCodec.encode(updated));
      final decodedQuestion = decoded.course.lessons
          .expand((lesson) => lesson.blocks)
          .firstWhere(
            (block) =>
                block.question?.question ==
                'Which descriptions correctly define a fraction?',
          )
          .question!;
      expect(decodedQuestion.questionType, question.questionType);
      expect(decodedQuestion.options, question.options);
      expect(decodedQuestion.optionIds, question.optionIds);
      expect(decodedQuestion.correctIndex, question.correctIndex);
      expect(decodedQuestion.correctIndexes, question.correctIndexes);
      expect(decodedQuestion.hint, question.hint);
      expect(decodedQuestion.explanations, question.explanations);
      expect(
        answersPass(decodedQuestion, [firstNewAnswer, secondNewAnswer]),
        isTrue,
      );
      expect(answersPass(decodedQuestion, [oldAnswer]), isFalse);
    },
  );

  test('AiEditActionApplier moves a content block by stable id', () {
    const applier = AiEditActionApplier();
    final package = buildSampleFractionsPackage();

    final updated = applier.apply(
      package,
      const AiEditAction(
        type: AiEditActionType.moveContentBlock,
        targetId: 'fraction-highlight',
        lessonId: 'lesson-2',
        referenceId: 'fraction-story',
        position: 'before',
        summary: 'Moved highlight before the story',
      ),
    );

    final blocks = updated.course.lessons.last.blocks;
    final highlightIndex = blocks.indexWhere(
      (block) => block.text == 'A fraction is a part of a whole.',
    );
    final storyIndex = blocks.indexWhere(
      (block) => block.text?.contains('Have you ever shared') ?? false,
    );

    expect(highlightIndex, storyIndex - 1);
  });

  test('AiEditActionApplier leaves conversational actions unchanged', () {
    const applier = AiEditActionApplier();
    final package = buildSampleFractionsPackage();

    for (final type in [
      AiEditActionType.askQuestion,
      AiEditActionType.suggest,
      AiEditActionType.noAction,
    ]) {
      final updated = applier.apply(
        package,
        AiEditAction(
          type: type,
          targetId: 'fraction-highlight',
          value: 'Could this be clearer?',
        ),
      );

      expect(updated.course.toJson(), package.course.toJson());
    }
  });

  test('AiEditActionApplier maps replace and append actions safely', () {
    const applier = AiEditActionApplier();
    final package = buildSampleFractionsPackage();

    final replaced = applier.apply(
      package,
      const AiEditAction(
        type: AiEditActionType.replace,
        targetId: 'fraction-highlight',
        value: 'A fraction names equal parts of one whole.',
        summary: 'Replaced highlight',
      ),
    );
    final replacedTarget = replaced.course.lessons.last.blocks.firstWhere(
      (block) => block.text?.contains('A fraction names equal parts') ?? false,
    );
    final appended = applier.apply(
      replaced,
      AiEditAction(
        type: AiEditActionType.append,
        targetId: replacedTarget.id,
        value: 'Use equal shares when explaining it.',
        summary: 'Added reminder',
      ),
    );

    final target = appended.course.lessons.last.blocks.firstWhere(
      (block) => block.text?.contains('A fraction names equal parts') ?? false,
    );

    expect(target.text, contains('A fraction names equal parts'));
    expect(target.text, contains('Use equal shares'));
  });

  test('AiEditActionApplier leaves invalid targets unchanged', () {
    const applier = AiEditActionApplier();
    final package = buildSampleFractionsPackage();

    final updated = applier.apply(
      package,
      const AiEditAction(
        type: AiEditActionType.moveContentBlock,
        targetId: 'missing-block',
        lessonId: 'lesson-2',
        index: 0,
        summary: 'Invalid move',
      ),
    );

    expect(updated.course.toJson(), package.course.toJson());
  });

  test('Kaiwe AI apply edit action maps into scoped block replacement', () {
    const applier = AiEditActionApplier();
    final package = buildSampleFractionsPackage();
    final action = const KaiweAiEditAction(
      type: KaiweAiEditActionType.applyEdit,
      targetId: 'fraction-highlight',
      targetType: KaiweAiEditTargetType.block,
      replacementText: 'A fraction names equal parts of one whole.',
      summary: 'Rewrote highlight',
    ).toAiEditAction();

    final updated = applier.apply(package, action!);

    expect(
      updated.course.lessons.last.blocks.any(
        (block) => block.text == 'A fraction names equal parts of one whole.',
      ),
      isTrue,
    );
  });

  test('Kaiwe AI inserts new Markdown after the requested block', () {
    const applier = AiEditActionApplier();
    final package = LearnDocument.fromPackage(
      buildSampleFractionsPackage(),
    ).package;
    final lesson = package.course.lessons.last;
    final anchor = lesson.blocks.first;
    const example = 'Divide a ripe mango into four equal quarters.';
    final action = KaiweAiEditAction(
      type: KaiweAiEditActionType.insertAfter,
      targetId: anchor.id,
      lessonId: lesson.id,
      content: example,
    ).toAiEditAction()!;

    final blocks = applier.apply(package, action).course.lessons.last.blocks;
    expect(blocks.first.id, anchor.id);
    expect(blocks[1].text, example);
    expect(
      blocks.skip(2).map((block) => block.id),
      lesson.blocks.skip(1).map((block) => block.id),
    );
  });

  test('Kaiwe AI create quiz action maps into section insert', () {
    const applier = AiEditActionApplier();
    final package = buildSampleFractionsPackage();
    final action = const KaiweAiEditAction(
      type: KaiweAiEditActionType.createQuiz,
      lessonId: 'lesson-2',
      questionText: 'Which sentence best explains a fraction?',
      options: ['Equal parts of a whole', 'Any number', 'A whole class'],
      answer: 'Equal parts of a whole',
      hint: 'Think about sharing.',
      explanation: 'Fractions describe equal parts.',
      summary: 'Created a quiz.',
    ).toAiEditAction();

    final updated = applier.apply(package, action!);

    expect(
      updated.course.lessons.last.blocks.any(
        (block) =>
            block.question?.question ==
            'Which sentence best explains a fraction?',
      ),
      isTrue,
    );
  });
}
