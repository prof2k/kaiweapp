import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/learn_patch.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/domain/services/ai_context_builder.dart';
import 'package:kaiwe/domain/services/learn_bundle_codec.dart';
import 'package:kaiwe/domain/services/learn_document.dart';
import 'package:kaiwe/domain/services/learn_id_normalizer.dart';
import 'package:kaiwe/domain/services/learn_patch_applier.dart';
import 'package:kaiwe/domain/services/learn_validator.dart';

void main() {
  group('LearnDocument', () {
    test('normalizes duplicate block, question, and option ids', () {
      final package = buildSampleFractionsPackage();
      final duplicateBlock = package.course.lessons.last.blocks.first.copyWith(
        id: 'fraction-story',
      );
      final duplicateQuestion = const QuestionBlock(
        id: 'fraction-story',
        question: 'Pick one',
        options: ['A', 'B'],
        optionIds: ['fraction-story', 'fraction-story'],
        correctIndex: 0,
        hint: 'Try again',
      );
      final course = package.course.copyWith(
        lessons: [
          package.course.lessons.last.copyWith(
            blocks: [
              duplicateBlock,
              LessonBlock(
                id: 'fraction-story',
                type: LessonBlockType.multipleChoice,
                question: duplicateQuestion,
              ),
            ],
          ),
        ],
      );

      final document = LearnDocument.fromPackage(
        package.copyWith(course: course),
      );
      final ids = <String>{};
      for (final lesson in document.package.course.lessons) {
        expect(ids.add(lesson.id), isTrue);
        for (final block in lesson.blocks) {
          expect(ids.add(block.id), isTrue);
          if (block.question != null) {
            expect(ids.add(block.question!.id), isTrue);
            for (final optionId in block.question!.optionIds) {
              expect(ids.add(optionId), isTrue);
            }
          }
        }
      }
    });

    test('document move patch preserves non-target nodes', () {
      final document = LearnDocument.fromPackage(buildSampleFractionsPackage());
      final section = document.sections.last;
      final originalIds = [for (final node in section.nodes) node.id];
      final targetId = originalIds.last;
      final referenceId = originalIds.first;

      final moved = document.applyPatch(
        MoveNodePatch(
          targetId: targetId,
          sectionId: section.id,
          referenceId: referenceId,
          position: LearnPatchPosition.before,
        ),
      );

      final movedSection = moved.sections.firstWhere(
        (item) => item.id == section.id,
      );
      final movedIds = [for (final node in movedSection.nodes) node.id];

      expect(movedIds, hasLength(originalIds.length));
      expect(movedIds.toSet(), originalIds.toSet());
      expect(movedIds.first, targetId);
      expect(movedIds[1], referenceId);
      expect(
        moved.toLearnPackage().course.lessons.last.blocks,
        hasLength(originalIds.length),
      );
    });

    test('applies insert, move, replace, and remove block patches', () {
      final package = buildSampleFractionsPackage();
      const applier = LearnPatchApplier();
      final lessonId = package.course.lessons.last.id;

      final inserted = applier.apply(
        package,
        LearnPatch.insertBlock(
          lessonId: lessonId,
          targetId: 'fraction-story',
          position: LearnPatchPosition.after,
          block: const LessonBlock(
            id: 'kaiweAi-made-this-id',
            type: LessonBlockType.paragraph,
            text: 'Inserted by patch',
          ),
        ),
      );

      final lessonAfterInsert = inserted.course.lessons.last;
      final insertedBlock = lessonAfterInsert.blocks.firstWhere(
        (block) => block.text == 'Inserted by patch',
      );
      expect(insertedBlock.id, isNot('kaiweAi-made-this-id'));
      final normalizedLessonId = inserted.course.lessons.last.id;
      final normalizedFirstBlockId = inserted.course.lessons.last.blocks
          .firstWhere(
            (block) =>
                block.title == package.course.lessons.last.blocks.first.title,
          )
          .id;

      final moved = applier.apply(
        inserted,
        LearnPatch.moveBlock(
          targetId: insertedBlock.id,
          lessonId: normalizedLessonId,
          referenceId: normalizedFirstBlockId,
          position: LearnPatchPosition.before,
        ),
      );
      expect(moved.course.lessons.last.blocks.first.text, 'Inserted by patch');

      final replaced = applier.apply(
        moved,
        LearnPatch.replaceBlock(
          targetId: moved.course.lessons.last.blocks.first.id,
          block: const LessonBlock(
            id: 'temporary-id',
            type: LessonBlockType.heading2,
            title: 'Replacement Heading',
            text: 'Replacement Heading',
          ),
        ),
      );
      expect(
        replaced.course.lessons.last.blocks.first.title,
        'Replacement Heading',
      );

      final removed = applier.apply(
        replaced,
        LearnPatch.removeBlock(
          targetId: replaced.course.lessons.last.blocks.first.id,
        ),
      );
      expect(
        removed.course.lessons.last.blocks.first.id,
        normalizedFirstBlockId,
      );
    });

    test('updates quiz question and stable option id by patch', () {
      final package = buildSampleFractionsPackage();
      final updated = const LearnPatchApplier().apply(
        package,
        const LearnPatch.updateQuizOption(
          targetId: 'question-fraction-meaning',
          optionIndex: 1,
          value: 'A single equal part of a whole',
          fields: {'feedback': 'This is the common mistake.'},
        ),
      );

      final quiz = updated.course.lessons.last.blocks.firstWhere(
        (block) => block.question?.question == 'What is a fraction?',
      );
      expect(quiz.question!.options[1], 'A single equal part of a whole');
      expect(
        quiz.question!.optionIds[1],
        matches(RegExp(r'^o-[A-Za-z0-9]{2,}$')),
      );
      expect(quiz.question!.explanations[1], 'This is the common mistake.');
    });

    test(
      'normalizes Notion editor quiz question id collision before export',
      () {
        final package = buildSampleFractionsPackage();
        final lessonIndex = package.course.lessons.indexWhere(
          (lesson) => lesson.blocks.any(
            (block) => block.type == LessonBlockType.multipleChoice,
          ),
        );
        final lesson = package.course.lessons[lessonIndex];
        final blockIndex = lesson.blocks.indexWhere(
          (block) => block.type == LessonBlockType.multipleChoice,
        );
        final quiz = lesson.blocks[blockIndex];
        final editorSavedQuiz = quiz.copyWith(
          question: quiz.question!.copyWith(id: quiz.id, optionIds: const []),
        );
        final editorSavedPackage = package.copyWith(
          course: package.course.copyWith(
            lessons: [
              for (var i = 0; i < package.course.lessons.length; i++)
                if (i == lessonIndex)
                  lesson.copyWith(
                    blocks: [
                      for (var j = 0; j < lesson.blocks.length; j++)
                        if (j == blockIndex)
                          editorSavedQuiz
                        else
                          lesson.blocks[j],
                    ],
                  )
                else
                  package.course.lessons[i],
            ],
          ),
        );

        final normalized = LearnDocument.fromPackage(
          editorSavedPackage,
        ).package;
        final normalizedQuiz = normalized.course.lessons[lessonIndex].blocks
            .firstWhere(
              (block) => block.type == LessonBlockType.multipleChoice,
            );

        expect(normalizedQuiz.question!.id, isNot('core-concepts-quiz'));
        expect(normalizedQuiz.question!.optionIds, hasLength(3));
        expect(
          const LearnValidator()
              .validate(normalized, level: LearnValidationLevel.export)
              .isValid,
          isTrue,
        );
        expect(
          () => const LearnBundleCodec().encode(editorSavedPackage),
          returnsNormally,
        );
      },
    );

    test('copy assigns fresh recursive ids while move preserves ids', () {
      final package = buildSampleFractionsPackage();
      const applier = LearnPatchApplier();
      final lessonId = package.course.lessons.last.id;
      final quiz = package.course.lessons.last.blocks.firstWhere(
        (block) => block.type == LessonBlockType.multipleChoice,
      );

      final copied = applier.apply(
        package,
        LearnPatch.insertBlock(
          lessonId: lessonId,
          targetId: quiz.id,
          position: LearnPatchPosition.after,
          block: quiz,
        ),
      );
      final normalizedLessonId = copied.course.lessons.last.id;
      final copiedQuiz = copied.course.lessons.last.blocks.firstWhere(
        (block) =>
            block.id != quiz.id &&
            block.question?.question == quiz.question!.question,
      );
      expect(copiedQuiz.id, isNot(quiz.id));
      expect(copiedQuiz.question!.id, isNot(quiz.question!.id));
      expect(
        copiedQuiz.question!.optionIds.toSet().intersection(
          quiz.question!.optionIds.toSet(),
        ),
        isEmpty,
      );

      final moved = applier.apply(
        copied,
        LearnPatch.moveBlock(
          targetId: copiedQuiz.id,
          lessonId: normalizedLessonId,
          referenceId: copied.course.lessons.last.blocks
              .firstWhere(
                (block) =>
                    block.question?.question == quiz.question!.question &&
                    block.id != copiedQuiz.id,
              )
              .id,
          position: LearnPatchPosition.before,
        ),
      );
      final movedQuiz = moved.course.lessons.last.blocks.firstWhere(
        (block) => block.id == copiedQuiz.id,
      );
      expect(movedQuiz.id, copiedQuiz.id);
      expect(movedQuiz.question!.id, copiedQuiz.question!.id);
    });

    test('allocator grows token length before exceeding one third load', () {
      final issued = {
        for (
          var index = 0;
          index <
              LearnIdAllocator.alphabet.length *
                  LearnIdAllocator.alphabet.length ~/
                  3;
          index++
        )
          'p-${_tokenFor(index, 2)}',
      };
      final allocator = LearnIdAllocator.seededFrom(
        buildSampleFractionsPackage().copyWith(
          course: buildSampleFractionsPackage().course.copyWith(
            lessons: [
              LessonDraft(
                id: 'lesson-load',
                title: 'Load',
                blocks: [
                  for (final id in issued)
                    LessonBlock(
                      id: id,
                      type: LessonBlockType.paragraph,
                      text: 'Reserved',
                    ),
                ],
              ),
            ],
          ),
        ),
      );

      expect(allocator.tokenLengthFor(LearnIdAllocator.paragraphPrefix), 3);
      expect(
        allocator.next(LearnIdAllocator.paragraphPrefix),
        matches(r'^p-.{3}$'),
      );
    });

    test('validates draft permissively and export strictly', () {
      final package = buildSampleFractionsPackage();
      final invalidQuiz = package.copyWith(
        course: package.course.copyWith(
          lessons: [
            LessonDraft(
              id: 'lesson-bad',
              title: 'Bad lesson',
              blocks: const [
                LessonBlock(
                  id: 'quiz-bad',
                  type: LessonBlockType.multipleChoice,
                  question: QuestionBlock(
                    id: 'question-bad',
                    question: 'Bad?',
                    options: ['Only one'],
                    correctIndex: 4,
                    hint: '',
                  ),
                ),
              ],
            ),
          ],
        ),
      );

      const validator = LearnValidator();
      expect(validator.validate(invalidQuiz).isValid, isTrue);
      expect(
        validator
            .validate(invalidQuiz, level: LearnValidationLevel.export)
            .isValid,
        isFalse,
      );
      expect(
        () => const LearnBundleCodec().encode(invalidQuiz),
        throwsA(isA<LearnBundleException>()),
      );
    });

    test('export rejects dangling and unsafe source asset references', () {
      final package = buildSampleFractionsPackage();
      final dangling = package.copyWith(
        course: package.course.copyWith(
          sourceMaterials: const [
            SourceMaterial(
              id: 'source-dangling',
              kind: SourceMaterialKind.image,
              name: 'Missing image',
              assetPath: 'assets/sources/missing.png',
            ),
            SourceMaterial(
              id: 'source-unsafe',
              kind: SourceMaterialKind.file,
              name: 'Unsafe file',
              assetPath: '../outside.pdf',
            ),
          ],
        ),
      );

      final result = const LearnValidator().validate(
        dangling,
        level: LearnValidationLevel.export,
      );

      expect(
        result.issues.map((issue) => issue.message),
        contains(
          'Source material references an undeclared asset: assets/sources/missing.png.',
        ),
      );
      expect(
        result.issues.map((issue) => issue.message),
        contains(
          'Source material asset path is unsafe or outside assets/: ../outside.pdf.',
        ),
      );
    });

    test('builds compact AI context with ids and allowed patch actions', () {
      final context = const AiContextBuilder().buildStudioContext(
        buildSampleFractionsPackage(),
        activeLessonId: 'lesson-fraction-meaning',
        activeBlockId: 'fraction-story',
      );

      expect(context, contains('editableTargets'));
      expect(
        RegExp(r'"id": "[a-z]-[A-Za-z0-9]{2,}"').hasMatch(context),
        isTrue,
      );
      expect(context, contains('allowedPatchActions'));
      expect(context, contains('insertContentBlock'));
    });
  });
}

String _tokenFor(int value, int length) {
  final chars = List.filled(length, LearnIdAllocator.alphabet[0]);
  var remaining = value;
  for (var i = length - 1; i >= 0; i--) {
    chars[i] =
        LearnIdAllocator.alphabet[remaining % LearnIdAllocator.alphabet.length];
    remaining = remaining ~/ LearnIdAllocator.alphabet.length;
  }
  return chars.join();
}
