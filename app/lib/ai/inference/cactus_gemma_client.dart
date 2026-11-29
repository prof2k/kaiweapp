import 'inference_client.dart';

class CactusGemmaClient implements InferenceClient {
  const CactusGemmaClient();

  @override
  InferenceRoute get route => InferenceRoute.cactusLocal;

  @override
  Future<bool> get isAvailable async => false;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) {
    throw const InferenceUnavailableException(
      'Cactus on-device inference is not configured. Download a compatible '
      'Gemma model file and initialize the Cactus runtime before using this route.',
    );
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    throw const InferenceUnavailableException(
      'Cactus on-device inference is not configured. Download a compatible '
      'Gemma model file and initialize the Cactus runtime before using this route.',
    );
  }
}
