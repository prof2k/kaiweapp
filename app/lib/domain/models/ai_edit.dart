import '../../ai/inference/inference_client.dart';
import 'ai_edit_action.dart';
import 'lesson_block.dart';

enum KaiweAiEditTargetKind { course, lesson, block, selection }

class KaiweAiEditTarget {
  const KaiweAiEditTarget({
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
    this.allowedBlockIds,
  });

  final KaiweAiEditTargetKind kind;
  final String label;
  final String? lessonId;
  final String? blockId;
  final String? selectedText;
  final int? selectionStart;
  final int? selectionEnd;
  final String? context;
  final String? markdown;
  final List<KaiweAiMarkdownBlockContext> markdownBlocks;
  final List<String>? allowedBlockIds;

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
      if (allowedBlockIds != null) 'allowedBlockIds': allowedBlockIds,
      if (markdownBlocks.isNotEmpty)
        'markdownBlocks': [for (final block in markdownBlocks) block.toJson()],
    };
  }
}

class KaiweAiMarkdownBlockContext {
  const KaiweAiMarkdownBlockContext({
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

class KaiweAiEditTurn {
  const KaiweAiEditTurn(this.role, this.text);

  final String role;
  final String text;
}

class KaiweAiEditResponse {
  const KaiweAiEditResponse({
    required this.message,
    this.summary,
    this.actions = const [],
    this.route,
    this.editActions = const [],
  });

  final String message;
  final String? summary;
  final List<AiEditAction> actions;
  final InferenceRoute? route;
  final List<KaiweAiEditAction> editActions;

  bool get hasActions => actions.isNotEmpty || editActions.isNotEmpty;
}

enum KaiweAiEditActionType {
  replyToUser,
  askClarifyingQuestion,
  proposeEdit,
  applyEdit,
  insertAfter,
  appendToSection,
  updateQuiz,
  createQuiz,
  removeBlock,
  noAction,
}

enum KaiweAiEditTargetType { selection, block, section, lesson, quiz, course }

enum KaiweAiEditContentType { markdown, quiz, note, highlight, summary }

enum KaiweAiEditUiVariant { info, warning, suggestion, question }

class KaiweAiEditAction {
  const KaiweAiEditAction({
    required this.type,
    this.message = '',
    this.uiVariant = KaiweAiEditUiVariant.info,
    this.question = '',
    this.choices = const [],
    this.targetId = '',
    this.targetType = KaiweAiEditTargetType.block,
    this.originalText = '',
    this.proposedText = '',
    this.replacementText = '',
    this.content = '',
    this.contentType = KaiweAiEditContentType.markdown,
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

  final KaiweAiEditActionType type;
  final String message;
  final KaiweAiEditUiVariant uiVariant;
  final String question;
  final List<String> choices;
  final String targetId;
  final KaiweAiEditTargetType targetType;
  final String originalText;
  final String proposedText;
  final String replacementText;
  final String content;
  final KaiweAiEditContentType contentType;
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
      KaiweAiEditActionType.applyEdit ||
      KaiweAiEditActionType.insertAfter ||
      KaiweAiEditActionType.appendToSection ||
      KaiweAiEditActionType.updateQuiz ||
      KaiweAiEditActionType.createQuiz ||
      KaiweAiEditActionType.removeBlock => true,
      _ => false,
    };
  }

  bool get canApplyProposal =>
      type == KaiweAiEditActionType.proposeEdit &&
      proposedText.trim().isNotEmpty;

  String get displayText {
    final value = switch (type) {
      KaiweAiEditActionType.replyToUser => message,
      KaiweAiEditActionType.askClarifyingQuestion => question,
      KaiweAiEditActionType.proposeEdit =>
        summary.isNotEmpty ? summary : 'Kaiwe AI proposed an edit.',
      KaiweAiEditActionType.applyEdit =>
        summary.isNotEmpty ? summary : 'Applied edit.',
      KaiweAiEditActionType.insertAfter =>
        summary.isNotEmpty ? summary : 'Inserted new content.',
      KaiweAiEditActionType.appendToSection =>
        summary.isNotEmpty ? summary : 'Added content to this section.',
      KaiweAiEditActionType.updateQuiz =>
        summary.isNotEmpty ? summary : 'Updated quiz content.',
      KaiweAiEditActionType.createQuiz =>
        summary.isNotEmpty ? summary : 'Created a quiz.',
      KaiweAiEditActionType.removeBlock => _safeSummary('Removed block.'),
      KaiweAiEditActionType.noAction => message,
    };
    return value.trim().isEmpty ? 'Kaiwe AI responded.' : value.trim();
  }

  AiEditAction? toAiEditAction({String? fallbackLessonId}) {
    final lesson = lessonId.trim().isNotEmpty ? lessonId : fallbackLessonId;
    return switch (type) {
      KaiweAiEditActionType.applyEdit => _applyAiAction(),
      KaiweAiEditActionType.proposeEdit => _proposalAiAction(),
      KaiweAiEditActionType.insertAfter => _insertAiAction(lesson),
      KaiweAiEditActionType.appendToSection => _appendAiAction(),
      KaiweAiEditActionType.updateQuiz => _updateQuizAiAction(),
      KaiweAiEditActionType.createQuiz => _createQuizAiAction(lesson),
      KaiweAiEditActionType.removeBlock => AiEditAction(
        type: AiEditActionType.removeContentBlock,
        targetId: targetId,
      ),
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
          'id': 'kaiweAi-created-question',
          ..._quizFields(),
          'correctIndex': _correctIndex(),
        },
      },
    );
  }

  Map<String, dynamic> _contentPayload(String rawContent) {
    final text = rawContent.trim();
    return switch (contentType) {
      KaiweAiEditContentType.quiz => {
        'type': 'multipleChoice',
        'question': {
          'id': 'kaiweAi-created-question',
          ..._quizFields(),
          'correctIndex': _correctIndex(),
        },
      },
      KaiweAiEditContentType.highlight => {'type': 'highlight', 'text': text},
      KaiweAiEditContentType.note ||
      KaiweAiEditContentType.summary ||
      KaiweAiEditContentType.markdown => {'type': 'markdown', 'text': text},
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

class KaiweAiContextualEditResult {
  const KaiweAiContextualEditResult({
    required this.response,
    required this.updatedMarkdown,
    required this.appliedSelectionEdit,
  });

  final KaiweAiEditResponse response;
  final String? updatedMarkdown;
  final bool appliedSelectionEdit;
}

LessonBlock? blockFromKaiweAiPayload(Map<String, dynamic> payload) {
  if (payload.isEmpty) return null;
  final type = payload['type'] as String?;
  if (type == null) return null;
  return LessonBlock.fromJson({
    'id': payload['id'] as String? ?? 'generated-block',
    ...payload,
  });
}
