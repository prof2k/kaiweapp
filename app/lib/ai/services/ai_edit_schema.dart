import '../../domain/models/ai_edit.dart';

class AiEditSchema {
  const AiEditSchema();

  Map<String, Object?> get fallbackSchema {
    return {
      'name': 'kaiwe_ai_edit_action',
      'strict': true,
      'schema': {
        'type': 'object',
        'additionalProperties': false,
        'required': ['message', 'summary', 'actions'],
        'properties': {
          'message': {'type': 'string'},
          'summary': {'type': 'string'},
          'actions': {
            'type': 'array',
            'items': {
              'type': 'object',
              'additionalProperties': false,
              'required': ['action'],
              'properties': {
                'action': {
                  'type': 'string',
                  'enum': [
                    'reply_to_user',
                    'ask_clarifying_question',
                    'propose_edit',
                    'apply_edit',
                    'insert_after',
                    'append_to_section',
                    'update_quiz',
                    'create_quiz',
                    'remove_block',
                    'no_action',
                  ],
                },
                'message': {'type': 'string'},
                'uiVariant': {
                  'type': 'string',
                  'enum': ['info', 'warning', 'suggestion', 'question'],
                },
                'question': {'type': 'string'},
                'choices': {
                  'type': 'array',
                  'items': {'type': 'string'},
                },
                'targetId': {'type': 'string'},
                'targetType': {'type': 'string', 'enum': _targetTypes},
                'originalText': {'type': 'string'},
                'proposedText': {'type': 'string'},
                'replacementText': {'type': 'string'},
                'content': {
                  'type': 'string',
                  'description':
                      'New content for insert_after or append_to_section.',
                },
                'contentType': {'type': 'string', 'enum': _contentTypes},
                'sectionId': {'type': 'string'},
                'lessonId': {'type': 'string'},
                'quizId': {'type': 'string'},
                'typeValue': {
                  'type': 'string',
                  'enum': [
                    'multiple_choice',
                    'short_answer',
                    'true_false',
                    'fill_blank',
                  ],
                },
                ..._quizProperties,
                'summary': {'type': 'string'},
                'reason': {'type': 'string'},
              },
            },
          },
        },
      },
    };
  }

  KaiweAiEditAction actionFromJson(Map<String, Object?> json) {
    final rawAction = json['action'] as String? ?? json['type'] as String?;
    final type = _parseActionType(rawAction);
    return KaiweAiEditAction(
      type: type,
      message: _string(json['message']),
      uiVariant: _parseUiVariant(json['uiVariant'] as String?),
      question: _string(json['question']),
      choices: _stringList(json['choices']),
      targetId: _string(json['targetId']),
      targetType: _parseTargetType(json['targetType'] as String?),
      originalText: _string(json['originalText']),
      proposedText: _string(json['proposedText']),
      replacementText: _string(json['replacementText']),
      content: switch (type) {
        KaiweAiEditActionType.insertAfter ||
        KaiweAiEditActionType.appendToSection => [
          json['content'],
          json['replacementText'],
          json['proposedText'],
        ].map(_string).firstWhere((text) => text.isNotEmpty, orElse: () => ''),
        _ => _string(json['content']),
      },
      contentType: _parseContentType(json['contentType'] as String?),
      sectionId: _string(json['sectionId']),
      lessonId: _string(json['lessonId']),
      quizId: _string(json['quizId']),
      questionText: _string(json['question']),
      quizType: _quizType(json, rawAction),
      options: _stringList(json['options']),
      answer: _string(json['answer']),
      hint: _string(json['hint']),
      explanation: _string(json['explanation']),
      summary: _string(json['summary']),
      reason: _string(json['reason']),
    );
  }

  static const _targetTypes = [
    'selection',
    'block',
    'section',
    'lesson',
    'quiz',
  ];

  static const _contentTypes = [
    'markdown',
    'quiz',
    'note',
    'highlight',
    'summary',
  ];

  static const _quizProperties = {
    'quizId': {'type': 'string'},
    'question': {'type': 'string'},
    'type': {
      'type': 'string',
      'enum': ['multiple_choice', 'short_answer', 'true_false', 'fill_blank'],
    },
    'options': {
      'type': 'array',
      'items': {'type': 'string'},
    },
    'answer': {'type': 'string'},
    'hint': {'type': 'string'},
    'explanation': {'type': 'string'},
  };

  static KaiweAiEditActionType _parseActionType(String? raw) {
    return switch ((raw ?? '').trim()) {
      'reply_to_user' => KaiweAiEditActionType.replyToUser,
      'ask_clarifying_question' => KaiweAiEditActionType.askClarifyingQuestion,
      'propose_edit' => KaiweAiEditActionType.proposeEdit,
      'apply_edit' => KaiweAiEditActionType.applyEdit,
      'insert_after' => KaiweAiEditActionType.insertAfter,
      'append_to_section' => KaiweAiEditActionType.appendToSection,
      'update_quiz' => KaiweAiEditActionType.updateQuiz,
      'create_quiz' => KaiweAiEditActionType.createQuiz,
      'remove_block' => KaiweAiEditActionType.removeBlock,
      'no_action' => KaiweAiEditActionType.noAction,
      _ => KaiweAiEditActionType.noAction,
    };
  }

  static KaiweAiEditTargetType _parseTargetType(String? raw) {
    return switch ((raw ?? '').trim()) {
      'selection' => KaiweAiEditTargetType.selection,
      'section' => KaiweAiEditTargetType.section,
      'lesson' => KaiweAiEditTargetType.lesson,
      'quiz' => KaiweAiEditTargetType.quiz,
      'course' => KaiweAiEditTargetType.course,
      _ => KaiweAiEditTargetType.block,
    };
  }

  static KaiweAiEditContentType _parseContentType(String? raw) {
    return switch ((raw ?? '').trim()) {
      'quiz' => KaiweAiEditContentType.quiz,
      'note' => KaiweAiEditContentType.note,
      'highlight' => KaiweAiEditContentType.highlight,
      'summary' => KaiweAiEditContentType.summary,
      _ => KaiweAiEditContentType.markdown,
    };
  }

  static KaiweAiEditUiVariant _parseUiVariant(String? raw) {
    return switch ((raw ?? '').trim()) {
      'warning' => KaiweAiEditUiVariant.warning,
      'suggestion' => KaiweAiEditUiVariant.suggestion,
      'question' => KaiweAiEditUiVariant.question,
      _ => KaiweAiEditUiVariant.info,
    };
  }

  static String _string(Object? value) => value is String ? value.trim() : '';

  static String _quizType(Map<String, Object?> json, String? rawAction) {
    final explicit = _string(json['quizType']);
    if (explicit.isNotEmpty) return explicit;
    final fallback = _string(json['typeValue']);
    if (fallback.isNotEmpty) return fallback;
    final rawType = _string(json['type']);
    if (rawType.isEmpty || rawType == rawAction) return 'multiple_choice';
    return rawType;
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
  }
}
