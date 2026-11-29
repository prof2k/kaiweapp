import 'dart:io';

import 'package:flutter_gemma/flutter_gemma.dart' as gemma;
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/flutter_gemma_local_client.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:kaiwe/data/services/model_artifact_integrity_service.dart';

void main() {
  test(
    'plugin runtime initializes only after a local model is selected',
    () async {
      var initializeCalls = 0;
      final runtime = PluginFlutterGemmaLocalRuntime(
        initializePlugin: () async {
          initializeCalls += 1;
          throw StateError('LiteRT should remain idle.');
        },
      );

      final status = await runtime.prepareModel(
        modelPath: '',
        modelType: gemma.ModelType.gemmaIt,
        fileType: gemma.ModelFileType.litertlm,
        maxTokens: 4096,
        supportImage: false,
        supportAudio: false,
      );

      expect(status.status, 'not_configured');
      expect(initializeCalls, 0);
    },
  );

  test(
    'plugin initialization failure is contained by the local runtime',
    () async {
      var initializeCalls = 0;
      final runtime = PluginFlutterGemmaLocalRuntime(
        initializePlugin: () async {
          initializeCalls += 1;
          throw StateError('LiteRT plugin unavailable.');
        },
        platformSupportCheck: () async => null,
      );

      final status = await runtime.prepareModel(
        modelPath: '/tmp/gemma.litertlm',
        modelType: gemma.ModelType.gemmaIt,
        fileType: gemma.ModelFileType.litertlm,
        maxTokens: 4096,
        supportImage: false,
        supportAudio: false,
      );

      expect(status.ready, isFalse);
      expect(status.status, 'failed');
      expect(status.message, contains('LiteRT plugin unavailable.'));
      expect(initializeCalls, 1);
    },
  );

  test('plugin runtime rejects an unsupported platform before loading', () async {
    var initializeCalls = 0;
    final runtime = PluginFlutterGemmaLocalRuntime(
      initializePlugin: () async => initializeCalls += 1,
      platformSupportCheck: () async => const FlutterGemmaLocalStatus(
        ready: false,
        status: 'unsupported',
        message:
            'Local Gemma requires Apple silicon and macOS 15 or later. OpenRouter remains available.',
      ),
    );

    final status = await runtime.prepareModel(
      modelPath: '/tmp/gemma.litertlm',
      modelType: gemma.ModelType.gemma4,
      fileType: gemma.ModelFileType.litertlm,
      maxTokens: 4096,
      supportImage: false,
      supportAudio: false,
    );

    expect(status.ready, isFalse);
    expect(status.status, 'unsupported');
    expect(status.message, contains('OpenRouter remains available'));
    expect(initializeCalls, 0);
  });

  test(
    'plugin runtime rejects a corrupted pinned model before loading',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'kaiwe-local-model-integrity-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final model = File('${directory.path}/gemma-4-e2b-it.litertlm');
      await model.writeAsBytes(const [1, 2, 3, 4]);
      var initializeCalls = 0;
      final runtime = PluginFlutterGemmaLocalRuntime(
        initializePlugin: () async => initializeCalls += 1,
        platformSupportCheck: () async => null,
        integrityService: const ModelArtifactIntegrityService(
          manifests: {
            'gemma-4-e2b': ModelArtifactManifest(
              byteLength: 4,
              sha256:
                  '0000000000000000000000000000000000000000000000000000000000000000',
            ),
          },
        ),
      );

      final status = await runtime.prepareModel(
        modelPath: model.path,
        modelType: gemma.ModelType.gemma4,
        fileType: gemma.ModelFileType.litertlm,
        maxTokens: 4096,
        supportImage: false,
        supportAudio: false,
      );

      expect(status.ready, isFalse);
      expect(status.message, contains('SHA-256'));
      expect(initializeCalls, 0);
    },
  );

  test(
    'Flutter Gemma adapter reports unavailable without a model path',
    () async {
      final repository = ModelRuntimeSettingsRepository();
      final client = FlutterGemmaLocalClient(
        settingsRepository: repository,
        runtime: _FakeFlutterGemmaRuntime(),
      );

      expect(await client.isAvailable, isFalse);
      expect(
        () => client.complete(
          const InferenceRequest(systemPrompt: '', prompt: 'Help me.'),
        ),
        throwsA(isA<InferenceUnavailableException>()),
      );
    },
  );

  test('Flutter Gemma adapter returns local generated text', () async {
    final repository = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.liteRtLm,
          selectedModelId: 'gemma-4-e2b',
          liteRtModelPath: '/tmp/gemma.litertlm',
        ),
      ),
    );
    final runtime = _FakeFlutterGemmaRuntime(
      completion: const FlutterGemmaLocalCompletion(
        text: '{"message":"Local lesson answer."}',
      ),
    );
    final client = FlutterGemmaLocalClient(
      settingsRepository: repository,
      runtime: runtime,
    );

    final response = await client.complete(
      const InferenceRequest(
        systemPrompt: 'Design lessons.',
        prompt: 'Create a fractions note.',
        context: {'lesson': 'fractions'},
        expectedSchema: {'kind': 'kaiwe_test'},
      ),
    );

    expect(response.route, InferenceRoute.liteRtLmLocal);
    expect(response.structured['message'], 'Local lesson answer.');
    expect(runtime.lastModelType, gemma.ModelType.gemma4);
    expect(runtime.lastFileType, gemma.ModelFileType.litertlm);
    expect(runtime.lastPrompt, contains('Kaiwe lesson context:'));
    expect(runtime.lastPrompt, contains('Return format hint:'));
  });

  test('browser model URLs preserve the LiteRT-LM file type', () async {
    final repository = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.liteRtLm,
          selectedModelId: 'gemma-4-e2b',
          liteRtModelPath:
              'https://example.com/gemma-4-e2b.litertlm?download=true',
        ),
      ),
    );
    final runtime = _FakeFlutterGemmaRuntime(
      completion: const FlutterGemmaLocalCompletion(text: 'Local answer.'),
    );
    final client = FlutterGemmaLocalClient(
      settingsRepository: repository,
      runtime: runtime,
    );

    await client.complete(
      const InferenceRequest(systemPrompt: '', prompt: 'Help me.'),
    );

    expect(runtime.lastFileType, gemma.ModelFileType.litertlm);
  });

  test('Flutter Gemma retries generation once with the CPU fallback', () async {
    final repository = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.liteRtLm,
          selectedModelId: 'gemma-4-e2b',
          liteRtModelPath: '/tmp/gemma.litertlm',
        ),
      ),
    );
    final runtime = _RecoveringFlutterGemmaRuntime();
    final client = FlutterGemmaLocalClient(
      settingsRepository: repository,
      runtime: runtime,
    );

    final response = await client.complete(
      const InferenceRequest(systemPrompt: '', prompt: 'Help me.'),
    );

    expect(response.text, 'CPU answer.');
    expect(runtime.completeCalls, 2);
    expect(runtime.recoveryCalls, 1);
  });

  test('local course prompts do not duplicate their JSON schema', () async {
    final repository = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.liteRtLm,
          selectedModelId: 'gemma-4-e2b',
          liteRtModelPath: '/tmp/gemma.litertlm',
        ),
      ),
    );
    final runtime = _FakeFlutterGemmaRuntime(
      completion: const FlutterGemmaLocalCompletion(text: '{}'),
    );
    final client = FlutterGemmaLocalClient(
      settingsRepository: repository,
      runtime: runtime,
    );

    await client.complete(
      const InferenceRequest(
        systemPrompt: 'Design lessons.',
        prompt: 'Return JSON with title and content.',
        expectedSchema: {'name': 'kaiwe_lesson_plan'},
        purpose: 'generate_lesson_plan',
      ),
    );

    expect(runtime.lastPrompt, contains('Return JSON with title and content.'));
    expect(runtime.lastPrompt, isNot(contains('Return format hint:')));
    expect(runtime.lastPrompt, isNot(contains('kaiwe_lesson_plan')));
  });

  test('Flutter Gemma adapter forwards media attachments and tools', () async {
    final repository = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.liteRtLm,
          liteRtModelPath: '/tmp/gemma.litertlm',
        ),
      ),
    );
    final runtime = _FakeFlutterGemmaRuntime(
      completion: const FlutterGemmaLocalCompletion(
        text: '',
        toolCalls: [
          InferenceToolCall(
            name: 'reply_to_user',
            arguments: {'message': 'Ok'},
          ),
        ],
      ),
    );
    final client = FlutterGemmaLocalClient(
      settingsRepository: repository,
      runtime: runtime,
    );

    final response = await client.complete(
      const InferenceRequest(
        systemPrompt: 'Edit lessons.',
        prompt: 'Improve this block.',
        attachments: [
          InferenceAttachment(
            name: 'source.png',
            mimeType: 'image/png',
            bytes: [1, 2, 3],
          ),
          InferenceAttachment(
            name: 'voice.m4a',
            mimeType: 'audio/mp4',
            bytes: [4, 5, 6],
          ),
        ],
        tools: [
          InferenceTool(
            name: 'reply_to_user',
            description: 'Reply to the teacher',
            parameters: {'type': 'object'},
          ),
        ],
        toolChoice: 'auto',
      ),
    );

    expect(response.toolCalls.single.name, 'reply_to_user');
    expect(runtime.lastSupportImage, isTrue);
    expect(runtime.lastSupportAudio, isTrue);
    expect(runtime.lastAttachments.map((attachment) => attachment.name), [
      'source.png',
      'voice.m4a',
    ]);
    expect(runtime.lastTools.single.name, 'reply_to_user');
  });

  test('router selects Flutter Gemma local without falling back', () async {
    final repository = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.liteRtLm,
          liteRtModelPath: '/tmp/gemma.litertlm',
        ),
      ),
    );
    final local = FlutterGemmaLocalClient(
      settingsRepository: repository,
      runtime: _FakeFlutterGemmaRuntime(
        completion: const FlutterGemmaLocalCompletion(text: 'Local answer.'),
      ),
    );
    final router = InferenceRouter(
      clients: [local, const _AlwaysAvailableClient()],
      preferredRoute: () => repository.settings.provider.route,
      allowFallback: () => repository.settings.provider == ModelProvider.auto,
    );

    final response = await router.complete(
      const InferenceRequest(systemPrompt: '', prompt: 'student prompt'),
    );

    expect(response.route, InferenceRoute.liteRtLmLocal);
    expect(response.text, 'Local answer.');
  });

  test('router preserves an explicitly selected local load failure', () async {
    final repository = ModelRuntimeSettingsRepository(
      store: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.liteRtLm,
          liteRtModelPath: '/tmp/gemma.litertlm',
        ),
      ),
    );
    final router = InferenceRouter(
      clients: [
        FlutterGemmaLocalClient(
          settingsRepository: repository,
          runtime: _FakeFlutterGemmaRuntime(
            status: const FlutterGemmaLocalStatus(
              ready: false,
              status: 'failed',
              message: 'GPU engine creation failed for the selected model.',
            ),
          ),
        ),
      ],
      preferredRoute: () => repository.settings.provider.route,
      allowFallback: () => false,
    );

    await expectLater(
      router.complete(
        const InferenceRequest(systemPrompt: '', prompt: 'student prompt'),
      ),
      throwsA(
        isA<InferenceUnavailableException>().having(
          (error) => error.message,
          'message',
          contains('GPU engine creation failed'),
        ),
      ),
    );
  });

  test(
    'router does not prepare Flutter Gemma when OpenRouter is selected',
    () async {
      final repository = ModelRuntimeSettingsRepository(
        store: MemoryModelRuntimeSettingsStore(
          const ModelRuntimeSettings(
            provider: ModelProvider.openRouter,
            liteRtModelPath: '/tmp/gemma.litertlm',
          ),
        ),
      );
      final runtime = _FakeFlutterGemmaRuntime();
      final router = InferenceRouter(
        clients: [
          FlutterGemmaLocalClient(
            settingsRepository: repository,
            runtime: runtime,
          ),
          const _AlwaysAvailableClient(),
        ],
        preferredRoute: () => repository.settings.provider.route,
        allowFallback: () => false,
      );

      final response = await router.complete(
        const InferenceRequest(systemPrompt: '', prompt: 'student prompt'),
      );

      expect(response.route, InferenceRoute.openRouter);
      expect(runtime.prepareCalls, 0);
    },
  );
}

class _FakeFlutterGemmaRuntime implements FlutterGemmaLocalRuntime {
  _FakeFlutterGemmaRuntime({
    this.completion = const FlutterGemmaLocalCompletion(text: ''),
    this.status = const FlutterGemmaLocalStatus(
      ready: true,
      status: 'ready',
      message: 'Ready.',
    ),
  });

  final FlutterGemmaLocalCompletion completion;
  final FlutterGemmaLocalStatus status;
  gemma.ModelType? lastModelType;
  gemma.ModelFileType? lastFileType;
  String? lastPrompt;
  bool lastSupportImage = false;
  bool lastSupportAudio = false;
  int prepareCalls = 0;
  List<InferenceAttachment> lastAttachments = const [];
  List<InferenceTool> lastTools = const [];

  @override
  Future<void> cancel() async {}

  @override
  Future<FlutterGemmaLocalCompletion> complete({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required String systemPrompt,
    required String prompt,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
    required List<InferenceTool> tools,
    required String? toolChoice,
    required List<InferenceAttachment> attachments,
  }) async {
    lastModelType = modelType;
    lastFileType = fileType;
    lastPrompt = prompt;
    lastSupportImage = supportImage;
    lastSupportAudio = supportAudio;
    lastAttachments = attachments;
    lastTools = tools;
    return completion;
  }

  @override
  Future<FlutterGemmaLocalStatus> prepareModel({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
  }) async {
    prepareCalls += 1;
    lastModelType = modelType;
    lastFileType = fileType;
    return status;
  }

  @override
  Stream<FlutterGemmaLocalStreamChunk> stream({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required String systemPrompt,
    required String prompt,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
    required List<InferenceTool> tools,
    required String? toolChoice,
    required List<InferenceAttachment> attachments,
  }) async* {
    yield FlutterGemmaLocalStreamChunk(textDelta: completion.text, done: false);
    yield const FlutterGemmaLocalStreamChunk(textDelta: '', done: true);
  }
}

class _RecoveringFlutterGemmaRuntime extends _FakeFlutterGemmaRuntime
    implements FlutterGemmaLocalRecoveryRuntime {
  int completeCalls = 0;
  int recoveryCalls = 0;

  @override
  Future<FlutterGemmaLocalCompletion> complete({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required String systemPrompt,
    required String prompt,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
    required List<InferenceTool> tools,
    required String? toolChoice,
    required List<InferenceAttachment> attachments,
  }) async {
    completeCalls += 1;
    if (completeCalls == 1) throw StateError('Metal compiler service crashed');
    return const FlutterGemmaLocalCompletion(text: 'CPU answer.');
  }

  @override
  Future<FlutterGemmaLocalStatus> recoverWithCpu({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
  }) async {
    recoveryCalls += 1;
    return const FlutterGemmaLocalStatus(
      ready: true,
      status: 'ready',
      message: 'CPU fallback ready.',
    );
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
