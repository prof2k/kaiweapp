import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/inference/litert/flutter_litert_runtime.dart';
import 'package:kaiwe/ai/inference/litert_gemma_client.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';

void main() {
  test('LiteRT adapter reports unavailable without a model path', () async {
    final repository = ModelRuntimeSettingsRepository();
    final client = LiteRtGemmaClient(
      settingsRepository: repository,
      runtime: _FakeLiteRtRuntime(),
    );

    expect(await client.isAvailable, isFalse);
    expect(
      () => client.complete(
        const InferenceRequest(systemPrompt: '', prompt: 'Help me.'),
      ),
      throwsA(isA<InferenceUnavailableException>()),
    );
  });

  test('LiteRT adapter returns local generated text', () async {
    final repository = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.liteRtLm,
          liteRtModelPath: '/tmp/gemma.litertlm',
        ),
      ),
    );
    final client = LiteRtGemmaClient(
      settingsRepository: repository,
      runtime: _FakeLiteRtRuntime(response: 'Local tutor answer.'),
    );

    final response = await client.complete(
      const InferenceRequest(
        systemPrompt: 'Tutor kindly.',
        prompt: 'What is a fraction?',
        context: {'lesson': 'fractions'},
      ),
    );

    expect(response.route, InferenceRoute.liteRtLmLocal);
    expect(response.text, 'Local tutor answer.');
  });

  test(
    'LiteRT adapter forwards multimodal attachments to local runtime',
    () async {
      final repository = ModelRuntimeSettingsRepository(
        store: MemoryModelRuntimeSettingsStore(
          const ModelRuntimeSettings(
            provider: ModelProvider.liteRtLm,
            liteRtModelPath: '/tmp/gemma.litertlm',
          ),
        ),
      );
      final runtime = _FakeLiteRtRuntime(response: 'I can inspect that.');
      final client = LiteRtGemmaClient(
        settingsRepository: repository,
        runtime: runtime,
      );

      await client.complete(
        const InferenceRequest(
          systemPrompt: 'Tutor kindly.',
          prompt: 'Explain this source.',
          attachments: [
            InferenceAttachment(
              name: 'diagram.png',
              mimeType: 'image/png',
              bytes: [1, 2, 3],
            ),
            InferenceAttachment(
              name: 'voice.m4a',
              mimeType: 'audio/mp4',
              bytes: [4, 5, 6],
            ),
          ],
        ),
      );

      expect(runtime.lastAttachments.map((attachment) => attachment.name), [
        'diagram.png',
        'voice.m4a',
      ]);
    },
  );

  test('router selects LiteRT without falling back', () async {
    final repository = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.liteRtLm,
          liteRtModelPath: '/tmp/gemma.tflite',
        ),
      ),
    );
    final liteRt = LiteRtGemmaClient(
      settingsRepository: repository,
      runtime: _FakeLiteRtRuntime(response: 'LiteRT answer.'),
    );
    final router = InferenceRouter(
      clients: [liteRt, const _AlwaysAvailableClient()],
      preferredRoute: () => repository.settings.provider.route,
      allowFallback: () => repository.settings.provider == ModelProvider.auto,
    );

    final response = await router.complete(
      const InferenceRequest(systemPrompt: '', prompt: 'student prompt'),
    );

    expect(response.route, InferenceRoute.liteRtLmLocal);
    expect(response.text, 'LiteRT answer.');
  });
}

class _FakeLiteRtRuntime implements FlutterLiteRtRuntime {
  _FakeLiteRtRuntime({this.response = ''});

  final String response;
  List<InferenceAttachment> lastAttachments = const [];

  @override
  Future<void> cancel() async {}

  @override
  Future<String> complete({
    required String modelPath,
    required String prompt,
    String systemPrompt = '',
    List<InferenceAttachment> attachments = const [],
  }) async {
    lastAttachments = attachments;
    return response;
  }

  @override
  Stream<String> stream({
    required String modelPath,
    required String prompt,
    String systemPrompt = '',
    List<InferenceAttachment> attachments = const [],
  }) async* {
    lastAttachments = attachments;
    yield response;
  }

  @override
  Future<FlutterLiteRtStatus> initialize({required String modelPath}) async {
    return const FlutterLiteRtStatus(
      supported: true,
      ready: true,
      status: 'ready',
    );
  }

  @override
  Future<FlutterLiteRtStatus> status({required String modelPath}) async {
    return initialize(modelPath: modelPath);
  }
}

class _AlwaysAvailableClient implements InferenceClient {
  const _AlwaysAvailableClient();

  @override
  Future<bool> get isAvailable async => true;

  @override
  InferenceRoute get route => InferenceRoute.openRouter;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    return const InferenceResponse(
      route: InferenceRoute.openRouter,
      text: 'OpenRouter answer.',
    );
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    yield const InferenceStreamChunk(
      route: InferenceRoute.openRouter,
      textDelta: 'OpenRouter answer.',
      accumulatedText: 'OpenRouter answer.',
      done: true,
    );
  }
}
