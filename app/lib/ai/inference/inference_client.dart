import 'dart:async';

enum InferenceRoute {
  appleFoundationModels,
  browserOnDevice,
  firebaseAI;

  String get label => this == firebaseAI ? 'Cloud' : 'On-device';
}

class OnDeviceModelStatus {
  const OnDeviceModelStatus(this.available, this.detail);

  final bool available;
  final String detail;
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
    this.validateStructured,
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
  final bool Function(Map<String, Object?>)? validateStructured;
  final String? purpose;
  final int? maxOutputTokens;
  final InferenceCancellationToken? cancellationToken;

  bool get expectsJson => expectedSchema != null;

  InferenceRequest withCancellationToken(InferenceCancellationToken token) {
    return InferenceRequest(
      systemPrompt: systemPrompt,
      prompt: prompt,
      context: context,
      imageAssetPath: imageAssetPath,
      audioAssetPath: audioAssetPath,
      attachments: attachments,
      expectedSchema: expectedSchema,
      validateStructured: validateStructured,
      purpose: purpose,
      maxOutputTokens: maxOutputTokens,
      cancellationToken: token,
    );
  }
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
  });

  final InferenceRoute route;
  final String text;
  final Map<String, Object?> structured;
}

class InferenceStreamChunk {
  const InferenceStreamChunk({
    required this.route,
    required this.textDelta,
    required this.accumulatedText,
    this.structured = const {},
    this.done = false,
    this.continuingInCloud = false,
  });

  final InferenceRoute route;
  final String textDelta;
  final String accumulatedText;
  final Map<String, Object?> structured;
  final bool done;
  final bool continuingInCloud;

  /// The previous attempt emitted text. Keep it visible until cloud text arrives.
  static const cloudContinuation = InferenceStreamChunk(
    route: InferenceRoute.firebaseAI,
    textDelta: '',
    accumulatedText: '',
    continuingInCloud: true,
  );
}

const continuingInCloudMessage = 'Continuing in the cloud…';

typedef InferenceProgress = ({
  String text,
  InferenceRoute route,
  bool continuingInCloud,
  bool done,
});

abstract class InferenceClient {
  InferenceRoute get route;

  Future<bool> get isAvailable;

  Future<InferenceResponse> complete(InferenceRequest request);

  Stream<InferenceStreamChunk> completeStream(InferenceRequest request);
}

/// Adapts callback-based transports and links subscription cancellation to the
/// underlying request, including while it is waiting for its first chunk.
Stream<InferenceStreamChunk> inferenceCallbackStream(
  InferenceRequest request,
  Future<void> Function(
    InferenceRequest request,
    void Function(InferenceStreamChunk) emit,
  )
  run,
) => Stream.multi((controller) async {
  final token = InferenceCancellationToken();
  controller.onCancel = token.cancel;
  final parent = request.cancellationToken;
  if (parent != null) {
    if (parent.isCancelled) token.cancel(parent.reason);
    unawaited(parent.whenCancelled.then((_) => token.cancel(parent.reason)));
  }
  try {
    token.throwIfCancelled();
    await run(request.withCancellationToken(token), (chunk) {
      if (!token.isCancelled) controller.add(chunk);
    });
    token.throwIfCancelled();
  } catch (error, stackTrace) {
    controller.addError(error, stackTrace);
  } finally {
    await controller.close();
  }
});

Future<T> awaitInference<T>(
  Future<T> pending,
  InferenceCancellationToken? cancellation,
  Duration timeout,
) async {
  final response =
      await (cancellation == null
              ? pending
              : Future.any([
                  pending,
                  cancellation.whenCancelled.then<T>((_) {
                    throw InferenceCancelledException(cancellation.reason);
                  }),
                ]))
          .timeout(timeout);
  cancellation?.throwIfCancelled();
  return response;
}

String inferenceErrorMessage(
  Object error, {
  String fallback = 'Kaiwe AI could not finish this request. Try again.',
}) => error is InferenceUnavailableException ? error.message : fallback;
