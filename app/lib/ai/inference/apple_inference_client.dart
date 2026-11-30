import 'inference_client.dart';
import 'inference_policy.dart';

/// Deliberate fallback between Apple's system model and Firebase AI Logic.
class AppleInferenceClient implements InferenceClient {
  const AppleInferenceClient({
    required InferenceClient systemModel,
    required InferenceClient? cloudModel,
    required bool Function() allowCloud,
  }) : _systemModel = systemModel,
       _cloudModel = cloudModel,
       _allowCloud = allowCloud;

  final InferenceClient _systemModel;
  final InferenceClient? _cloudModel;
  final bool Function() _allowCloud;

  @override
  InferenceRoute get route => _systemModel.route;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    request.cancellationToken?.throwIfCancelled();
    if (canRunOnDevice(request) && await _systemModel.isAvailable) {
      try {
        request.cancellationToken?.throwIfCancelled();
        final response = await _systemModel.complete(request);
        request.cancellationToken?.throwIfCancelled();
        validateStructuredResponse(request, response.structured);
        return response;
      } on InferenceUnavailableException {
        if (!_allowCloud()) rethrow;
      }
    }
    return (await _cloudClient(request)).complete(request);
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    request.cancellationToken?.throwIfCancelled();
    if (canRunOnDevice(request) && await _systemModel.isAvailable) {
      var emittedText = false;
      try {
        await for (final chunk in _systemModel.completeStream(request)) {
          request.cancellationToken?.throwIfCancelled();
          if (chunk.done) {
            validateStructuredResponse(request, chunk.structured);
            if (chunk.accumulatedText.trim().isEmpty) {
              throw const InvalidInferenceResponseException();
            }
            yield chunk;
            return;
          }
          emittedText |= chunk.accumulatedText.trim().isNotEmpty;
          yield chunk;
        }
        throw const InvalidInferenceResponseException();
      } on InferenceUnavailableException catch (error) {
        request.cancellationToken?.throwIfCancelled();
        if (!_allowCloud()) {
          if (error is InvalidInferenceResponseException) rethrow;
          throw CloudInferenceRequiredException(error.message);
        }
        if (emittedText) yield InferenceStreamChunk.cloudContinuation;
      }
    }
    yield* (await _cloudClient(request)).completeStream(request);
  }

  Future<InferenceClient> _cloudClient(InferenceRequest request) async {
    request.cancellationToken?.throwIfCancelled();
    if (!_allowCloud()) {
      throw CloudInferenceRequiredException(
        canRunOnDevice(request)
            ? 'The on-device model is unavailable. Check Apple Intelligence or allow cloud fallback in Settings.'
            : cloudRequiredMessage,
      );
    }
    final client = _cloudModel;
    if (client == null || !await client.isAvailable) {
      throw const InferenceUnavailableException(
        'Cloud AI is not configured for this run. Launch Kaiwe with the Firebase settings file (--dart-define-from-file) to use the cloud model.',
      );
    }
    request.cancellationToken?.throwIfCancelled();
    return client;
  }
}
