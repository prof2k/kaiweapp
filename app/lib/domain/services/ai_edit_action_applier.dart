import '../models/ai_edit_action.dart';
import '../models/course_draft.dart';
import '../models/learn_package.dart';
import '../models/learn_patch.dart';
import '../models/lesson_block.dart';
import 'learn_patch_applier.dart';

class AiEditActionApplier {
  const AiEditActionApplier({
    LearnPatchApplier patchApplier = const LearnPatchApplier(),
  }) : _patchApplier = patchApplier;

  final LearnPatchApplier _patchApplier;

  LearnPackage apply(
    LearnPackage package,
    AiEditAction action, {
    bool preserveExistingIds = false,
  }) {
    final patch = _patchFromAction(package, action);
    if (patch == null) return package;
    return _patchApplier.apply(
      package,
      patch,
      preserveExistingIds: preserveExistingIds,
    );
  }

  LearnPatch? _patchFromAction(LearnPackage package, AiEditAction action) {
    return switch (action.type) {
      AiEditActionType.askQuestion ||
      AiEditActionType.suggest ||
      AiEditActionType.noAction => null,
      AiEditActionType.edit => _editPatch(package, action),
      AiEditActionType.replace => _replacePatch(package, action),
      AiEditActionType.insert => _insertBlockPatch(package, action),
      AiEditActionType.append => _appendPatch(package, action),
      AiEditActionType.updateCourseField =>
        action.field == null
            ? null
            : LearnPatch.updateCourseField(
                field: action.field!,
                value: action.value,
              ),
      AiEditActionType.updateObjective => _objectivePatch(package, action),
      AiEditActionType.addObjective => _addObjectivePatch(package, action),
      AiEditActionType.updateLesson =>
        action.lessonId == null || !_hasLesson(package, action.lessonId!)
            ? null
            : LearnPatch.updateLessonTitle(
                lessonId: action.lessonId!,
                value: action.value,
              ),
      AiEditActionType.updateContentBlock =>
        !_hasBlock(package, action.targetId)
            ? null
            : LearnPatch.updateBlockFields(
                targetId: action.targetId,
                fields: {
                  ...action.payload,
                  if (action.value.isNotEmpty) 'text': action.value,
                },
              ),
      AiEditActionType.insertContentBlock => _insertBlockPatch(package, action),
      AiEditActionType.removeContentBlock =>
        !_hasBlock(package, action.targetId)
            ? null
            : LearnPatch.removeBlock(targetId: action.targetId),
      AiEditActionType.moveContentBlock => _moveBlockPatch(package, action),
      AiEditActionType.updateQuizQuestion =>
        !_hasQuizBlock(package, action.targetId)
            ? null
            : LearnPatch.updateQuizQuestion(
                targetId: action.targetId,
                value: action.value.isEmpty ? null : action.value,
                fields: action.payload,
              ),
      AiEditActionType.updateBlockText =>
        !_hasBlock(package, action.targetId)
            ? null
            : LearnPatch.updateBlockFields(
                targetId: action.targetId,
                fields: {'text': action.value},
              ),
      AiEditActionType.updateBlockTitle =>
        !_hasBlock(package, action.targetId)
            ? null
            : LearnPatch.updateBlockFields(
                targetId: action.targetId,
                fields: {'title': action.value},
              ),
    };
  }

  LearnPatch? _editPatch(LearnPackage package, AiEditAction action) {
    if (action.field != null &&
        (action.targetId.isEmpty || action.targetId == package.course.id)) {
      return LearnPatch.updateCourseField(
        field: action.field!,
        value: action.value,
      );
    }
    if (action.lessonId != null &&
        action.field == 'title' &&
        _hasLesson(package, action.lessonId!)) {
      return LearnPatch.updateLessonTitle(
        lessonId: action.lessonId!,
        value: action.value,
      );
    }
    if (_hasBlock(package, action.targetId)) {
      return LearnPatch.updateBlockFields(
        targetId: action.targetId,
        fields: {
          ...action.payload,
          if (action.value.isNotEmpty) action.field ?? 'text': action.value,
        },
      );
    }
    return null;
  }

  LearnPatch? _replacePatch(LearnPackage package, AiEditAction action) {
    if (!_hasBlock(package, action.targetId)) {
      return _editPatch(package, action);
    }
    final block = _blockFromPayload(action.payload);
    if (block != null) {
      return LearnPatch.replaceBlock(targetId: action.targetId, block: block);
    }
    return LearnPatch.updateBlockFields(
      targetId: action.targetId,
      fields: {
        if (action.value.isNotEmpty) action.field ?? 'text': action.value,
        ...action.payload,
      },
    );
  }

  LearnPatch? _appendPatch(LearnPackage package, AiEditAction action) {
    if (_hasBlock(package, action.targetId)) {
      final block = _findBlock(package, action.targetId);
      if (block == null || action.value.trim().isEmpty) return null;
      final field = action.field ?? _defaultTextField(block);
      final current = field == 'prompt' ? block.prompt : block.text;
      return LearnPatch.updateBlockFields(
        targetId: action.targetId,
        fields: {field: _appendText(current, action.value)},
      );
    }
    if (action.lessonId != null && _hasLesson(package, action.lessonId!)) {
      return LearnPatch.insertBlock(
        lessonId: action.lessonId!,
        block: LessonBlock(
          id: 'kaiweAi-append',
          type: LessonBlockType.paragraph,
          text: action.value,
        ),
      );
    }
    return null;
  }

  LessonBlock? _blockFromPayload(Map<String, dynamic> payload) {
    if (payload.isEmpty) return null;
    final type = payload['type'] as String?;
    if (type == null) return null;
    if (type == 'markdown') {
      final markdown = (payload['content'] ?? payload['text']) as String?;
      if (markdown == null || markdown.trim().isEmpty) return null;
      final lesson = LessonDraft.fromJson({
        'id': 'generated',
        'title': 'Generated',
        'content': [
          {...payload, 'content': markdown},
        ],
      });
      if (lesson.blocks.length == 1) return lesson.blocks.single;
      // One insertion has one anchor and one new block. Preserve composite
      // Markdown in a paragraph when it parses into several blocks.
      return LessonBlock(
        id: 'generated-block',
        type: LessonBlockType.paragraph,
        text: markdown,
      );
    }
    if (type == 'quiz' ||
        type == 'textInput' ||
        type == 'audioResponse' ||
        type == 'imageResponse') {
      final lesson = LessonDraft.fromJson({
        'id': 'generated',
        'title': 'Generated',
        'content': [payload],
      });
      return lesson.blocks.isEmpty ? null : lesson.blocks.single;
    }
    return LessonBlock.fromJson(_withFallbackIds(payload));
  }

  LearnPatch? _insertBlockPatch(LearnPackage package, AiEditAction action) {
    final lessonId = action.lessonId;
    if (lessonId == null || !_hasLesson(package, lessonId)) return null;
    final block = _blockFromPayload(action.payload);
    if (block == null) return null;
    return LearnPatch.insertBlock(
      lessonId: lessonId,
      block: block,
      index: action.index,
      targetId: action.referenceId,
      position: _positionFromAction(action),
    );
  }

  LearnPatch? _moveBlockPatch(LearnPackage package, AiEditAction action) {
    final lessonId = action.lessonId;
    if (lessonId == null ||
        !_hasLesson(package, lessonId) ||
        !_hasBlock(package, action.targetId)) {
      return null;
    }
    return LearnPatch.moveBlock(
      targetId: action.targetId,
      lessonId: lessonId,
      referenceId: action.referenceId,
      index: action.index,
      position: _positionFromAction(action),
    );
  }

  bool _hasLesson(LearnPackage package, String lessonId) {
    return package.course.lessons.any((lesson) => lesson.id == lessonId);
  }

  bool _hasBlock(LearnPackage package, String blockId) {
    if (blockId.isEmpty) return false;
    return package.course.lessons.any(
      (lesson) => lesson.blocks.any((block) => block.id == blockId),
    );
  }

  bool _hasQuizBlock(LearnPackage package, String blockId) {
    if (blockId.isEmpty) return false;
    return package.course.lessons.any(
      (lesson) => lesson.blocks.any(
        (block) => block.id == blockId && block.question != null,
      ),
    );
  }

  LessonBlock? _findBlock(LearnPackage package, String blockId) {
    for (final lesson in package.course.lessons) {
      for (final block in lesson.blocks) {
        if (block.id == blockId) return block;
      }
    }
    return null;
  }

  String _defaultTextField(LessonBlock block) {
    return switch (block.type) {
      LessonBlockType.textInput ||
      LessonBlockType.audioResponse ||
      LessonBlockType.imageResponse => 'prompt',
      _ => 'text',
    };
  }

  String _appendText(String? current, String value) {
    final existing = current?.trimRight() ?? '';
    final addition = value.trim();
    if (existing.isEmpty) return addition;
    if (addition.isEmpty) return existing;
    return '$existing\n\n$addition';
  }

  LearnPatchPosition _positionFromAction(AiEditAction action) {
    if (action.index != null) return LearnPatchPosition.atIndex;
    return switch (action.position) {
      'before' => LearnPatchPosition.before,
      'after' => LearnPatchPosition.after,
      'atIndex' => LearnPatchPosition.atIndex,
      _ => LearnPatchPosition.end,
    };
  }

  LearnPatch? _objectivePatch(LearnPackage package, AiEditAction action) {
    final index = action.index ?? int.tryParse(action.targetId);
    if (index == null ||
        index < 0 ||
        index >= package.course.objectives.length) {
      return null;
    }
    final objectives = [...package.course.objectives];
    objectives[index] = action.value;
    return LearnPatch.updateCourseField(
      field: 'objectives',
      value: objectives.join('\n'),
    );
  }

  LearnPatch _addObjectivePatch(LearnPackage package, AiEditAction action) {
    final objectives = [...package.course.objectives, action.value];
    return LearnPatch.updateCourseField(
      field: 'objectives',
      value: objectives.join('\n'),
    );
  }

  Map<String, dynamic> _withFallbackIds(Map<String, dynamic> payload) {
    final copy = Map<String, dynamic>.from(payload);
    copy['id'] = copy['id'] as String? ?? 'generated-block';
    final question = copy['question'];
    if (question is Map<String, dynamic>) {
      final questionCopy = Map<String, dynamic>.from(question);
      questionCopy['id'] =
          questionCopy['id'] as String? ?? 'generated-question';
      copy['question'] = questionCopy;
    }
    return copy;
  }
}
