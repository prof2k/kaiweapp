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
    if (canRunOnDevice(request)) {
      // Publish one result after validation so fallback never mixes two sources.
      final response = await complete(request);
      yield InferenceStreamChunk(
        route: response.route,
        textDelta: response.text,
        accumulatedText: response.text,
        structured: response.structured,
        done: true,
      );
    } else {
      yield* (await _cloudClient(request)).completeStream(request);
    }
  }

  Future<InferenceClient> _cloudClient(InferenceRequest request) async {
    request.cancellationToken?.throwIfCancelled();
    if (!_allowCloud()) {
      throw InferenceUnavailableException(
        canRunOnDevice(request)
            ? 'The on-device model is unavailable. Check Apple Intelligence or allow cloud fallback in Settings.'
            : cloudRequiredMessage,
      );
    }
    final client = _cloudModel;
    if (client == null || !await client.isAvailable) {
      throw const InferenceUnavailableException(
        'Cloud inference is unavailable in this build. Check the Firebase configuration and try again.',
      );
    }
    request.cancellationToken?.throwIfCancelled();
    return client;
  }
}
