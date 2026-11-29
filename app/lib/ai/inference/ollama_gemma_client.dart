import 'inference_client.dart';

class OllamaGemmaClient implements InferenceClient {
  const OllamaGemmaClient();

  @override
  InferenceRoute get route => InferenceRoute.ollamaLocal;

  @override
  Future<bool> get isAvailable async => false;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) {
    throw const InferenceUnavailableException(
      'Ollama local inference is not configured. Install Ollama, pull a Gemma '
      'model, and ensure the server is running on localhost:11434.',
    );
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    throw const InferenceUnavailableException(
      'Ollama local inference is not configured. Install Ollama, pull a Gemma '
      'model, and ensure the server is running on localhost:11434.',
    );
  }
}
