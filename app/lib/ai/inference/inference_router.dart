import 'inference_client.dart';

class InferenceRouter {
  const InferenceRouter({required List<InferenceClient> clients})
    : _clients = clients;

  final List<InferenceClient> _clients;

  Future<InferenceResponse> complete(InferenceRequest request) async =>
      (await _availableClient(request)).complete(request);

  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    yield* (await _availableClient(request)).completeStream(request);
  }

  Future<InferenceClient> _availableClient(InferenceRequest request) async {
    request.cancellationToken?.throwIfCancelled();
    for (final client in _clients) {
      if (await client.isAvailable) {
        request.cancellationToken?.throwIfCancelled();
        return client;
      }
    }
    throw const InferenceUnavailableException(
      'Kaiwe AI is unavailable on this platform or build.',
    );
  }
}
