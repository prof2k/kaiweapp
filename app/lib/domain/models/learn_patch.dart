import 'lesson_block.dart';
import 'learn_document_node.dart';

sealed class LearnDocumentPatch {
  const LearnDocumentPatch();
}

final class InsertNodePatch extends LearnDocumentPatch {
  const InsertNodePatch({
    required this.sectionId,
    required this.node,
    this.targetId,
    this.index,
    this.position = LearnPatchPosition.end,
  });

  final String sectionId;
  final LearnNode node;
  final String? targetId;
  final int? index;
  final LearnPatchPosition position;
}

final class ReplaceNodePatch extends LearnDocumentPatch {
  const ReplaceNodePatch({required this.targetId, required this.node});

  final String targetId;
  final LearnNode node;
}

final class MoveNodePatch extends LearnDocumentPatch {
  const MoveNodePatch({
    required this.targetId,
    required this.sectionId,
    this.referenceId,
    this.index,
    this.position = LearnPatchPosition.end,
  });

  final String targetId;
  final String sectionId;
  final String? referenceId;
  final int? index;
  final LearnPatchPosition position;
}

final class DeleteNodePatch extends LearnDocumentPatch {
  const DeleteNodePatch({required this.targetId});

  final String targetId;
}

final class SetNodeTextPatch extends LearnDocumentPatch {
  const SetNodeTextPatch({
    required this.targetId,
    required this.value,
    this.field,
  });

  final String targetId;
  final String value;
  final String? field;
}

final class SetQuizAnswerPatch extends LearnDocumentPatch {
  const SetQuizAnswerPatch({
    required this.quizId,
    required this.optionIndex,
    this.value,
    this.feedback,
    this.correctIndex,
  });

  final String quizId;
  final int optionIndex;
  final String? value;
  final String? feedback;
  final int? correctIndex;
}

final class PopulateSectionPatch extends LearnDocumentPatch {
  const PopulateSectionPatch({required this.sectionId, required this.nodes});

  final String sectionId;
  final List<LearnNode> nodes;
}

enum LearnPatchType {
  updateCourseField,
  updateLessonTitle,
  updateBlockFields,
  insertBlock,
  replaceBlock,
  removeBlock,
  moveBlock,
  updateQuizQuestion,
  updateQuizOption,
  populateLesson,
}

enum LearnPatchPosition { before, after, atIndex, end }

class LearnPatch {
  const LearnPatch({
    required this.type,
    this.targetId,
    this.lessonId,
    this.field,
    this.value,
    this.fields = const {},
    this.block,
    this.blocks = const [],
    this.index,
    this.position = LearnPatchPosition.end,
    this.optionIndex,
    this.referenceId,
  });

  final LearnPatchType type;
  final String? targetId;
  final String? lessonId;
  final String? field;
  final String? value;
  final Map<String, Object?> fields;
  final LessonBlock? block;
  final List<LessonBlock> blocks;
  final int? index;
  final LearnPatchPosition position;
  final int? optionIndex;
  final String? referenceId;

  const LearnPatch.updateCourseField({
    required String field,
    required String value,
  }) : this(type: LearnPatchType.updateCourseField, field: field, value: value);

  const LearnPatch.updateLessonTitle({
    required String lessonId,
    required String value,
  }) : this(
         type: LearnPatchType.updateLessonTitle,
         lessonId: lessonId,
         value: value,
       );

  const LearnPatch.updateBlockFields({
    required String targetId,
    required Map<String, Object?> fields,
  }) : this(
         type: LearnPatchType.updateBlockFields,
         targetId: targetId,
         fields: fields,
       );

  const LearnPatch.insertBlock({
    required String lessonId,
    required LessonBlock block,
    String? targetId,
    int? index,
    LearnPatchPosition position = LearnPatchPosition.end,
  }) : this(
         type: LearnPatchType.insertBlock,
         lessonId: lessonId,
         block: block,
         targetId: targetId,
         index: index,
         position: position,
       );

  const LearnPatch.replaceBlock({
    required String targetId,
    required LessonBlock block,
  }) : this(
         type: LearnPatchType.replaceBlock,
         targetId: targetId,
         block: block,
       );

  const LearnPatch.removeBlock({required String targetId})
    : this(type: LearnPatchType.removeBlock, targetId: targetId);

  const LearnPatch.moveBlock({
    required String targetId,
    required String lessonId,
    String? referenceId,
    int? index,
    LearnPatchPosition position = LearnPatchPosition.end,
  }) : this(
         type: LearnPatchType.moveBlock,
         targetId: targetId,
         lessonId: lessonId,
         index: index,
         referenceId: referenceId,
         position: position,
       );

  const LearnPatch.updateQuizQuestion({
    required String targetId,
    String? value,
    Map<String, Object?> fields = const {},
  }) : this(
         type: LearnPatchType.updateQuizQuestion,
         targetId: targetId,
         value: value,
         fields: fields,
       );

  const LearnPatch.updateQuizOption({
    required String targetId,
    required int optionIndex,
    String? value,
    Map<String, Object?> fields = const {},
  }) : this(
         type: LearnPatchType.updateQuizOption,
         targetId: targetId,
         optionIndex: optionIndex,
         value: value,
         fields: fields,
       );

  const LearnPatch.populateLesson({
    required String lessonId,
    required List<LessonBlock> blocks,
  }) : this(
         type: LearnPatchType.populateLesson,
         lessonId: lessonId,
         blocks: blocks,
       );
}
