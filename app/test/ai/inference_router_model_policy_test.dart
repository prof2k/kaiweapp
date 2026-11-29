import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';

void main() {
  test(
    'router selects Studio and Playground providers independently',
    () async {
      const settings = ModelRuntimeSettings(
        allowNonLocalModels: true,
        studioActiveModelId: KaiweModelIds.openRouterStudio,
        playgroundActiveModelId: KaiweModelIds.cerebrasGemma4,
      );
      final router = _router(settings, const [
        _FakeClient(InferenceRoute.openRouter),
        _FakeClient(InferenceRoute.cerebras),
        _FakeClient(InferenceRoute.liteRtLmLocal),
      ]);

      final studio = await router.complete(
        const InferenceRequest(
          systemPrompt: '',
          prompt: 'Plan',
          purpose: 'generate_lesson_plan',
        ),
      );
      final playground = await router.complete(
        const InferenceRequest(
          systemPrompt: '',
          prompt: 'Tutor',
          purpose: 'student_tutor',
        ),
      );

      expect(studio.route, InferenceRoute.openRouter);
      expect(playground.route, InferenceRoute.cerebras);
    },
  );

  test('cloud failure falls back only to a local route', () async {
    const settings = ModelRuntimeSettings(
      allowNonLocalModels: true,
      studioActiveModelId: KaiweModelIds.cerebrasGemma4,
      selectedModelId: 'gemma-4-e4b',
      liteRtModelPath: '/models/gemma-4-e4b.litertlm',
    );
    final router = _router(settings, const [
      _FakeClient(InferenceRoute.openRouter),
      _FakeClient(InferenceRoute.cerebras, available: false),
      _FakeClient(InferenceRoute.liteRtLmLocal),
    ]);

    final response = await router.complete(
      const InferenceRequest(
        systemPrompt: '',
        prompt: 'Plan',
        purpose: 'generate_lesson_plan',
      ),
    );

    expect(response.route, InferenceRoute.liteRtLmLocal);
  });
}

InferenceRouter _router(
  ModelRuntimeSettings settings,
  List<InferenceClient> clients,
) {
  return InferenceRouter(
    clients: clients,
    preferredRouteForRequest: (request) =>
        settings.routeForPurpose(request.purpose),
    allowFallback: () => settings.liteRtConfigured,
    fallbackRouteAllowed: (route) =>
        route == InferenceRoute.liteRtLmLocal ||
        route == InferenceRoute.cactusLocal ||
        route == InferenceRoute.ollamaLocal,
  );
}

class _FakeClient implements InferenceClient {
  const _FakeClient(this.route, {this.available = true});

  @override
  final InferenceRoute route;
  final bool available;

  @override
  Future<bool> get isAvailable async => available;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    return InferenceResponse(route: route, text: route.name);
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    yield InferenceStreamChunk(
      route: route,
      textDelta: route.name,
      accumulatedText: route.name,
      done: true,
    );
  }
}
