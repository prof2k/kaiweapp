import '../../domain/models/gemma_edit.dart';
import '../inference/inference_client.dart';

class GemmaEditToolRegistry {
  const GemmaEditToolRegistry();

  List<InferenceTool> get tools {
    return const [
      InferenceTool(
        name: 'reply_to_user',
        description: 'Answer normally without editing anything.',
        parameters: {
          'type': 'object',
          'additionalProperties': false,
          'required': ['message'],
          'properties': {
            'message': {'type': 'string'},
            'uiVariant': {
              'type': 'string',
              'enum': ['info', 'warning', 'suggestion', 'question'],
            },
          },
        },
      ),
      InferenceTool(
        name: 'ask_clarifying_question',
        description: 'Ask the teacher a question before editing.',
        parameters: {
          'type': 'object',
          'additionalProperties': false,
          'required': ['question'],
          'properties': {
            'question': {'type': 'string'},
            'choices': {
              'type': 'array',
              'items': {'type': 'string'},
            },
          },
        },
      ),
      InferenceTool(
        name: 'propose_edit',
        description: 'Propose an edit for teacher approval before applying.',
        parameters: {
          'type': 'object',
          'additionalProperties': false,
          'required': [
            'targetId',
            'targetType',
            'originalText',
            'proposedText',
            'summary',
          ],
          'properties': {
            'targetId': {'type': 'string'},
            'targetType': {'type': 'string', 'enum': _targetTypes},
            'originalText': {'type': 'string'},
            'proposedText': {'type': 'string'},
            'summary': {'type': 'string'},
            'reason': {'type': 'string'},
          },
        },
      ),
      InferenceTool(
        name: 'apply_edit',
        description:
            'Apply a scoped edit to selected content, block, or section.',
        parameters: {
          'type': 'object',
          'additionalProperties': false,
          'required': ['targetId', 'targetType', 'replacementText'],
          'properties': {
            'targetId': {'type': 'string'},
            'targetType': {'type': 'string', 'enum': _targetTypes},
            'replacementText': {'type': 'string'},
            'summary': {'type': 'string'},
          },
        },
      ),
      InferenceTool(
        name: 'insert_after',
        description: 'Insert new content after a selected block or section.',
        parameters: {
          'type': 'object',
          'additionalProperties': false,
          'required': ['targetId', 'content', 'contentType'],
          'properties': {
            'targetId': {'type': 'string'},
            'content': {'type': 'string'},
            'contentType': {'type': 'string', 'enum': _contentTypes},
          },
        },
      ),
      InferenceTool(
        name: 'append_to_section',
        description: 'Append content to the current section.',
        parameters: {
          'type': 'object',
          'additionalProperties': false,
          'required': ['sectionId', 'content', 'contentType'],
          'properties': {
            'sectionId': {'type': 'string'},
            'content': {'type': 'string'},
            'contentType': {'type': 'string', 'enum': _contentTypes},
          },
        },
      ),
      InferenceTool(
        name: 'update_quiz',
        description: 'Update an existing quiz question.',
        parameters: {
          'type': 'object',
          'additionalProperties': false,
          'required': [
            'quizId',
            'question',
            'type',
            'options',
            'answer',
            'hint',
            'explanation',
          ],
          'properties': _quizProperties,
        },
      ),
      InferenceTool(
        name: 'create_quiz',
        description: 'Create a new quiz under the current lesson.',
        parameters: {
          'type': 'object',
          'additionalProperties': false,
          'required': [
            'lessonId',
            'question',
            'type',
            'options',
            'answer',
            'hint',
            'explanation',
          ],
          'properties': {
            'lessonId': {'type': 'string'},
            ..._quizProperties,
          },
        },
      ),
      InferenceTool(
        name: 'no_action',
        description: 'Decide that no edit is needed.',
        parameters: {
          'type': 'object',
          'additionalProperties': false,
          'required': ['message'],
          'properties': {
            'message': {'type': 'string'},
            'reason': {'type': 'string'},
          },
        },
      ),
    ];
  }

  Map<String, Object?> get fallbackSchema {
    return {
      'name': 'kaiwe_gemma_edit_action',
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
                'content': {'type': 'string'},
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

  GemmaEditAction actionFromToolCall(InferenceToolCall call) {
    return actionFromJson({'action': call.name, ...call.arguments});
  }

  GemmaEditAction actionFromJson(Map<String, Object?> json) {
    final rawAction = json['action'] as String? ?? json['type'] as String?;
    final type = _parseActionType(rawAction);
    return GemmaEditAction(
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
      content: _string(json['content']),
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

  static GemmaEditActionType _parseActionType(String? raw) {
    return switch ((raw ?? '').trim()) {
      'reply_to_user' => GemmaEditActionType.replyToUser,
      'ask_clarifying_question' => GemmaEditActionType.askClarifyingQuestion,
      'propose_edit' => GemmaEditActionType.proposeEdit,
      'apply_edit' => GemmaEditActionType.applyEdit,
      'insert_after' => GemmaEditActionType.insertAfter,
      'append_to_section' => GemmaEditActionType.appendToSection,
      'update_quiz' => GemmaEditActionType.updateQuiz,
      'create_quiz' => GemmaEditActionType.createQuiz,
      'no_action' => GemmaEditActionType.noAction,
      _ => GemmaEditActionType.noAction,
    };
  }

  static GemmaEditTargetType _parseTargetType(String? raw) {
    return switch ((raw ?? '').trim()) {
      'selection' => GemmaEditTargetType.selection,
      'section' => GemmaEditTargetType.section,
      'lesson' => GemmaEditTargetType.lesson,
      'quiz' => GemmaEditTargetType.quiz,
      'course' => GemmaEditTargetType.course,
      _ => GemmaEditTargetType.block,
    };
  }

  static GemmaEditContentType _parseContentType(String? raw) {
    return switch ((raw ?? '').trim()) {
      'quiz' => GemmaEditContentType.quiz,
      'note' => GemmaEditContentType.note,
      'highlight' => GemmaEditContentType.highlight,
      'summary' => GemmaEditContentType.summary,
      _ => GemmaEditContentType.markdown,
    };
  }

  static GemmaEditUiVariant _parseUiVariant(String? raw) {
    return switch ((raw ?? '').trim()) {
      'warning' => GemmaEditUiVariant.warning,
      'suggestion' => GemmaEditUiVariant.suggestion,
      'question' => GemmaEditUiVariant.question,
      _ => GemmaEditUiVariant.info,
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
