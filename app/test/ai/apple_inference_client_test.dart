import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/apple_inference_client.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';

void main() {
  const request = InferenceRequest(
    systemPrompt: '',
    prompt: 'Explain gravity.',
  );

  test(
    'keeps supported requests on Apple Intelligence when cloud is allowed',
    () async {
      final client = AppleInferenceClient(
        systemModel: const _Model(InferenceRoute.appleFoundationModels),
        downloadedModel: const _Model(InferenceRoute.liteRtLmLocal),
        cloudModel: const _Model(InferenceRoute.firebaseAI),
      );

      expect(
        (await client.complete(request)).route,
        InferenceRoute.appleFoundationModels,
      );
      expect(
        (await client.completeStream(request).last).route,
        InferenceRoute.appleFoundationModels,
      );
    },
  );

  test(
    'uses downloaded Gemma for media unsupported by the system model',
    () async {
      final client = AppleInferenceClient(
        systemModel: const _Model(InferenceRoute.appleFoundationModels),
        downloadedModel: const _Model(InferenceRoute.liteRtLmLocal),
        cloudModel: const _Model(InferenceRoute.firebaseAI),
      );

      final result = await client.complete(
        const InferenceRequest(
          systemPrompt: '',
          prompt: 'Describe the image.',
          attachments: [
            InferenceAttachment(
              name: 'image.png',
              mimeType: 'image/png',
              bytes: [0],
            ),
          ],
        ),
      );
      expect(result.route, InferenceRoute.liteRtLmLocal);
    },
  );

  test(
    'falls back to Firebase only while cloud is available and permitted',
    () async {
      var allowCloud = false;
      final client = AppleInferenceClient(
        systemModel: const _Model(
          InferenceRoute.appleFoundationModels,
          fails: true,
        ),
        downloadedModel: _Model(
          InferenceRoute.liteRtLmLocal,
          available: () => false,
        ),
        cloudModel: _Model(
          InferenceRoute.firebaseAI,
          available: () => allowCloud,
        ),
      );

      await expectLater(
        client.complete(request),
        throwsA(isA<InferenceUnavailableException>()),
      );
      allowCloud = true;
      expect((await client.complete(request)).route, InferenceRoute.firebaseAI);
      expect(
        (await client.completeStream(request).last).route,
        InferenceRoute.firebaseAI,
      );
    },
  );

  test(
    'surfaces an interrupted stream instead of mixing model responses',
    () async {
      final client = AppleInferenceClient(
        systemModel: const _Model(
          InferenceRoute.appleFoundationModels,
          fails: true,
          startsStreamingBeforeFailure: true,
        ),
        downloadedModel: const _Model(InferenceRoute.liteRtLmLocal),
        cloudModel: const _Model(InferenceRoute.firebaseAI),
      );

      await expectLater(
        client.completeStream(request),
        emitsInOrder([
          isA<InferenceStreamChunk>().having(
            (chunk) => chunk.route,
            'route',
            InferenceRoute.appleFoundationModels,
          ),
          emitsError(isA<InferenceUnavailableException>()),
          emitsDone,
        ]),
      );
    },
  );
}

class _Model implements InferenceClient {
  const _Model(
    this.route, {
    this.available,
    this.fails = false,
    this.startsStreamingBeforeFailure = false,
  });

  @override
  final InferenceRoute route;
  final bool Function()? available;
  final bool fails;
  final bool startsStreamingBeforeFailure;

  @override
  Future<bool> get isAvailable async => available?.call() ?? true;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    if (fails) throw const InferenceUnavailableException('Model unavailable.');
    return InferenceResponse(route: route, text: 'Response');
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    if (!fails || startsStreamingBeforeFailure) {
      yield InferenceStreamChunk(
        route: route,
        textDelta: 'Response',
        accumulatedText: 'Response',
        done: !fails,
      );
    }
    if (fails) throw const InferenceUnavailableException('Model unavailable.');
  }
}
