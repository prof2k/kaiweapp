import '../models/course_draft.dart';
import '../models/learn_package.dart';
import '../models/learn_patch.dart';
import '../models/lesson_block.dart';
import 'learn_id_normalizer.dart';

class LearnPatchApplier {
  const LearnPatchApplier({
    LearnIdNormalizer idNormalizer = const LearnIdNormalizer(),
  }) : _idNormalizer = idNormalizer;

  final LearnIdNormalizer _idNormalizer;

  LearnPackage apply(
    LearnPackage package,
    LearnPatch patch, {
    bool preserveExistingIds = false,
  }) {
    final next = switch (patch.type) {
      LearnPatchType.updateCourseField => _updateCourseField(package, patch),
      LearnPatchType.updateLessonTitle => _updateLessonTitle(package, patch),
      LearnPatchType.updateBlockFields => _updateBlockFields(package, patch),
      LearnPatchType.insertBlock => _insertBlock(package, patch),
      LearnPatchType.replaceBlock => _replaceBlock(package, patch),
      LearnPatchType.removeBlock => _removeBlock(package, patch),
      LearnPatchType.moveBlock => _moveBlock(package, patch),
      LearnPatchType.updateQuizQuestion => _updateQuizQuestion(package, patch),
      LearnPatchType.updateQuizOption => _updateQuizOption(package, patch),
      LearnPatchType.populateLesson => _populateLesson(package, patch),
    };
    return _idNormalizer.normalize(
      next,
      preserveExistingIds: preserveExistingIds,
    );
  }

  LearnPackage _updateCourseField(LearnPackage package, LearnPatch patch) {
    final value = patch.value ?? '';
    final course = switch (patch.field) {
      'title' => package.course.copyWith(title: value),
      'subject' => package.course.copyWith(subject: value),
      'grade' => package.course.copyWith(grade: value),
      'curriculum' => package.course.copyWith(curriculum: value),
      'language' => package.course.copyWith(language: value),
      'overview' => package.course.copyWith(overview: value),
      'iconId' => package.course.copyWith(iconId: value),
      'iconAssetPath' => package.course.copyWith(iconAssetPath: value),
      'accentColorHex' => package.course.copyWith(accentColorHex: value),
      'darkAccentColorHex' => package.course.copyWith(
        darkAccentColorHex: value,
      ),
      'iconManualOverride' => package.course.copyWith(
        iconManualOverride: value.toLowerCase() == 'true',
      ),
      'objectives' => package.course.copyWith(
        objectives: value
            .split(RegExp(r'\r?\n'))
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .toList(growable: false),
      ),
      _ => package.course,
    };
    return package.copyWith(course: course);
  }

  LearnPackage _updateLessonTitle(LearnPackage package, LearnPatch patch) {
    final lessonId = patch.lessonId;
    if (lessonId == null) return package;
    return _updateLessons(package, (lesson) {
      if (lesson.id != lessonId) return lesson;
      return lesson.copyWith(title: patch.value ?? lesson.title);
    });
  }

  LearnPackage _updateBlockFields(LearnPackage package, LearnPatch patch) {
    final targetId = patch.targetId;
    if (targetId == null) return package;
    return _updateBlocks(package, (block) {
      if (block.id != targetId) return block;
      return _applyBlockFields(block, patch.fields);
    });
  }

  LearnPackage _insertBlock(LearnPackage package, LearnPatch patch) {
    final lessonId = patch.lessonId;
    final incoming = patch.block;
    if (lessonId == null || incoming == null) return package;
    final block = _idNormalizer.assignFreshBlockIds(incoming, package);
    return _updateLessons(package, (lesson) {
      if (lesson.id != lessonId) return lesson;
      final blocks = [...lesson.blocks];
      blocks.insert(_insertIndex(blocks, patch), block);
      return lesson.copyWith(blocks: blocks);
    });
  }

  LearnPackage _replaceBlock(LearnPackage package, LearnPatch patch) {
    final targetId = patch.targetId;
    final incoming = patch.block;
    if (targetId == null || incoming == null) return package;
    final block = _idNormalizer.assignFreshBlockIds(incoming, package);
    return _updateBlocks(package, (existing) {
      if (existing.id != targetId) return existing;
      return block;
    });
  }

  LearnPackage _removeBlock(LearnPackage package, LearnPatch patch) {
    final targetId = patch.targetId;
    if (targetId == null) return package;
    return _updateLessons(package, (lesson) {
      return lesson.copyWith(
        blocks: lesson.blocks.where((block) => block.id != targetId).toList(),
      );
    });
  }

  LearnPackage _moveBlock(LearnPackage package, LearnPatch patch) {
    final targetId = patch.targetId;
    final lessonId = patch.lessonId;
    if (targetId == null || lessonId == null) return package;
    LessonBlock? moving;
    var withoutMoving = package.course.lessons.map((lesson) {
      final blocks = <LessonBlock>[];
      for (final block in lesson.blocks) {
        if (block.id == targetId) {
          moving = block;
        } else {
          blocks.add(block);
        }
      }
      return lesson.copyWith(blocks: blocks);
    }).toList();
    if (moving == null) return package;

    withoutMoving = [
      for (final lesson in withoutMoving)
        if (lesson.id != lessonId)
          lesson
        else
          lesson.copyWith(
            blocks: [...lesson.blocks]
              ..insert(_insertIndex(lesson.blocks, patch), moving!),
          ),
    ];
    return package.copyWith(
      course: package.course.copyWith(lessons: withoutMoving),
    );
  }

  LearnPackage _updateQuizQuestion(LearnPackage package, LearnPatch patch) {
    final targetId = patch.targetId;
    if (targetId == null) return package;
    return _updateBlocks(package, (block) {
      if (block.id != targetId || block.question == null) return block;
      final question = block.question!;
      final incomingOptions = _quizOptions(patch.fields['options']);
      final replacesOptions =
          incomingOptions != null && incomingOptions.length >= 2;
      final options = replacesOptions ? incomingOptions : question.options;
      final optionIds = replacesOptions
          ? _reconciledOptionIds(question, options)
          : question.optionIds;
      final correctIndexes = _correctIndexes(patch.fields, options, question);
      final explanations = _quizExplanations(
        patch.fields,
        question,
        optionIds,
        correctIndexes,
        replacesOptions: replacesOptions,
      );
      final questionText =
          patch.fields['question'] as String? ??
          patch.fields['text'] as String? ??
          patch.value;
      final rawQuestionType =
          patch.fields['questionType'] as String? ??
          patch.fields['type'] as String?;
      return block.copyWith(
        question: question.copyWith(
          question: questionText?.trim().isNotEmpty ?? false
              ? questionText!.trim()
              : question.question,
          questionType: rawQuestionType?.trim().isNotEmpty ?? false
              ? rawQuestionType!.trim()
              : question.questionType,
          options: options,
          optionIds: optionIds,
          correctIndex: correctIndexes.first,
          correctIndexes: correctIndexes,
          hint: patch.fields.containsKey('hint')
              ? patch.fields['hint'] as String? ?? question.hint
              : question.hint,
          explanations: explanations,
        ),
      );
    });
  }

  List<String>? _quizOptions(Object? value) {
    if (value is! List) return null;
    return [
      for (final option in value)
        if (option is String && option.trim().isNotEmpty)
          option.trim()
        else if (option is Map &&
            option['text'] is String &&
            (option['text'] as String).trim().isNotEmpty)
          (option['text'] as String).trim(),
    ];
  }

  List<String> _reconciledOptionIds(
    QuestionBlock question,
    List<String> options,
  ) {
    final optionIds = List<String>.filled(options.length, '');
    final usedOldIndexes = <int>{};

    for (var index = 0; index < options.length; index++) {
      final normalized = options[index].trim().toLowerCase();
      final oldIndex = List<int>.generate(question.options.length, (i) => i)
          .firstWhere(
            (candidate) =>
                !usedOldIndexes.contains(candidate) &&
                question.options[candidate].trim().toLowerCase() == normalized,
            orElse: () => -1,
          );
      if (oldIndex >= 0 && oldIndex < question.optionIds.length) {
        optionIds[index] = question.optionIds[oldIndex];
        usedOldIndexes.add(oldIndex);
      }
    }

    for (var index = 0; index < options.length; index++) {
      if (optionIds[index].isNotEmpty ||
          index >= question.optionIds.length ||
          usedOldIndexes.contains(index)) {
        continue;
      }
      optionIds[index] = question.optionIds[index];
      usedOldIndexes.add(index);
    }
    return optionIds;
  }

  List<int> _correctIndexes(
    Map<String, Object?> fields,
    List<String> options,
    QuestionBlock question,
  ) {
    final explicitIndexes = fields['correctIndexes'];
    final candidates = explicitIndexes is List
        ? [
            for (final value in explicitIndexes)
              if (value is int) value,
          ]
        : <int>[];
    final explicitIndex = fields['correctIndex'];
    if (candidates.isEmpty && explicitIndex is int) {
      candidates.add(explicitIndex);
    }
    if (candidates.isEmpty && fields['answer'] is String) {
      final answer = (fields['answer'] as String).trim().toLowerCase();
      final index = options.indexWhere(
        (option) => option.trim().toLowerCase() == answer,
      );
      if (index >= 0) candidates.add(index);
    }
    if (candidates.isEmpty) {
      candidates.addAll(
        question.correctIndexes.isEmpty
            ? [question.correctIndex]
            : question.correctIndexes,
      );
    }

    final valid = <int>[];
    for (final index in candidates) {
      if (index >= 0 && index < options.length && !valid.contains(index)) {
        valid.add(index);
      }
    }
    return valid.isEmpty ? const [0] : valid;
  }

  Map<int, String> _quizExplanations(
    Map<String, Object?> fields,
    QuestionBlock question,
    List<String> optionIds,
    List<int> correctIndexes, {
    required bool replacesOptions,
  }) {
    final incoming = fields['explanations'];
    final hasIncoming = incoming is Map || incoming is List;
    final explanations = <int, String>{};
    if (incoming is Map) {
      for (final entry in incoming.entries) {
        final index = entry.key is int
            ? entry.key as int
            : int.tryParse(entry.key.toString());
        if (index != null &&
            index >= 0 &&
            index < optionIds.length &&
            entry.value is String &&
            (entry.value as String).trim().isNotEmpty) {
          explanations[index] = (entry.value as String).trim();
        }
      }
    } else if (incoming is List) {
      for (
        var index = 0;
        index < incoming.length && index < optionIds.length;
        index++
      ) {
        final value = incoming[index];
        if (value is String && value.trim().isNotEmpty) {
          explanations[index] = value.trim();
        }
      }
    }

    if (!hasIncoming && fields.containsKey('explanation')) {
      final explanation = fields['explanation'];
      if (explanation is String && explanation.trim().isNotEmpty) {
        for (final index in correctIndexes) {
          explanations[index] = explanation.trim();
        }
      }
      return explanations;
    }
    if (hasIncoming) return explanations;
    if (!replacesOptions) return question.explanations;

    final explanationById = <String, String>{
      for (var index = 0; index < question.optionIds.length; index++)
        if (question.explanations[index]?.isNotEmpty ?? false)
          question.optionIds[index]: question.explanations[index]!,
    };
    return {
      for (var index = 0; index < optionIds.length; index++)
        if (explanationById[optionIds[index]]?.isNotEmpty ?? false)
          index: explanationById[optionIds[index]]!,
    };
  }

  LearnPackage _updateQuizOption(LearnPackage package, LearnPatch patch) {
    final targetId = patch.targetId;
    final optionIndex = patch.optionIndex;
    if (targetId == null || optionIndex == null) return package;
    return _updateBlocks(package, (block) {
      final question = block.question;
      if (block.id != targetId || question == null) return block;
      if (optionIndex < 0 || optionIndex >= question.options.length) {
        return block;
      }
      final options = [...question.options];
      options[optionIndex] = patch.value ?? options[optionIndex];
      final explanations = Map<int, String>.of(question.explanations);
      final feedback = patch.fields['feedback'] as String?;
      if (feedback != null) explanations[optionIndex] = feedback;
      return block.copyWith(
        question: question.copyWith(
          options: options,
          explanations: explanations,
          correctIndex:
              patch.fields['correctIndex'] as int? ?? question.correctIndex,
        ),
      );
    });
  }

  LearnPackage _populateLesson(LearnPackage package, LearnPatch patch) {
    final lessonId = patch.lessonId;
    if (lessonId == null) return package;
    final blocks = _idNormalizer.assignFreshBlockListIds(patch.blocks, package);
    return _updateLessons(package, (lesson) {
      if (lesson.id != lessonId) return lesson;
      return lesson.copyWith(blocks: blocks);
    });
  }

  LessonBlock _applyBlockFields(
    LessonBlock block,
    Map<String, Object?> fields,
  ) {
    final title = fields['title'] as String?;
    final text = fields['text'] as String? ?? fields['content'] as String?;
    final prompt = fields['prompt'] as String?;
    final items = fields['items'];

    return switch (block.type) {
      LessonBlockType.textInput ||
      LessonBlockType.audioResponse ||
      LessonBlockType.imageResponse => block.copyWith(
        prompt: prompt ?? text ?? block.prompt,
      ),
      LessonBlockType.multipleChoice => block.copyWith(
        question: block.question?.copyWith(
          question: fields['question'] as String?,
          hint: fields['hint'] as String?,
        ),
      ),
      LessonBlockType.definitions => block.copyWith(
        title: title ?? block.title,
        text: text ?? block.text,
        items: items is Map<String, String> ? items : block.items,
      ),
      _ => block.copyWith(
        title: title ?? block.title,
        text: text ?? block.text,
      ),
    };
  }

  int _insertIndex(List<LessonBlock> blocks, LearnPatch patch) {
    if (patch.position == LearnPatchPosition.atIndex && patch.index != null) {
      return patch.index!.clamp(0, blocks.length);
    }
    final referenceId = patch.referenceId ?? patch.targetId;
    final referenceIndex = referenceId == null
        ? -1
        : blocks.indexWhere((block) => block.id == referenceId);
    if (referenceIndex == -1) return blocks.length;
    return switch (patch.position) {
      LearnPatchPosition.before => referenceIndex,
      LearnPatchPosition.after => referenceIndex + 1,
      LearnPatchPosition.atIndex =>
        patch.index?.clamp(0, blocks.length) ?? blocks.length,
      LearnPatchPosition.end => blocks.length,
    };
  }

  LearnPackage _updateLessons(
    LearnPackage package,
    LessonDraft Function(LessonDraft lesson) update,
  ) {
    return package.copyWith(
      course: package.course.copyWith(
        lessons: package.course.lessons.map(update).toList(),
      ),
    );
  }

  LearnPackage _updateBlocks(
    LearnPackage package,
    LessonBlock Function(LessonBlock block) update,
  ) {
    return _updateLessons(
      package,
      (lesson) => lesson.copyWith(blocks: lesson.blocks.map(update).toList()),
    );
  }
}
