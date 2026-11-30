import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/apple_inference_client.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_policy.dart';

const _tutor = InferenceRequest(
  systemPrompt: 'Help with a lesson.',
  prompt: 'Explain halves.',
  purpose: 'student_tutor',
);

void main() {
  late _Model local;
  late _Model cloud;
  late bool allowCloud;
  late AppleInferenceClient client;

  setUp(() {
    local = _Model(InferenceRoute.appleFoundationModels);
    cloud = _Model(InferenceRoute.firebaseAI);
    allowCloud = true;
    client = AppleInferenceClient(
      systemModel: local,
      cloudModel: cloud,
      allowCloud: () => allowCloud,
    );
  });

  test(
    'short tutor, assessment, and edit requests prefer the device',
    () async {
      for (final purpose in ['student_tutor', 'tutor_assessment', 'ai_edit']) {
        final result = await client.complete(
          InferenceRequest(
            systemPrompt: 'Help with a lesson.',
            prompt: 'Explain halves.',
            purpose: purpose,
          ),
        );
        expect(result.route.label, 'On-device');
      }
      expect(cloud.calls, 0);
    },
  );

  test('cloud-only tasks route directly to Firebase', () async {
    final requests = [
      const InferenceRequest(
        systemPrompt: 'Design a course.',
        prompt: 'Generate a lesson plan.',
        purpose: 'generate_lesson_plan',
      ),
      const InferenceRequest(
        systemPrompt: 'Help with a lesson.',
        prompt: 'Describe this image.',
        purpose: 'student_tutor',
        attachments: [
          InferenceAttachment(
            name: 'photo.jpg',
            mimeType: 'image/jpeg',
            bytes: [1],
          ),
        ],
      ),
      InferenceRequest(
        systemPrompt: 'Help with a lesson.',
        prompt: 'Explain halves.',
        purpose: 'student_tutor',
        context: {'lesson': List.filled(9000, 'x').join()},
      ),
    ];
    for (final request in requests) {
      final result = await client.complete(request);
      expect(result.route.label, 'Cloud');
    }
    expect(local.calls, 0);
  });

  test(
    'cloud disabled blocks cloud-only work and preserves local tutoring',
    () async {
      allowCloud = false;
      await expectLater(
        client.complete(
          const InferenceRequest(
            systemPrompt: 'Design a course.',
            prompt: 'Generate a lesson plan.',
            purpose: 'generate_lesson_plan',
          ),
        ),
        throwsA(
          isA<InferenceUnavailableException>().having(
            (error) => error.message,
            'message',
            cloudRequiredMessage,
          ),
        ),
      );
      expect((await client.complete(_tutor)).route, local.route);
      expect(cloud.calls, 0);
    },
  );

  test('unavailable or failing local model falls back once', () async {
    local.available = false;
    expect((await client.complete(_tutor)).route, cloud.route);
    expect(local.calls, 0);

    local.available = true;
    local.error = const InferenceUnavailableException('The model is busy.');
    expect((await client.complete(_tutor)).route, cloud.route);
    expect(local.calls, 1);
    expect(cloud.calls, 2);
  });

  test(
    'invalid local structured output retries in the cloud only once',
    () async {
      cloud.data = {'correct': true};
      final request = InferenceRequest(
        systemPrompt: 'Check a response.',
        prompt: 'One half.',
        purpose: 'tutor_assessment',
        expectedSchema: const {'schema': {}},
        validateStructured: (data) => data['correct'] is bool,
      );
      final chunks = await client.completeStream(request).toList();
      expect(chunks.last.route, cloud.route);
      expect(chunks.last.structured, {'correct': true});
      expect(chunks.where((chunk) => chunk.done), hasLength(1));
      expect(local.calls, 1);
      expect(cloud.calls, 1);

      allowCloud = false;
      await expectLater(
        client.complete(request),
        throwsA(isA<InvalidInferenceResponseException>()),
      );
      expect(cloud.calls, 1);
    },
  );

  test('device failure before any token streams cloud immediately', () async {
    local.error = const InferenceUnavailableException('The model is busy.');
    cloud.partial = 'Cloud draft.';
    final chunks = await client.completeStream(_tutor).toList();
    expect(chunks.map((chunk) => chunk.route.label), ['Cloud', 'Cloud']);
    expect(chunks.first.accumulatedText, 'Cloud draft.');
    expect(chunks.any((chunk) => chunk.continuingInCloud), isFalse);
  });

  test(
    'mid-stream failure announces cloud continuation and resets text',
    () async {
      local.partial = 'Local draft.';
      local.error = const InferenceUnavailableException('The model is busy.');
      cloud.partial = 'Cloud draft.';
      final chunks = await client.completeStream(_tutor).toList();
      expect(chunks.map((chunk) => chunk.accumulatedText), [
        'Local draft.',
        '',
        'Cloud draft.',
        'A result.',
      ]);
      expect(chunks[1].continuingInCloud, isTrue);
      expect(chunks[2].route, cloud.route);
    },
  );

  test('cancellation never triggers cloud fallback', () async {
    local.error = const InferenceCancelledException('Stopped.');
    await expectLater(
      client.complete(_tutor),
      throwsA(isA<InferenceCancelledException>()),
    );
    expect(cloud.calls, 0);
  });
}

class _Model implements InferenceClient {
  _Model(this.route);

  @override
  final InferenceRoute route;
  bool available = true;
  Exception? error;
  String? partial;
  int calls = 0;
  Map<String, Object?> data = const {};

  @override
  Future<bool> get isAvailable async => available;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    calls++;
    if (error case final failure?) throw failure;
    return InferenceResponse(route: route, text: 'A result.', structured: data);
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    if (partial case final text?) {
      yield InferenceStreamChunk(
        route: route,
        textDelta: text,
        accumulatedText: text,
      );
    }
    final result = await complete(request);
    yield InferenceStreamChunk(
      route: route,
      textDelta: result.text,
      accumulatedText: result.text,
      structured: result.structured,
      done: true,
    );
  }
}
