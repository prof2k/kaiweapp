import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/services/course_edit_service.dart';
import 'package:kaiwe/domain/models/ai_edit_action.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/ai_edit.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/domain/services/learn_document.dart';

void main() {
  test('CourseEditService sends recorded voice notes as audio', () async {
    final file = File(
      '${Directory.systemTemp.path}/kaiwe-edit-${DateTime.now().microsecondsSinceEpoch}.m4a',
    );
    await file.writeAsBytes(const [1, 2, 3, 4]);
    addTearDown(() => file.delete());
    final client = _FakeInferenceClient(
      text: '',
      structured: const {
        'message': 'Done.',
        'summary': 'The result.',
        'actions': [
          {'action': 'reply_to_user', 'message': 'I used the voice note.'},
        ],
      },
    );
    final service = CourseEditService(
      router: InferenceRouter(clients: [client]),
    );

    await service.edit(
      package: buildSampleFractionsPackage(),
      instruction: 'Voice note',
      audioAssetPath: file.path,
    );

    final attachment = client.requests.single.attachments.single;
    expect(attachment.name, endsWith('.m4a'));
    expect(attachment.mimeType, 'audio/mp4');
    expect(attachment.bytes, [1, 2, 3, 4]);
  });

  test('CourseEditService rejects plain conversational prose', () async {
    final client = _FakeInferenceClient(
      text: 'Try a classroom rumour example before the grammar rule.',
      structured: const {},
    );
    final service = CourseEditService(
      router: InferenceRouter(clients: [client]),
    );

    await expectLater(
      service.edit(
        package: buildSampleFractionsPackage(),
        instruction: 'Can you provide a stronger example?',
      ),
      throwsA(isA<InferenceUnavailableException>()),
    );
    expect(client.requests, hasLength(1));
    expect(
      client.requests.first.expectedSchema?['name'],
      'kaiwe_ai_edit_action',
    );
  });

  test('CourseEditService accepts structured conversational replies', () async {
    final client = _FakeInferenceClient(
      text:
          '{"message":"Try a classroom rumour example.","summary":"Suggested a stronger example.","actions":[{"type":"suggest","summary":"Suggested a stronger example."}]}',
      structured: const {
        'message': 'Try a classroom rumour example.',
        'summary': 'Suggested a stronger example.',
        'actions': [
          {'type': 'suggest', 'summary': 'Suggested a stronger example.'},
        ],
      },
    );
    final service = CourseEditService(
      router: InferenceRouter(clients: [client]),
    );

    final result = await service.edit(
      package: buildSampleFractionsPackage(),
      instruction: 'Can you provide a stronger example?',
    );

    expect(result.response.message, contains('classroom rumour'));
    expect(result.response.actions.single.type, AiEditActionType.suggest);
  });

  test('CourseEditService normalizes structured replies', () async {
    final client = _FakeInferenceClient(
      text: '',
      structured: const {
        'message': 'Try a classroom rumour example.',
        'summary': 'The result.',
        'actions': [
          {
            'action': 'reply_to_user',
            'message': 'Try a classroom rumour example.',
          },
        ],
      },
    );
    final service = CourseEditService(
      router: InferenceRouter(clients: [client]),
    );

    final result = await service.edit(
      package: buildSampleFractionsPackage(),
      instruction: 'Can you provide a stronger example?',
    );

    expect(result.response.message, contains('classroom rumour'));
    expect(
      result.response.editActions.single.type,
      KaiweAiEditActionType.replyToUser,
    );
    expect(result.response.actions, isEmpty);
  });

  test('CourseEditService maps structured edits to patch actions', () async {
    final client = _FakeInferenceClient(
      text: '',
      structured: const {
        'message': 'Done.',
        'summary': 'The result.',
        'actions': [
          {
            'action': 'apply_edit',
            'targetId': 'fraction-highlight',
            'targetType': 'block',
            'replacementText': 'A fraction names equal parts of one whole.',
            'summary': 'Rewrote the highlight.',
          },
        ],
      },
    );
    final service = CourseEditService(
      router: InferenceRouter(clients: [client]),
    );

    final result = await service.edit(
      package: buildSampleFractionsPackage(),
      instruction: 'Rewrite the highlight.',
    );

    expect(
      result.response.editActions.single.type,
      KaiweAiEditActionType.applyEdit,
    );
    expect(result.response.actions.single.type, AiEditActionType.replace);
    expect(result.response.actions.single.targetId, 'fraction-highlight');
  });

  test('CourseEditService accepts temporary lesson-plan block ids', () async {
    final client = _FakeInferenceClient(
      text: '',
      structured: const {
        'message': 'Done.',
        'summary': 'The result.',
        'actions': [
          {
            'action': 'apply_edit',
            'targetId': 'lesson-plan-objective-1',
            'targetType': 'block',
            'replacementText':
                'Compare halves and quarters using classroom objects.',
            'summary': 'Made the objective concrete.',
          },
        ],
      },
    );
    final service = CourseEditService(
      router: InferenceRouter(clients: [client]),
    );
    final source = buildSampleFractionsPackage();
    final package = source.copyWith(
      course: source.course.copyWith(
        lessons: const [
          LessonDraft(
            id: 'lesson-plan-document',
            title: 'Lesson Plan',
            blocks: [
              LessonBlock(
                id: 'lesson-plan-objective-1',
                type: LessonBlockType.bulletList,
                text: 'Compare halves and quarters.',
              ),
            ],
          ),
        ],
      ),
    );

    final result = await service.edit(
      package: package,
      instruction: 'Make this objective concrete.',
      target: const KaiweAiEditTarget(
        kind: KaiweAiEditTargetKind.lesson,
        label: 'Lesson Plan',
        lessonId: 'lesson-plan-document',
        markdown: '- Compare halves and quarters.',
        markdownBlocks: [
          KaiweAiMarkdownBlockContext(
            id: 'lesson-plan-objective-1',
            type: 'bulletList',
            start: 0,
            end: 31,
            text: '- Compare halves and quarters.',
          ),
        ],
      ),
    );

    expect(result.response.actions, hasLength(1));
    expect(result.response.actions.single.targetId, 'lesson-plan-objective-1');
    expect(
      client.requests.single.context['contextualTarget'].toString(),
      contains('lesson-plan-objective-1'),
    );
  });

  test('CourseEditService maps structured JSON to a patch action', () async {
    final client = _FakeInferenceClient(
      text: '',
      structured: const {
        'message': 'Done.',
        'summary': 'Rewrote the highlight.',
        'actions': [
          {
            'action': 'apply_edit',
            'targetId': 'fraction-highlight',
            'targetType': 'block',
            'replacementText': 'A fraction names equal parts of one whole.',
            'summary': 'Rewrote the highlight.',
          },
        ],
      },
    );
    final service = CourseEditService(
      router: InferenceRouter(clients: [client]),
    );

    final result = await service.edit(
      package: buildSampleFractionsPackage(),
      instruction: 'Rewrite the highlight.',
    );

    expect(
      result.response.editActions.single.type,
      KaiweAiEditActionType.applyEdit,
    );
    expect(result.response.actions.single.type, AiEditActionType.replace);
  });

  test(
    'CourseEditService binds an omitted id to the exact block target',
    () async {
      final client = _FakeInferenceClient(
        text: '',
        structured: const {
          'message': 'Done.',
          'summary': 'Clarified the selected explanation.',
          'actions': [
            {
              'action': 'apply_edit',
              'targetType': 'block',
              'replacementText':
                  'A fraction names equal parts of one whole, like sharing one orange equally.',
              'summary': 'Clarified the selected explanation.',
            },
          ],
        },
      );
      final service = CourseEditService(
        router: InferenceRouter(clients: [client]),
      );

      final result = await service.edit(
        package: buildSampleFractionsPackage(),
        instruction: 'Make this selected explanation clearer.',
        target: const KaiweAiEditTarget(
          kind: KaiweAiEditTargetKind.block,
          label: 'Fraction highlight',
          lessonId: 'fractions-basics',
          blockId: 'fraction-highlight',
          context: 'A fraction names equal parts.',
        ),
      );

      expect(result.response.actions, hasLength(1));
      expect(result.response.actions.single.type, AiEditActionType.replace);
      expect(result.response.actions.single.targetId, 'fraction-highlight');
    },
  );

  test('CourseEditService ignores invalid structured edit targets', () async {
    final client = _FakeInferenceClient(
      text: '',
      structured: const {
        'message': 'Done.',
        'summary': 'The result.',
        'actions': [
          {
            'action': 'apply_edit',
            'targetId': 'missing-block',
            'targetType': 'block',
            'replacementText': 'This should not apply.',
            'summary': 'Invalid edit.',
          },
        ],
      },
    );
    final service = CourseEditService(
      router: InferenceRouter(clients: [client]),
    );

    final result = await service.edit(
      package: buildSampleFractionsPackage(),
      instruction: 'Rewrite a missing block.',
    );

    expect(
      result.response.editActions.single.type,
      KaiweAiEditActionType.applyEdit,
    );
    expect(result.response.actions, isEmpty);
  });

  test('CourseEditService keeps structured edit actions', () async {
    final client = _FakeInferenceClient(
      text:
          '{"message":"Done","actions":[{"type":"append","targetId":"fraction-highlight","value":"Use equal parts."}]}',
      structured: const {
        'message': 'Done',
        'summary': 'Added note.',
        'actions': [
          {
            'type': 'append',
            'summary': 'Added note.',
            'targetId': 'fraction-highlight',
            'value': 'Use equal parts.',
          },
        ],
      },
    );
    final service = CourseEditService(
      router: InferenceRouter(clients: [client]),
    );

    final result = await service.edit(
      package: buildSampleFractionsPackage(),
      instruction: 'Add a note.',
    );

    expect(result.response.message, 'Done');
    expect(result.response.actions.single.type, AiEditActionType.append);
  });

  test('CourseEditService sends edit prompt and granular context', () async {
    final client = _FakeInferenceClient(
      text:
          '{"message":"Done","summary":"No change.","actions":[{"type":"no_action","summary":"No change."}]}',
      structured: const {
        'message': 'Done',
        'summary': 'No change.',
        'actions': [
          {'type': 'no_action', 'summary': 'No change.'},
        ],
      },
    );
    final service = CourseEditService(
      router: InferenceRouter(clients: [client]),
    );

    final package = LearnDocument.fromPackage(
      buildSampleFractionsPackage(),
    ).toLearnPackage();
    final lesson = package.course.lessons.last;
    final block = lesson.blocks.firstWhere((block) => block.text != null);
    await service.edit(
      package: package,
      instruction: 'Refine this section.',
      target: KaiweAiEditTarget(
        kind: KaiweAiEditTargetKind.lesson,
        label: 'Lesson Plan',
        lessonId: lesson.id,
        blockId: block.id,
        markdown: '## Teaching Sequence\n\nUse a pizza example.',
        markdownBlocks: [
          KaiweAiMarkdownBlockContext(
            id: block.id,
            type: 'highlight',
            start: 0,
            end: 42,
            text: '## Teaching Sequence\n\nUse a pizza example.',
          ),
        ],
      ),
    );

    final request = client.requests.single;
    expect(request.purpose, 'ai_edit');
    expect(
      request.context['contextualTarget'].toString(),
      contains('markdownBlocks'),
    );
    expect(request.context['contextualTarget'].toString(), contains(block.id));
    expect(request.context, isNot(contains('courseJson')));
  });
}

class _FakeInferenceClient implements InferenceClient {
  _FakeInferenceClient({required this.text, required this.structured});

  final String text;
  final Map<String, Object?> structured;
  final List<InferenceRequest> requests = [];

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    requests.add(request);
    return InferenceResponse(route: route, text: text, structured: structured);
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) {
    throw UnimplementedError();
  }
}
