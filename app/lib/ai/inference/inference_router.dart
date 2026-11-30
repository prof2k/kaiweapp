import 'inference_client.dart';
import 'inference_policy.dart';
import 'partial_json_string.dart';

class InferenceRouter {
  const InferenceRouter({required List<InferenceClient> clients})
    : _clients = clients;

  final List<InferenceClient> _clients;

  Future<InferenceResponse> complete(InferenceRequest request) async =>
      (await _availableClient(request)).complete(request);

  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    yield* (await _availableClient(request)).completeStream(request);
  }

  Future<InferenceResponse> completeWithProgress(
    InferenceRequest request,
    void Function(InferenceProgress) onProgress, {
    String? field,
  }) async {
    InferenceProgress? previous;
    await for (final chunk in completeStream(request)) {
      request.cancellationToken?.throwIfCancelled();
      if (chunk.done) {
        validateStructuredResponse(request, chunk.structured);
        if (chunk.accumulatedText.trim().isEmpty) {
          throw const InvalidInferenceResponseException();
        }
        onProgress((
          text: '',
          route: chunk.route,
          continuingInCloud: false,
          done: true,
        ));
        return InferenceResponse(
          route: chunk.route,
          text: chunk.accumulatedText,
          structured: chunk.structured,
        );
      }
      final text = field == null
          ? chunk.accumulatedText
          : partialJsonString(chunk.accumulatedText, field) ?? '';
      final progress = (
        text: text.trim(),
        route: chunk.route,
        continuingInCloud: chunk.continuingInCloud,
        done: false,
      );
      if ((progress.text.isNotEmpty || progress.continuingInCloud) &&
          progress != previous) {
        onProgress(progress);
        previous = progress;
      }
    }
    throw const InvalidInferenceResponseException();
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
