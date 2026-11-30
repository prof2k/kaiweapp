import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/services/tutor_service.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';

void main() {
  test(
    'TutorService fails honestly when no real inference backend is configured',
    () async {
      const service = TutorService(router: InferenceRouter(clients: []));
      final package = buildSampleFractionsPackage();
      final multipleChoice = package.course.lessons.last.blocks.firstWhere(
        (block) => block.type == LessonBlockType.multipleChoice,
      );

      expect(
        () => service.evaluate(
          block: multipleChoice,
          selectedIndex: multipleChoice.question!.correctIndex,
        ),
        throwsA(isA<InferenceUnavailableException>()),
      );
    },
  );

  test(
    'TutorService sends the original prompt, student answer, rubric, and lesson context',
    () async {
      final client = _CapturingInferenceClient(
        structured: const {
          'message': 'Review what makes the parts equal.',
          'correct': false,
        },
      );
      final service = TutorService(router: InferenceRouter(clients: [client]));
      const block = LessonBlock(
        id: 'fraction-explanation',
        type: LessonBlockType.textInput,
        prompt: 'Explain why one half is larger than one quarter.',
      );

      final feedback = await service.evaluate(
        block: block,
        textAnswer: 'Because it has a two in it.',
        assessmentContext: const {
          'courseTitle': 'Fractions',
          'lessonTitle': 'Comparing equal parts',
          'courseObjectives': ['Compare unit fractions'],
          'lessonContext': {
            'explanation':
                'For the same whole, fewer equal parts make each part larger.',
          },
        },
      );

      final request = client.lastRequest!;
      expect(
        request.prompt,
        contains('Explain why one half is larger than one quarter.'),
      );
      expect(request.prompt, contains('Because it has a two in it.'));
      expect(request.prompt, isNot('Because it has a two in it.'));
      expect(
        request.context['assessmentPrompt'],
        'Explain why one half is larger than one quarter.',
      );
      expect(request.context['studentAnswer'], 'Because it has a two in it.');
      expect(request.context['lessonTitle'], 'Comparing equal parts');
      expect(request.context['lessonContext'], isA<Map<String, Object?>>());
      expect(request.context['rubric'], isA<Map<String, Object?>>());
      expect(request.expectedSchema?['name'], 'tutor_feedback');
      expect(feedback.correct, isFalse);
      expect(feedback.message, 'Review what makes the parts equal.');
    },
  );

  test(
    'TutorService forwards real student media bytes for evaluation',
    () async {
      final client = _CapturingInferenceClient(
        structured: const {
          'message': 'The diagram is correctly labeled.',
          'correct': true,
        },
      );
      final service = TutorService(router: InferenceRouter(clients: [client]));
      const block = LessonBlock(
        id: 'diagram-answer',
        type: LessonBlockType.imageResponse,
        prompt: 'Label the numerator and denominator.',
      );
      const attachment = InferenceAttachment(
        name: 'diagram.png',
        mimeType: 'image/png',
        bytes: [137, 80, 78, 71],
      );

      final feedback = await service.evaluate(
        block: block,
        attachments: const [attachment],
      );

      expect(client.lastRequest?.attachments, const [attachment]);
      expect(client.lastRequest?.prompt, contains('attached student media'));
      expect(feedback.correct, isTrue);
    },
  );
}

class _CapturingInferenceClient implements InferenceClient {
  _CapturingInferenceClient({required this.structured});

  final Map<String, Object?> structured;
  InferenceRequest? lastRequest;

  @override
  Future<bool> get isAvailable async => true;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    lastRequest = request;
    return InferenceResponse(
      route: route,
      text: '{"message":"fallback","correct":false}',
      structured: structured,
    );
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) {
    throw UnimplementedError();
  }
}
