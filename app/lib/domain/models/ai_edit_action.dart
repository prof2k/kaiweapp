enum AiEditActionType {
  edit,
  replace,
  insert,
  append,
  askQuestion,
  suggest,
  noAction,
  updateCourseField,
  updateObjective,
  addObjective,
  updateLesson,
  updateContentBlock,
  insertContentBlock,
  removeContentBlock,
  moveContentBlock,
  updateQuizQuestion,
  updateBlockText,
  updateBlockTitle,
}

class AiEditAction {
  const AiEditAction({
    required this.type,
    this.targetId = '',
    this.value = '',
    this.summary = 'Updated course content',
    this.field,
    this.lessonId,
    this.index,
    this.referenceId,
    this.position,
    this.payload = const {},
  });

  final AiEditActionType type;
  final String targetId;
  final String value;
  final String summary;
  final String? field;
  final String? lessonId;
  final int? index;
  final String? referenceId;
  final String? position;
  final Map<String, dynamic> payload;

  factory AiEditAction.fromJson(Map<String, dynamic> json) {
    return AiEditAction(
      type: _parseType(json['type'] as String?),
      targetId: json['targetId'] as String? ?? '',
      value: json['value'] as String? ?? '',
      summary: json['summary'] as String? ?? 'Updated course content',
      field: json['field'] as String?,
      lessonId: json['lessonId'] as String?,
      index: json['index'] as int?,
      referenceId: json['referenceId'] as String?,
      position: json['position'] as String?,
      payload: json['payload'] == null
          ? const {}
          : Map<String, dynamic>.from(json['payload'] as Map),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'type': type.name,
      if (targetId.isNotEmpty) 'targetId': targetId,
      if (value.isNotEmpty) 'value': value,
      'summary': summary,
      if (field != null) 'field': field,
      if (lessonId != null) 'lessonId': lessonId,
      if (index != null) 'index': index,
      if (referenceId != null) 'referenceId': referenceId,
      if (position != null) 'position': position,
      if (payload.isNotEmpty) 'payload': payload,
    };
  }

  static AiEditActionType _parseType(String? raw) {
    final normalized = (raw ?? 'noAction').trim();
    for (final value in AiEditActionType.values) {
      if (value.name == normalized) return value;
    }
    return switch (normalized) {
      'ask_question' => AiEditActionType.askQuestion,
      'no_action' => AiEditActionType.noAction,
      'update_course_field' => AiEditActionType.updateCourseField,
      'update_objective' => AiEditActionType.updateObjective,
      'add_objective' => AiEditActionType.addObjective,
      'update_lesson' => AiEditActionType.updateLesson,
      'update_content_block' => AiEditActionType.updateContentBlock,
      'insert_content_block' => AiEditActionType.insertContentBlock,
      'remove_content_block' => AiEditActionType.removeContentBlock,
      'move_content_block' => AiEditActionType.moveContentBlock,
      'update_quiz_question' => AiEditActionType.updateQuizQuestion,
      'update_block_text' => AiEditActionType.updateBlockText,
      'update_block_title' => AiEditActionType.updateBlockTitle,
      _ => AiEditActionType.noAction,
    };
  }
}
