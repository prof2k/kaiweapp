import 'dart:async';

enum InferenceRoute {
  appleFoundationModels,
  liteRtLmLocal,
  openRouter,
  cerebras,
  firebaseAI,
  cactusLocal,
  ollamaLocal,
}

class InferenceUnavailableException implements Exception {
  const InferenceUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

class InferenceCancelledException implements Exception {
  const InferenceCancelledException(this.message);

  final String message;

  @override
  String toString() => message;
}

class InferenceCancellationToken {
  final Completer<void> _cancelled = Completer<void>();
  String? _reason;

  bool get isCancelled => _cancelled.isCompleted;
  String get reason => _reason ?? 'Inference request was cancelled.';
  Future<void> get whenCancelled => _cancelled.future;

  void cancel([String reason = 'Inference request was cancelled.']) {
    if (isCancelled) return;
    _reason = reason;
    _cancelled.complete();
  }

  void throwIfCancelled() {
    if (isCancelled) throw InferenceCancelledException(reason);
  }
}

class InferenceRequest {
  const InferenceRequest({
    required this.systemPrompt,
    required this.prompt,
    this.context = const {},
    this.imageAssetPath,
    this.audioAssetPath,
    this.attachments = const [],
    this.expectedSchema,
    this.tools = const [],
    this.toolChoice,
    this.purpose,
    this.maxOutputTokens,
    this.cancellationToken,
  });

  final String systemPrompt;
  final String prompt;
  final Map<String, Object?> context;
  final String? imageAssetPath;
  final String? audioAssetPath;
  final List<InferenceAttachment> attachments;
  final Map<String, Object?>? expectedSchema;
  final List<InferenceTool> tools;
  final String? toolChoice;
  final String? purpose;
  final int? maxOutputTokens;
  final InferenceCancellationToken? cancellationToken;

  bool get expectsJson => expectedSchema != null;
  bool get expectsTools => tools.isNotEmpty;

  InferenceRequest withCancellationToken(InferenceCancellationToken token) {
    return InferenceRequest(
      systemPrompt: systemPrompt,
      prompt: prompt,
      context: context,
      imageAssetPath: imageAssetPath,
      audioAssetPath: audioAssetPath,
      attachments: attachments,
      expectedSchema: expectedSchema,
      tools: tools,
      toolChoice: toolChoice,
      purpose: purpose,
      maxOutputTokens: maxOutputTokens,
      cancellationToken: token,
    );
  }
}

class InferenceTool {
  const InferenceTool({
    required this.name,
    required this.description,
    required this.parameters,
  });

  final String name;
  final String description;
  final Map<String, Object?> parameters;

  Map<String, Object?> toJson() {
    return {
      'type': 'function',
      'function': {
        'name': name,
        'description': description,
        'parameters': parameters,
      },
    };
  }
}

class InferenceToolCall {
  const InferenceToolCall({
    required this.name,
    required this.arguments,
    this.id,
  });

  final String? id;
  final String name;
  final Map<String, Object?> arguments;
}

class InferenceAttachment {
  const InferenceAttachment({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  final String name;
  final String mimeType;
  final List<int> bytes;

  bool get isImage => mimeType.startsWith('image/');
  bool get isAudio => mimeType.startsWith('audio/');
}

class InferenceResponse {
  const InferenceResponse({
    required this.route,
    required this.text,
    this.structured = const {},
    this.toolCalls = const [],
    this.metadata = const {},
  });

  final InferenceRoute route;
  final String text;
  final Map<String, Object?> structured;
  final List<InferenceToolCall> toolCalls;
  final Map<String, Object?> metadata;
}

class InferenceStreamChunk {
  const InferenceStreamChunk({
    required this.route,
    required this.textDelta,
    required this.accumulatedText,
    this.structured = const {},
    this.done = false,
  });

  final InferenceRoute route;
  final String textDelta;
  final String accumulatedText;
  final Map<String, Object?> structured;
  final bool done;
}

abstract class InferenceClient {
  InferenceRoute get route;

  Future<bool> get isAvailable;

  Future<InferenceResponse> complete(InferenceRequest request);

  Stream<InferenceStreamChunk> completeStream(InferenceRequest request);
}
