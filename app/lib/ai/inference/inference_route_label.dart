import 'inference_client.dart';

String inferenceRouteLabel(InferenceRoute route) {
  return switch (route) {
    InferenceRoute.appleFoundationModels => 'Apple Intelligence',
    InferenceRoute.liteRtLmLocal => 'Flutter Gemma local',
    InferenceRoute.openRouter => 'OpenRouter',
    InferenceRoute.cerebras => 'Cerebras',
    InferenceRoute.firebaseAI => 'Firebase AI Logic',
    InferenceRoute.cactusLocal => 'Cactus local',
    InferenceRoute.ollamaLocal => 'Ollama local',
  };
}
