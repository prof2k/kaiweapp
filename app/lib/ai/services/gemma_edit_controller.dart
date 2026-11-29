import 'dart:convert';
import 'dart:io';

import '../../domain/models/ai_edit_action.dart';
import '../../domain/models/gemma_edit.dart';
import '../../domain/models/learn_package.dart';
import '../../domain/services/ai_context_builder.dart';
import '../../domain/services/learn_codec.dart';
import '../debug/generation_debug_log.dart';
import '../inference/inference_client.dart';
import '../inference/inference_router.dart';
import '../prompts/prompt_templates.dart';
import 'gemma_edit_tool_registry.dart';

class GemmaEditControllerResult {
  const GemmaEditControllerResult({
    required this.response,
    required this.route,
    required this.mode,
  });

  final GemmaEditResponse response;
  final InferenceRoute route;
  final String mode;
}

class GemmaEditController {
  const GemmaEditController({
    required InferenceRouter router,
    AiContextBuilder contextBuilder = const AiContextBuilder(),
    GemmaEditToolRegistry toolRegistry = const GemmaEditToolRegistry(),
  }) : _router = router,
       _contextBuilder = contextBuilder,
       _toolRegistry = toolRegistry;

  final InferenceRouter _router;
  final AiContextBuilder _contextBuilder;
  final GemmaEditToolRegistry _toolRegistry;
  static const _codec = LearnCodec();

  Future<GemmaEditControllerResult> edit({
    required LearnPackage package,
    required String instruction,
    GemmaEditTarget? target,
    String? audioAssetPath,
  }) async {
    final attachments = await _audioAttachments(audioAssetPath);
    final request = _requestFor(
      package: package,
      instruction: instruction,
      target: target,
      audioAssetPath: audioAssetPath,
      attachments: attachments,
      useTools: true,
    );
    try {
      final response = await _router.complete(request);
      final normalized = _responseFromInference(
        response,
        package: package,
        target: target,
      );
      return GemmaEditControllerResult(
        response: normalized,
        route: response.route,
        mode: response.toolCalls.isEmpty ? 'fallback_json' : 'tool_calls',
      );
    } on InferenceUnavailableException catch (error) {
      GenerationDebugLog.error(
        '[GemmaEdit]',
        'tool-capable edit request failed; retrying fallback schema',
        error,
        null,
      );
      final fallbackResponse = await _router.complete(
        _requestFor(
          package: package,
          instruction: instruction,
          target: target,
          audioAssetPath: audioAssetPath,
          attachments: attachments,
          useTools: false,
        ),
      );
      return GemmaEditControllerResult(
        response: _responseFromInference(
          fallbackResponse,
          package: package,
          target: target,
        ),
        route: fallbackResponse.route,
        mode: 'fallback_json',
      );
    }
  }

  InferenceRequest _requestFor({
    required LearnPackage package,
    required String instruction,
    required GemmaEditTarget? target,
    required String? audioAssetPath,
    required List<InferenceAttachment> attachments,
    required bool useTools,
  }) {
    return InferenceRequest(
      systemPrompt: PromptTemplates.editCourse,
      prompt: instruction,
      audioAssetPath: audioAssetPath,
      attachments: attachments,
      context: _contextFor(package, target),
      expectedSchema: _toolRegistry.fallbackSchema,
      tools: useTools ? _toolRegistry.tools : const [],
      toolChoice: useTools ? 'auto' : null,
      purpose: 'gemma_edit',
    );
  }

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
    GemmaEditTarget? target,
  ) {
    return {
      'editPrompt': _editPrompt(target),
      'courseId': package.course.id,
      'title': package.course.title,
      'target': target?.toJson(),
      'aiContext': _contextBuilder.buildStudioContext(
        package,
        activeLessonId: target?.lessonId,
        activeBlockId: target?.blockId,
        contextualTarget: target?.toJson(),
      ),
      'courseJson': _codec.encodeCourse(package.course),
      'availableActions': [for (final tool in _toolRegistry.tools) tool.name],
      'responseShape': _toolRegistry.fallbackSchema,
    };
  }

  String _editPrompt(GemmaEditTarget? target) {
    final base =
        'Choose exactly one Kaiwe edit action. Prefer tool calls when available. If tool calls are unavailable, return JSON matching responseShape. Use lessonNotes as global source context, activeLesson as the current lesson/submodule, and contextualTarget as the exact focus area. Do not expose ids or JSON to the teacher. Only mutate when the teacher clearly asks for a change. For feedback, clarification, or questions, use reply_to_user, ask_clarifying_question, propose_edit, or no_action. For edits, use target ids from editableTargets or contextualTarget.markdownBlocks and keep the change scoped.';
    if (target == null) return base;
    return [
      base,
      'Active target kind: ${target.kind.name}.',
      if (target.lessonId != null) 'Active lesson id: ${target.lessonId}.',
      if (target.blockId != null) 'Active block id: ${target.blockId}.',
      if (target.selectedText != null)
        'Selected text must be edited only through its selection range unless you intentionally target a markdown block id.',
    ].join(' ');
  }

  GemmaEditResponse _responseFromInference(
    InferenceResponse response, {
    required LearnPackage package,
    required GemmaEditTarget? target,
  }) {
    final editActions = response.toolCalls.isNotEmpty
        ? [
            for (final call in response.toolCalls)
              _toolRegistry.actionFromToolCall(call),
          ]
        : _actionsFromStructured(response.structured);
    final normalizedActions = editActions.isEmpty
        ? _legacyActionsFromStructured(response.structured)
        : _aiActionsFromGemmaActions(editActions, package, target);
    if (response.toolCalls.isEmpty && response.structured.isEmpty) {
      throw const InferenceUnavailableException(
        'Gemma did not return a valid edit action.',
      );
    }
    final message = _messageFor(response, editActions, normalizedActions);
    final summary = response.structured['summary'] as String?;

    for (final action in editActions) {
      GenerationDebugLog.gemma('edit action normalized', {
        'source': response.toolCalls.isEmpty ? 'fallback_json' : 'tool_calls',
        'action': action.type.name,
        'targetId': action.targetId,
        'targetType': action.targetType.name,
        'mutating': action.isMutating,
        'safeError': action.safeError,
      });
    }

    if (message.trim().isEmpty && normalizedActions.isEmpty) {
      throw const InferenceUnavailableException(
        'Gemma did not return a valid edit action.',
      );
    }

    return GemmaEditResponse(
      message: message,
      summary: summary,
      actions: normalizedActions,
      editActions: editActions,
    );
  }

  List<GemmaEditAction> _actionsFromStructured(Map<String, Object?> json) {
    final rawActions = json['actions'];
    if (rawActions is! List) return const [];
    final actions = <GemmaEditAction>[];
    for (final rawAction in rawActions) {
      if (rawAction is Map) {
        final actionJson = Map<String, Object?>.from(rawAction);
        if (_looksLikeGemmaEditAction(actionJson)) {
          actions.add(_toolRegistry.actionFromJson(actionJson));
        }
      }
    }
    return actions;
  }

  bool _looksLikeGemmaEditAction(Map<String, Object?> json) {
    final action = json['action'] as String?;
    final type = json['type'] as String?;
    const gemmaActionNames = {
      'reply_to_user',
      'ask_clarifying_question',
      'propose_edit',
      'apply_edit',
      'insert_after',
      'append_to_section',
      'update_quiz',
      'create_quiz',
      'no_action',
    };
    return (action != null && gemmaActionNames.contains(action)) ||
        (type != null && gemmaActionNames.contains(type));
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

  List<AiEditAction> _aiActionsFromGemmaActions(
    List<GemmaEditAction> editActions,
    LearnPackage package,
    GemmaEditTarget? target,
  ) {
    final actions = <AiEditAction>[];
    for (final action in editActions) {
      if (!action.isMutating) continue;
      final enriched = _enrichAction(action, package, target);
      if (!_isValidTarget(enriched, package, target)) {
        GenerationDebugLog.gemma('edit action rejected', {
          'action': action.type.name,
          'targetId': action.targetId,
          'targetType': action.targetType.name,
          'reason': 'target_not_found',
        });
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

  GemmaEditAction _enrichAction(
    GemmaEditAction action,
    LearnPackage package,
    GemmaEditTarget? target,
  ) {
    if (action.type == GemmaEditActionType.applyEdit &&
        action.targetType == GemmaEditTargetType.block &&
        action.targetId.trim().isEmpty &&
        target?.kind == GemmaEditTargetKind.block &&
        _hasBlock(package, target?.blockId ?? '')) {
      return _copyAction(action, targetId: target!.blockId);
    }
    if (action.type == GemmaEditActionType.updateQuiz) {
      final blockId = _quizBlockIdForTarget(package, action.quizId);
      if (blockId != null && blockId != action.quizId) {
        return GemmaEditAction(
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
    if (action.type == GemmaEditActionType.insertAfter &&
        action.lessonId.trim().isEmpty) {
      final lessonId =
          _lessonIdForTarget(package, action.targetId) ?? target?.lessonId;
      if (lessonId != null && lessonId.trim().isNotEmpty) {
        return GemmaEditAction(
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

  GemmaEditAction _copyAction(
    GemmaEditAction action, {
    required String? targetId,
  }) {
    return GemmaEditAction(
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
    GemmaEditAction action,
    LearnPackage package,
    GemmaEditTarget? target,
  ) {
    return switch (action.type) {
      GemmaEditActionType.applyEdit =>
        action.targetType == GemmaEditTargetType.selection
            ? target?.kind == GemmaEditTargetKind.selection &&
                  (action.targetId.isEmpty ||
                      action.targetId == target?.blockId)
            : _hasBlock(package, action.targetId),
      GemmaEditActionType.insertAfter =>
        action.targetId.isEmpty ||
            _hasBlock(package, action.targetId) ||
            _hasLesson(package, action.targetId),
      GemmaEditActionType.appendToSection => _hasLesson(
        package,
        action.sectionId,
      ),
      GemmaEditActionType.updateQuiz =>
        _quizBlockIdForTarget(package, action.quizId) != null,
      GemmaEditActionType.createQuiz =>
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
    List<GemmaEditAction> editActions,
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

  String debugContextPreview({
    required LearnPackage package,
    required GemmaEditTarget? target,
  }) {
    return const JsonEncoder.withIndent(
      '  ',
    ).convert(_contextFor(package, target));
  }
}
