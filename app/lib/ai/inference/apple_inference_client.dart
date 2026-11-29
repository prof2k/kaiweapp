import 'apple_foundation_models_client.dart';
import 'inference_client.dart';

/// Shared on-device-first inference policy for the iOS and macOS apps.
class AppleInferenceClient implements InferenceClient {
  const AppleInferenceClient({
    required InferenceClient systemModel,
    required InferenceClient downloadedModel,
    required InferenceClient? cloudModel,
  }) : _systemModel = systemModel,
       _downloadedModel = downloadedModel,
       _cloudModel = cloudModel;

  final InferenceClient _systemModel;
  final InferenceClient _downloadedModel;
  final InferenceClient? _cloudModel;

  @override
  InferenceRoute get route => InferenceRoute.appleFoundationModels;

  @override
  Future<bool> get isAvailable async => true;

  Iterable<InferenceClient> _candidates(InferenceRequest request) sync* {
    if (AppleFoundationModelsClient.supports(request)) yield _systemModel;
    yield _downloadedModel;
    if (_cloudModel case final cloud?) yield cloud;
  }

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    InferenceUnavailableException? failure;
    for (final client in _candidates(request)) {
      request.cancellationToken?.throwIfCancelled();
      try {
        if (await client.isAvailable) return await client.complete(request);
      } on InferenceUnavailableException catch (error) {
        failure = error;
      }
    }
    throw failure ?? _unavailable;
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    InferenceUnavailableException? failure;
    for (final client in _candidates(request)) {
      request.cancellationToken?.throwIfCancelled();
      var started = false;
      try {
        if (!await client.isAvailable) continue;
        await for (final chunk in client.completeStream(request)) {
          started = true;
          yield chunk;
        }
        return;
      } on InferenceUnavailableException catch (error) {
        if (started) rethrow;
        failure = error;
      }
    }
    throw failure ?? _unavailable;
  }

  static const _unavailable = InferenceUnavailableException(
    'No model is ready. Enable Apple Intelligence, download Gemma, or allow cloud fallback in Settings.',
  );
}
