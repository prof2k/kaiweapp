import 'ai_edit_action.dart';
import 'lesson_block.dart';

enum GemmaEditTargetKind { course, lesson, block, selection }

class GemmaEditTarget {
  const GemmaEditTarget({
    required this.kind,
    required this.label,
    this.lessonId,
    this.blockId,
    this.selectedText,
    this.selectionStart,
    this.selectionEnd,
    this.context,
    this.markdown,
    this.markdownBlocks = const [],
  });

  final GemmaEditTargetKind kind;
  final String label;
  final String? lessonId;
  final String? blockId;
  final String? selectedText;
  final int? selectionStart;
  final int? selectionEnd;
  final String? context;
  final String? markdown;
  final List<GemmaMarkdownBlockContext> markdownBlocks;

  Map<String, Object?> toJson() {
    return {
      'kind': kind.name,
      'label': label,
      if (lessonId != null) 'lessonId': lessonId,
      if (blockId != null) 'blockId': blockId,
      if (selectedText != null) 'selectedText': selectedText,
      if (selectionStart != null) 'selectionStart': selectionStart,
      if (selectionEnd != null) 'selectionEnd': selectionEnd,
      if (context != null) 'context': context,
      if (markdown != null) 'markdown': markdown,
      if (markdownBlocks.isNotEmpty)
        'markdownBlocks': [for (final block in markdownBlocks) block.toJson()],
    };
  }
}

class GemmaMarkdownBlockContext {
  const GemmaMarkdownBlockContext({
    required this.id,
    required this.type,
    required this.start,
    required this.end,
    required this.text,
  });

  final String id;
  final String type;
  final int start;
  final int end;
  final String text;

  Map<String, Object?> toJson() {
    return {'id': id, 'type': type, 'start': start, 'end': end, 'text': text};
  }
}

class GemmaEditMessage {
  const GemmaEditMessage({
    required this.role,
    required this.text,
    required this.timestamp,
    this.audioPath,
    this.editActions = const [],
  });

  final String role;
  final String text;
  final DateTime timestamp;
  final String? audioPath;
  final List<GemmaEditAction> editActions;
}

class GemmaEditResponse {
  const GemmaEditResponse({
    required this.message,
    this.summary,
    this.actions = const [],
    this.editActions = const [],
  });

  final String message;
  final String? summary;
  final List<AiEditAction> actions;
  final List<GemmaEditAction> editActions;

  bool get hasActions => actions.isNotEmpty || editActions.isNotEmpty;
}

enum GemmaEditActionType {
  replyToUser,
  askClarifyingQuestion,
  proposeEdit,
  applyEdit,
  insertAfter,
  appendToSection,
  updateQuiz,
  createQuiz,
  noAction,
}

enum GemmaEditTargetType { selection, block, section, lesson, quiz, course }

enum GemmaEditContentType { markdown, quiz, note, highlight, summary }

enum GemmaEditUiVariant { info, warning, suggestion, question }

class GemmaEditAction {
  const GemmaEditAction({
    required this.type,
    this.message = '',
    this.uiVariant = GemmaEditUiVariant.info,
    this.question = '',
    this.choices = const [],
    this.targetId = '',
    this.targetType = GemmaEditTargetType.block,
    this.originalText = '',
    this.proposedText = '',
    this.replacementText = '',
    this.content = '',
    this.contentType = GemmaEditContentType.markdown,
    this.sectionId = '',
    this.lessonId = '',
    this.quizId = '',
    this.questionText = '',
    this.quizType = 'multiple_choice',
    this.options = const [],
    this.answer = '',
    this.hint = '',
    this.explanation = '',
    this.summary = '',
    this.reason = '',
    this.safeError,
  });

  final GemmaEditActionType type;
  final String message;
  final GemmaEditUiVariant uiVariant;
  final String question;
  final List<String> choices;
  final String targetId;
  final GemmaEditTargetType targetType;
  final String originalText;
  final String proposedText;
  final String replacementText;
  final String content;
  final GemmaEditContentType contentType;
  final String sectionId;
  final String lessonId;
  final String quizId;
  final String questionText;
  final String quizType;
  final List<String> options;
  final String answer;
  final String hint;
  final String explanation;
  final String summary;
  final String reason;
  final String? safeError;

  bool get isMutating {
    return switch (type) {
      GemmaEditActionType.applyEdit ||
      GemmaEditActionType.insertAfter ||
      GemmaEditActionType.appendToSection ||
      GemmaEditActionType.updateQuiz ||
      GemmaEditActionType.createQuiz => true,
      _ => false,
    };
  }

  bool get canApplyProposal =>
      type == GemmaEditActionType.proposeEdit && proposedText.trim().isNotEmpty;

  String get displayText {
    final value = switch (type) {
      GemmaEditActionType.replyToUser => message,
      GemmaEditActionType.askClarifyingQuestion => question,
      GemmaEditActionType.proposeEdit =>
        summary.isNotEmpty ? summary : 'Gemma proposed an edit.',
      GemmaEditActionType.applyEdit =>
        summary.isNotEmpty ? summary : 'Applied edit.',
      GemmaEditActionType.insertAfter =>
        summary.isNotEmpty ? summary : 'Inserted new content.',
      GemmaEditActionType.appendToSection =>
        summary.isNotEmpty ? summary : 'Added content to this section.',
      GemmaEditActionType.updateQuiz =>
        summary.isNotEmpty ? summary : 'Updated quiz content.',
      GemmaEditActionType.createQuiz =>
        summary.isNotEmpty ? summary : 'Created a quiz.',
      GemmaEditActionType.noAction => message,
    };
    return value.trim().isEmpty ? 'Gemma responded.' : value.trim();
  }

  AiEditAction? toAiEditAction({String? fallbackLessonId}) {
    final lesson = lessonId.trim().isNotEmpty ? lessonId : fallbackLessonId;
    return switch (type) {
      GemmaEditActionType.applyEdit => _applyAiAction(),
      GemmaEditActionType.proposeEdit => _proposalAiAction(),
      GemmaEditActionType.insertAfter => _insertAiAction(lesson),
      GemmaEditActionType.appendToSection => _appendAiAction(),
      GemmaEditActionType.updateQuiz => _updateQuizAiAction(),
      GemmaEditActionType.createQuiz => _createQuizAiAction(lesson),
      _ => null,
    };
  }

  AiEditAction _applyAiAction() {
    final replacement = replacementText.trim();
    return AiEditAction(
      type: AiEditActionType.replace,
      targetId: targetId,
      value: replacement,
      summary: _safeSummary('Applied edit.'),
    );
  }

  AiEditAction _proposalAiAction() {
    final replacement = proposedText.trim();
    return AiEditAction(
      type: AiEditActionType.replace,
      targetId: targetId,
      value: replacement,
      summary: _safeSummary('Applied proposed edit.'),
    );
  }

  AiEditAction? _insertAiAction(String? lesson) {
    if (lesson == null || lesson.trim().isEmpty) return null;
    return AiEditAction(
      type: AiEditActionType.insertContentBlock,
      targetId: targetId,
      lessonId: lesson,
      referenceId: targetId.trim().isEmpty ? null : targetId,
      position: targetId.trim().isEmpty ? 'end' : 'after',
      summary: _safeSummary('Inserted content.'),
      payload: _contentPayload(content),
    );
  }

  AiEditAction _appendAiAction() {
    return AiEditAction(
      type: AiEditActionType.append,
      lessonId: sectionId.trim().isNotEmpty ? sectionId : null,
      value: content.trim(),
      summary: _safeSummary('Added content.'),
    );
  }

  AiEditAction _updateQuizAiAction() {
    return AiEditAction(
      type: AiEditActionType.updateQuizQuestion,
      targetId: quizId.trim().isNotEmpty ? quizId : targetId,
      summary: _safeSummary('Updated quiz.'),
      payload: _quizFields(),
    );
  }

  AiEditAction? _createQuizAiAction(String? lesson) {
    final targetLesson = lessonId.trim().isNotEmpty ? lessonId : lesson;
    if (targetLesson == null || targetLesson.trim().isEmpty) return null;
    return AiEditAction(
      type: AiEditActionType.insertContentBlock,
      lessonId: targetLesson,
      summary: _safeSummary('Created quiz.'),
      payload: {
        'type': 'multipleChoice',
        'question': {
          'id': 'gemma-created-question',
          ..._quizFields(),
          'correctIndex': _correctIndex(),
        },
      },
    );
  }

  Map<String, dynamic> _contentPayload(String rawContent) {
    final text = rawContent.trim();
    return switch (contentType) {
      GemmaEditContentType.quiz => {
        'type': 'multipleChoice',
        'question': {
          'id': 'gemma-created-question',
          ..._quizFields(),
          'correctIndex': _correctIndex(),
        },
      },
      GemmaEditContentType.highlight => {'type': 'highlight', 'text': text},
      GemmaEditContentType.note ||
      GemmaEditContentType.summary ||
      GemmaEditContentType.markdown => {'type': 'markdown', 'text': text},
    };
  }

  Map<String, dynamic> _quizFields() {
    final correctIndexes = _correctIndexes();
    final correctIndex = correctIndexes.first;
    final explanationText = explanation.trim();
    return {
      'question': questionText.trim(),
      'questionType': _questionType(),
      'options': options,
      'correctIndex': correctIndex,
      'correctIndexes': correctIndexes,
      'hint': hint.trim(),
      if (explanationText.isNotEmpty) ...{
        'explanation': explanationText,
        'explanations': {
          for (final index in correctIndexes) '$index': explanationText,
        },
      },
    };
  }

  String _questionType() {
    return switch (quizType) {
      'short_answer' => 'shortAnswer',
      'true_false' => 'trueFalse',
      'fill_blank' => 'fillBlank',
      'multiple_choice' => 'multipleChoice',
      _ => quizType,
    };
  }

  int _correctIndex() {
    return _correctIndexes().first;
  }

  List<int> _correctIndexes() {
    final normalizedAnswer = answer.trim().toLowerCase();
    final exactIndex = options.indexWhere(
      (option) => option.trim().toLowerCase() == normalizedAnswer,
    );
    if (exactIndex >= 0) return [exactIndex];

    final answerParts = normalizedAnswer
        .split(RegExp(r'[\n,;|]+'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toSet();
    final indexes = <int>[
      for (var index = 0; index < options.length; index++)
        if (answerParts.contains(options[index].trim().toLowerCase())) index,
    ];
    return indexes.isEmpty ? const [0] : indexes;
  }

  String _safeSummary(String fallback) {
    return summary.trim().isEmpty ? fallback : summary.trim();
  }
}

class GemmaContextualEditResult {
  const GemmaContextualEditResult({
    required this.response,
    required this.updatedMarkdown,
    required this.appliedSelectionEdit,
  });

  final GemmaEditResponse response;
  final String? updatedMarkdown;
  final bool appliedSelectionEdit;
}

LessonBlock? blockFromGemmaPayload(Map<String, dynamic> payload) {
  if (payload.isEmpty) return null;
  final type = payload['type'] as String?;
  if (type == null) return null;
  return LessonBlock.fromJson({
    'id': payload['id'] as String? ?? 'generated-block',
    ...payload,
  });
}
