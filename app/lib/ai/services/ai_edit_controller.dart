import 'dart:io';

import '../../domain/models/ai_edit_action.dart';
import '../../domain/models/ai_edit.dart';
import '../../domain/models/learn_package.dart';
import '../../domain/services/ai_context_builder.dart';
import '../../domain/services/learn_codec.dart';
import '../inference/inference_client.dart';
import '../inference/inference_router.dart';
import '../prompts/prompt_templates.dart';
import 'ai_edit_schema.dart';

class KaiweAiEditController {
  const KaiweAiEditController({
    required InferenceRouter router,
    AiContextBuilder contextBuilder = const AiContextBuilder(),
    AiEditSchema toolRegistry = const AiEditSchema(),
  }) : _router = router,
       _contextBuilder = contextBuilder,
       _toolRegistry = toolRegistry;

  final InferenceRouter _router;
  final AiContextBuilder _contextBuilder;
  final AiEditSchema _toolRegistry;
  static const _codec = LearnCodec();

  Future<KaiweAiEditResponse> edit({
    required LearnPackage package,
    required String instruction,
    KaiweAiEditTarget? target,
    String? audioAssetPath,
    InferenceCancellationToken? cancellationToken,
    List<KaiweAiEditTurn> recentTurns = const [],
    void Function(InferenceProgress)? onProgress,
  }) async {
    final attachments = await _audioAttachments(audioAssetPath);
    final focused =
        target != null && target.kind != KaiweAiEditTargetKind.course;
    final request = InferenceRequest(
      systemPrompt: PromptTemplates.editCourse,
      prompt: '${_editPrompt(target)}\n\nTeacher instruction: $instruction',
      audioAssetPath: audioAssetPath,
      attachments: attachments,
      context: {
        ..._contextFor(package, target),
        if (recentTurns.isNotEmpty)
          'recentConversation': [
            for (final turn in recentTurns.reversed.take(8).toList().reversed)
              {
                'role': turn.role,
                'text': turn.text.length > 800
                    ? turn.text.substring(0, 800)
                    : turn.text,
              },
          ],
      },
      expectedSchema: _toolRegistry.fallbackSchema,
      validateStructured: (value) => _isValidResponse(value, package, target),
      purpose: focused ? 'ai_edit' : 'ai_edit_course',
      maxOutputTokens: focused ? null : 2048,
      cancellationToken: cancellationToken,
    );
    final response = onProgress == null
        ? await _router.complete(request)
        : await _router.completeWithProgress(
            request,
            onProgress,
            field: 'message',
          );
    return _responseFromInference(response, package: package, target: target);
  }

  bool _isValidResponse(
    Map<String, Object?> value,
    LearnPackage package,
    KaiweAiEditTarget? target,
  ) {
    final message = value['message'];
    final actions = value['actions'];
    if (message is! String || message.trim().isEmpty) return false;
    if (value['summary'] != null && value['summary'] is! String) return false;
    if (actions is! List || actions.isEmpty) return false;
    try {
      final edits = _actionsFromStructured(value);
      return edits.length == actions.length &&
          edits.every(
            (action) =>
                action.safeError == null &&
                _isValidTarget(
                  _enrichAction(action, package, target),
                  package,
                  target,
                ) &&
                _hasActionContent(action),
          );
    } on TypeError {
      return false;
    }
  }

  bool _hasActionContent(KaiweAiEditAction action) => switch (action.type) {
    KaiweAiEditActionType.applyEdit => action.replacementText.isNotEmpty,
    KaiweAiEditActionType.proposeEdit => action.canApplyProposal,
    KaiweAiEditActionType.insertAfter =>
      action.contentType == KaiweAiEditContentType.quiz
          ? action.questionText.isNotEmpty
          : action.content.isNotEmpty,
    KaiweAiEditActionType.appendToSection => action.content.isNotEmpty,
    _ => true,
  };

  Future<List<InferenceAttachment>> _audioAttachments(String? audioPath) async {
    if (audioPath == null || audioPath.trim().isEmpty) return const [];
    final file = File(audioPath);
    if (!await file.exists()) {
      throw const InferenceUnavailableException(
        'The recorded voice note could not be found. Record it again.',
      );
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const InferenceUnavailableException(
        'The recorded voice note was empty. Record it again.',
      );
    }
    final fileName = audioPath.replaceAll('\\', '/').split('/').last;
    final extensionIndex = fileName.lastIndexOf('.');
    final extension = extensionIndex < 0
        ? ''
        : fileName.substring(extensionIndex).toLowerCase();
    final mimeType = switch (extension) {
      '.wav' => 'audio/wav',
      '.mp3' => 'audio/mpeg',
      '.aac' => 'audio/aac',
      '.m4a' || '.mp4' => 'audio/mp4',
      _ => 'audio/mp4',
    };
    return [
      InferenceAttachment(name: fileName, mimeType: mimeType, bytes: bytes),
    ];
  }

  Map<String, Object?> _contextFor(
    LearnPackage package,
    KaiweAiEditTarget? target,
  ) {
    if (target != null && target.kind != KaiweAiEditTargetKind.course) {
      return {
        'courseTitle': package.course.title,
        'subject': package.course.subject,
        'grade': package.course.grade,
        'contextualTarget': target.kind == KaiweAiEditTargetKind.selection
            ? {
                'kind': 'selection',
                'label': target.label,
                'lessonId': target.lessonId,
                'blockId': target.blockId,
                'selectedText': target.selectedText,
              }
            : {
                ...target.toJson(),
                if (target.allowedBlockIds != null)
                  'blocks': [
                    for (final lesson in package.course.lessons)
                      if (lesson.id == target.lessonId)
                        for (final block in lesson.blocks)
                          if (target.allowedBlockIds!.contains(block.id))
                            block.toJson(),
                  ],
              },
      };
    }
    return {
      'aiContext': _contextBuilder.buildStudioContext(package),
      'courseJson': _codec.encodeCourse(package.course),
    };
  }

  String _editPrompt(KaiweAiEditTarget? target) {
    const base =
        'Return one typed action. Apply clear requests and confirmations of a pending proposal from recentConversation. '
        'For vague requests, return propose_edit with the literal proposedText and a valid targetId. '
        'For open-ended requests that name no change (for example "can we work on this?"), return ask_clarifying_question '
        'with a message offering two or three concrete edits you could make to this scope. '
        'Use targetType block or selection for replacements and section for additions. '
        'For requested additions, return insert_after with targetId set to the last relevant block ID '
        'in scope, lessonId set to its lesson, and content containing the actual new Markdown. '
        'Keep existing headings and paragraphs when adding content. '
        'Use a genuinely different scenario for a new example and omit any new section heading. '
        'For replacements, return apply_edit with targetId and replacementText. '
        'Put the edit itself in the action and a short description in message. '
        'In list blocks, preserve unchanged items and return one unmarked item per line. '
        'Answer questions directly. Keep teacher-facing messages short.';
    if (target == null) return base;
    return [
      base,
      'Active target kind: ${target.kind.name}.',
      if (target.lessonId != null) 'Active lesson id: ${target.lessonId}.',
      if (target.blockId != null) 'Active block id: ${target.blockId}.',
      if (target.selectedText != null)
        'For a rewrite of selected text, use apply_edit or propose_edit with targetType selection. Return only the replacement for that selection.',
    ].join(' ');
  }

  KaiweAiEditResponse _responseFromInference(
    InferenceResponse response, {
    required LearnPackage package,
    required KaiweAiEditTarget? target,
  }) {
    if (response.structured.isEmpty) {
      throw const InferenceUnavailableException(
        'Kaiwe AI did not return a valid edit action. Try again.',
      );
    }
    final editActions = _actionsFromStructured(response.structured);
    final normalizedActions = editActions.isEmpty
        ? _legacyActionsFromStructured(response.structured)
        : _aiActionsFromKaiweAiActions(editActions, package, target);
    final message = _messageFor(response, editActions, normalizedActions);
    final summary = response.structured['summary'] as String?;

    if (message.trim().isEmpty && normalizedActions.isEmpty) {
      throw const InferenceUnavailableException(
        'Kaiwe AI did not return a valid edit action.',
      );
    }

    return KaiweAiEditResponse(
      message: message,
      summary: summary,
      actions: normalizedActions,
      editActions: editActions,
      route: response.route,
    );
  }

  List<KaiweAiEditAction> _actionsFromStructured(Map<String, Object?> json) {
    final rawActions = json['actions'];
    if (rawActions is! List) return const [];
    final actions = <KaiweAiEditAction>[];
    for (final rawAction in rawActions) {
      if (rawAction is Map) {
        final actionJson = Map<String, Object?>.from(rawAction);
        if (_looksLikeKaiweAiEditAction(actionJson)) {
          actions.add(_toolRegistry.actionFromJson(actionJson));
        }
      }
    }
    return actions;
  }

  bool _looksLikeKaiweAiEditAction(Map<String, Object?> json) {
    final action = json['action'] as String?;
    final type = json['type'] as String?;
    const kaiweAiActionNames = {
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
    };
    return (action != null && kaiweAiActionNames.contains(action)) ||
        (type != null && kaiweAiActionNames.contains(type));
  }

  List<AiEditAction> _legacyActionsFromStructured(Map<String, Object?> json) {
    final actions = json['actions'];
    final legacyAction = json['action'];
    final parsedActions = <AiEditAction>[];
    if (actions is List) {
      for (final action in actions) {
        if (action is Map && action['type'] != null) {
          parsedActions.add(
            AiEditAction.fromJson(Map<String, dynamic>.from(action)),
          );
        }
      }
    } else if (legacyAction is Map) {
      parsedActions.add(
        AiEditAction.fromJson(Map<String, dynamic>.from(legacyAction)),
      );
    }
    return parsedActions;
  }

  List<AiEditAction> _aiActionsFromKaiweAiActions(
    List<KaiweAiEditAction> editActions,
    LearnPackage package,
    KaiweAiEditTarget? target,
  ) {
    final actions = <AiEditAction>[];
    for (final action in editActions) {
      if (!action.isMutating) continue;
      final enriched = _enrichAction(action, package, target);
      if (!_isValidTarget(enriched, package, target)) {
        continue;
      }
      final aiAction = enriched.toAiEditAction(
        fallbackLessonId:
            target?.lessonId ?? _lessonIdForTarget(package, target?.blockId),
      );
      if (aiAction != null) {
        actions.add(aiAction);
      }
    }
    return actions;
  }

  KaiweAiEditAction _enrichAction(
    KaiweAiEditAction action,
    LearnPackage package,
    KaiweAiEditTarget? target,
  ) {
    if (action.type == KaiweAiEditActionType.applyEdit &&
        action.targetType == KaiweAiEditTargetType.block &&
        action.targetId.trim().isEmpty &&
        target?.kind == KaiweAiEditTargetKind.block &&
        _hasBlock(package, target?.blockId ?? '')) {
      return _copyAction(action, targetId: target!.blockId);
    }
    if (action.type == KaiweAiEditActionType.updateQuiz) {
      final blockId = _quizBlockIdForTarget(package, action.quizId);
      if (blockId != null && blockId != action.quizId) {
        return KaiweAiEditAction(
          type: action.type,
          targetId: action.targetId,
          targetType: action.targetType,
          quizId: blockId,
          questionText: action.questionText,
          quizType: action.quizType,
          options: action.options,
          answer: action.answer,
          hint: action.hint,
          explanation: action.explanation,
          summary: action.summary,
        );
      }
    }
    if (action.type == KaiweAiEditActionType.insertAfter &&
        action.lessonId.trim().isEmpty) {
      final lessonId =
          _lessonIdForTarget(package, action.targetId) ?? target?.lessonId;
      if (lessonId != null && lessonId.trim().isNotEmpty) {
        return KaiweAiEditAction(
          type: action.type,
          targetId: action.targetId,
          targetType: action.targetType,
          content: action.content,
          contentType: action.contentType,
          lessonId: lessonId,
          summary: action.summary,
        );
      }
    }
    return action;
  }

  KaiweAiEditAction _copyAction(
    KaiweAiEditAction action, {
    required String? targetId,
  }) {
    return KaiweAiEditAction(
      type: action.type,
      message: action.message,
      uiVariant: action.uiVariant,
      question: action.question,
      choices: action.choices,
      targetId: targetId ?? action.targetId,
      targetType: action.targetType,
      originalText: action.originalText,
      proposedText: action.proposedText,
      replacementText: action.replacementText,
      content: action.content,
      contentType: action.contentType,
      sectionId: action.sectionId,
      lessonId: action.lessonId,
      quizId: action.quizId,
      questionText: action.questionText,
      quizType: action.quizType,
      options: action.options,
      answer: action.answer,
      hint: action.hint,
      explanation: action.explanation,
      summary: action.summary,
      reason: action.reason,
      safeError: action.safeError,
    );
  }

  bool _isValidTarget(
    KaiweAiEditAction action,
    LearnPackage package,
    KaiweAiEditTarget? target,
  ) {
    return switch (action.type) {
      KaiweAiEditActionType.applyEdit =>
        action.targetType == KaiweAiEditTargetType.selection
            ? target?.kind == KaiweAiEditTargetKind.selection &&
                  (action.targetId.isEmpty ||
                      action.targetId == target?.blockId)
            : _hasBlock(package, action.targetId),
      KaiweAiEditActionType.insertAfter =>
        action.targetId.isEmpty ||
            _hasBlock(package, action.targetId) ||
            _hasLesson(package, action.targetId),
      KaiweAiEditActionType.appendToSection =>
        _hasLesson(package, action.sectionId) ||
            _hasBlock(package, action.sectionId),
      KaiweAiEditActionType.removeBlock => _hasBlock(package, action.targetId),
      KaiweAiEditActionType.updateQuiz =>
        _quizBlockIdForTarget(package, action.quizId) != null,
      KaiweAiEditActionType.createQuiz =>
        _hasLesson(package, action.lessonId) ||
            (action.lessonId.isEmpty && target?.lessonId != null),
      _ => true,
    };
  }

  bool _hasLesson(LearnPackage package, String lessonId) {
    return lessonId.trim().isNotEmpty &&
        package.course.lessons.any((lesson) => lesson.id == lessonId);
  }

  bool _hasBlock(LearnPackage package, String blockId) {
    return blockId.trim().isNotEmpty &&
        package.course.lessons.any(
          (lesson) => lesson.blocks.any((block) => block.id == blockId),
        );
  }

  String? _lessonIdForTarget(LearnPackage package, String? targetId) {
    if (targetId == null || targetId.trim().isEmpty) return null;
    for (final lesson in package.course.lessons) {
      if (lesson.id == targetId) return lesson.id;
      if (lesson.blocks.any((block) => block.id == targetId)) {
        return lesson.id;
      }
    }
    return null;
  }

  String? _quizBlockIdForTarget(LearnPackage package, String targetId) {
    if (targetId.trim().isEmpty) return null;
    for (final lesson in package.course.lessons) {
      for (final block in lesson.blocks) {
        if (block.question == null) continue;
        if (block.id == targetId || block.question!.id == targetId) {
          return block.id;
        }
      }
    }
    return null;
  }

  String _messageFor(
    InferenceResponse response,
    List<KaiweAiEditAction> editActions,
    List<AiEditAction> aiActions,
  ) {
    final structuredMessage = response.structured['message'] as String?;
    if (structuredMessage != null && structuredMessage.trim().isNotEmpty) {
      return structuredMessage.trim();
    }
    if (editActions.isNotEmpty) {
      return editActions.map((action) => action.displayText).join('\n\n');
    }
    if (response.text.trim().isNotEmpty) return response.text.trim();
    if (aiActions.isNotEmpty) return aiActions.first.summary;
    return '';
  }
}
