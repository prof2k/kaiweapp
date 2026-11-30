import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/services/course_generation_service.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/domain/services/learn_validator.dart';

void main() {
  test('service timeout cancels its active inference request', () async {
    final client = _NeverCompletingInferenceClient();
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
      requestTimeout: const Duration(milliseconds: 20),
    );

    await expectLater(
      service.generateLessonPlan(
        title: 'Fractions',
        subject: 'Mathematics',
        grade: 'Primary 3',
        curriculum: 'NERDC',
        sourceMaterial: 'Teach halves with familiar objects.',
      ),
      throwsA(isA<TimeoutException>()),
    );

    expect(client.lastRequest?.cancellationToken?.isCancelled, isTrue);
  });

  test('generates lesson plan JSON through inference', () async {
    final client = _FakeInferenceClient([_lessonPlanResponse()]);
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    final plan = await service.generateLessonPlan(
      title: 'Plant Growth',
      subject: 'Basic Science',
      grade: 'Primary 5',
      curriculum: 'UBE Basic Education',
      sourceMaterial: 'Plants need sunlight, water, air, and good soil.',
    );

    expect(plan.title, 'Plant Growth');
    expect(plan.lessonPlanMarkdown, contains('Plant Needs'));
    expect(plan.overview, contains('Plant Needs'));
    expect(plan.goals, contains('Guide pupils with warm garden examples.'));
    expect(plan.submodules, hasLength(2));
    expect(plan.submodules.first['plan'], 'What Plants Need');
    expect(client.requests.single.expectsJson, isTrue);
    expect(client.requests.single.expectedSchema?['name'], 'kaiwe_lesson_plan');
    final schema = client.requests.single.expectedSchema?['schema'];
    expect(schema, isA<Map<String, Object?>>());
    final required = (schema as Map<String, Object?>)['required'];
    expect(required, contains('content'));
    expect(required, isNot(contains('lessonPlan')));
  });

  test('repairs a single-objective Kaiwe AI lesson plan', () async {
    final response = _lessonPlanResponse()
      ..['objectives'] = [
        'Students will be able to name what plants need to grow.',
      ];
    final client = _FakeInferenceClient([response]);
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    final plan = await service.generateLessonPlan(
      title: 'Plant Growth',
      subject: 'Basic Science',
      grade: 'Primary 5',
      curriculum: 'UBE Basic Education',
      sourceMaterial: 'Plants need sunlight, water, air, and good soil.',
    );

    expect(plan.objectives, hasLength(2));
    expect(
      plan.objectives.first,
      'Students will be able to name what plants need to grow.',
    );
    expect(plan.objectives.last, contains('What Plants Need'));
  });

  test('repairs useful lesson content without another inference call', () async {
    final client = _FakeInferenceClient([
      {
        'title': 'Plant Growth',
        'content':
            '## What Plants Need\n\nPlants need light and water.\n\n## Checking Plant Growth\n\nObserve a seedling each day.',
      },
    ]);
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    final plan = await service.generateLessonPlan(
      title: 'Plant Growth',
      subject: 'Basic Science',
      grade: 'Primary 5',
      curriculum: 'UBE Basic Education',
      sourceMaterial: 'Plants need sunlight, water, air, and good soil.',
    );

    expect(plan.objectives, hasLength(2));
    expect(plan.goals, isNotEmpty);
    expect(plan.submodules.map((submodule) => submodule['title']), [
      'What Plants Need',
      'Checking Plant Growth',
    ]);
    expect(client.requests, hasLength(1));
    expect(client.requests.single.purpose, 'generate_lesson_plan');
  });

  test('accepts a single-submodule Kaiwe AI lesson plan', () async {
    final response = _lessonPlanResponse()
      ..['subModules'] = ['What Plants Need'];
    final client = _FakeInferenceClient([
      response,
      _submoduleResponse('submodule-1', 'What Plants Need'),
    ]);
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    final package = await service.generate(
      title: 'Plant Growth',
      subject: 'Basic Science',
      grade: 'Primary 5',
      curriculum: 'UBE Basic Education',
      sourceMaterial: 'Plants need sunlight, water, air, and good soil.',
    );

    expect(package.course.lessons, hasLength(1));
    expect(package.course.lessons.single.title, 'What Plants Need');
  });

  test(
    'generates each planned submodule into renderable course content',
    () async {
      final client = _FakeInferenceClient([
        _lessonPlanResponse(),
        _submoduleResponse('submodule-1', 'What Plants Need'),
        _submoduleResponse('submodule-2', 'Checking Plant Growth'),
      ]);
      final service = CourseGenerationService(
        router: InferenceRouter(clients: [client]),
      );

      final package = await service.generate(
        title: 'Plant Growth',
        subject: 'Basic Science',
        grade: 'Primary 5',
        curriculum: 'UBE Basic Education',
        sourceMaterial: 'Plants need sunlight, water, air, and good soil.',
      );

      expect(package.course.title, 'Plant Growth');
      expect(package.course.lessons, hasLength(2));
      expect(
        package.course.lessons.first.blocks.map((block) => block.type),
        containsAll([
          LessonBlockType.paragraph,
          LessonBlockType.multipleChoice,
        ]),
      );
      expect(
        package.course.lessons.first.blocks.first.title,
        'What Plants Need',
      );
      expect(client.requests[1].purpose, 'generate_submodule');
      expect(client.requests[1].maxOutputTokens, 2200);
      expect(client.requests[1].expectedSchema?['name'], 'kaiwe_submodule');
      final submoduleSchema =
          client.requests[1].expectedSchema?['schema'] as Map;
      final properties = submoduleSchema['properties'] as Map;
      final content = properties['content'] as Map;
      final itemSchema = content['items'] as Map;
      final variants = itemSchema['anyOf'] as List;
      expect(
        variants.map(
          (variant) =>
              ((((variant as Map)['properties'] as Map)['type']
                  as Map)['const']),
        ),
        containsAll(['markdown', 'quiz', 'textInput']),
      );
      expect(
        const LearnValidator()
            .validate(package, level: LearnValidationLevel.preview)
            .isValid,
        isTrue,
      );
    },
  );

  test(
    'no-source flow asks Kaiwe AI to create lesson notes from metadata',
    () async {
      final client = _FakeInferenceClient([
        _lessonPlanResponse(),
        _submoduleResponse('submodule-1', 'What Plants Need'),
        _submoduleResponse('submodule-2', 'Checking Plant Growth'),
      ]);
      final service = CourseGenerationService(
        router: InferenceRouter(clients: [client]),
      );

      await service.generate(
        title: 'Plant Growth',
        subject: 'Basic Science',
        grade: 'Primary 5',
        curriculum: 'UBE Basic Education',
        sourceMaterial: '',
      );

      expect(
        client.requests.first.prompt,
        contains('No teacher notes were provided'),
      );
    },
  );

  test('streams lesson plan text until JSON is parseable', () async {
    final client = _FakeInferenceClient(
      [_lessonPlanResponse()],
      streamDeltas: [
        '{"lessonPlan":"# Plant Needs\\n\\nPlants need',
        ' sunlight.",',
      ],
    );
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    final updates = await service
        .streamLessonPlan(
          title: 'Plant Growth',
          subject: 'Basic Science',
          grade: 'Primary 5',
          curriculum: 'UBE Basic Education',
          sourceMaterial: 'Plants need sunlight.',
        )
        .toList();

    expect(updates.first.lessonPlan, isNotNull);
    expect(
      updates.first.lessonPlan!.toEditableDocument().blocks.first.title,
      'Plant Needs',
    );
    expect(updates.last.lessonPlan, isNotNull);
    expect(updates.last.lessonPlan!.submodules, hasLength(2));
  });

  test('cancelling a lesson-plan stream cancels active inference', () async {
    final client = _CancellationAwareStreamClient();
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );
    final firstUpdate = Completer<void>();

    final subscription = service
        .streamLessonPlan(
          title: 'Plant Growth',
          subject: 'Basic Science',
          grade: 'Primary 5',
          curriculum: 'UBE Basic Education',
          sourceMaterial: 'Plants need sunlight.',
        )
        .listen((_) {
          if (!firstUpdate.isCompleted) firstUpdate.complete();
        });
    await firstUpdate.future;
    await subscription.cancel().timeout(const Duration(seconds: 1));

    await client.cancellationObserved.future.timeout(
      const Duration(seconds: 1),
    );
    expect(client.lastRequest?.cancellationToken?.isCancelled, isTrue);
  });

  test('streams a single-submodule lesson plan', () async {
    final response = _lessonPlanResponse()
      ..['subModules'] = ['What Plants Need'];
    final client = _FakeInferenceClient([response]);
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    final updates = await service
        .streamLessonPlan(
          title: 'Plant Growth',
          subject: 'Basic Science',
          grade: 'Primary 5',
          curriculum: 'UBE Basic Education',
          sourceMaterial: 'Plants need sunlight.',
        )
        .toList();

    expect(updates.last.lessonPlan, isNotNull);
    expect(updates.last.lessonPlan!.submodules, hasLength(1));
  });

  test(
    'partial lesson-plan arrays stop at their own closing bracket',
    () async {
      final response = _lessonPlanResponse();
      final client = _FakeInferenceClient(
        [response],
        streamDeltas: [jsonEncode(response)],
      );
      final service = CourseGenerationService(
        router: InferenceRouter(clients: [client]),
      );

      final updates = await service
          .streamLessonPlan(
            title: 'Plant Growth',
            subject: 'Basic Science',
            grade: 'Primary 5',
            curriculum: 'UBE Basic Education',
            sourceMaterial: 'Plants need sunlight.',
          )
          .toList();

      final partial = updates.first.lessonPlan!;
      expect(partial.objectives, hasLength(2));
      expect(partial.goals, hasLength(2));
      expect(partial.submodules, hasLength(2));
    },
  );

  test('repairs useful streamed lesson content before completing', () async {
    final client = _FakeInferenceClient([
      {
        'title': 'Plant Growth',
        'content':
            '## What Plants Need\n\nPlants need light.\n\n## Checking Plant Growth\n\nObserve a seedling.',
      },
    ]);
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    final updates = await service
        .streamLessonPlan(
          title: 'Plant Growth',
          subject: 'Basic Science',
          grade: 'Primary 5',
          curriculum: 'UBE Basic Education',
          sourceMaterial: 'Plants need sunlight.',
        )
        .toList();

    expect(updates.where((update) => update.done), hasLength(1));
    expect(updates.last.done, isTrue);
    expect(updates.last.lessonPlan!.submodules, hasLength(2));
    expect(client.requests, hasLength(1));
  });

  test('streams readable submodule content before the draft completes', () async {
    final client = _FakeInferenceClient(
      [_submoduleResponse('submodule-1', 'What Plants Need')],
      streamDeltas: const [
        '{"id":"submodule-1","title":"What Plants Need","content":[{"id":"intro","type":"markdown","content":"## Start\\n\\nImagine an ugu',
        ' garden near your home."}',
      ],
    );
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    final updates = await service
        .streamSubmodule(
          lessonPlanJson: '{"title":"Plant Growth"}',
          submoduleJson: const {
            'id': 'submodule-1',
            'title': 'What Plants Need',
          },
        )
        .toList();

    expect(
      updates.any((update) => update.previewText.contains('Imagine an ugu')),
      isTrue,
    );
    expect(
      updates.any(
        (update) => update.stage == SubmoduleGenerationStage.writingLesson,
      ),
      isTrue,
    );
    expect(updates.last.lesson?.title, 'What Plants Need');
    expect(updates.last.stage, SubmoduleGenerationStage.complete);
    expect(client.requests.single.purpose, 'generate_submodule');
  });

  test('repairs duplicate block ids before publishing a submodule', () async {
    final client = _FakeInferenceClient([
      {
        'id': 'submodule-1',
        'title': 'What Plants Need',
        'content': [
          {
            'id': 'block-id',
            'type': 'markdown',
            'content': '## Sunlight\n\nPlants need light.',
            'config': null,
          },
          {
            'id': 'block-id',
            'type': 'markdown',
            'content': '## Water\n\nPlants also need water.',
            'config': null,
          },
          {
            'id': 'block-id',
            'type': 'textInput',
            'content': {'prompt': 'Name one thing a plant needs.'},
            'config': null,
          },
        ],
      },
    ]);
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    final updates = await service
        .streamSubmodule(
          lessonPlanJson: '{"title":"Plant Growth"}',
          submoduleJson: const {
            'id': 'submodule-1',
            'title': 'What Plants Need',
          },
        )
        .toList();

    final ids = updates.last.lesson!.blocks.map((block) => block.id).toList();
    expect(ids, ['block-id', 'block-id-2', 'block-id-3']);
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('renders inline markdown without replacement-token artifacts', () {
    final document = CourseLessonPlan(
      json: {
        'title': 'Mammals',
        'lessonPlan': '''
## Topic Overview

**Key characteristics**

- **Mammary glands:** Specialized glands that produce milk.
- **Hair or fur:** Provides insulation and protection.
- \$1 Already saved placeholder text.

\$1
''',
      },
    ).toEditableDocument();

    final renderedText = document.blocks
        .map((block) => block.title ?? block.text ?? '')
        .join('\n');
    expect(renderedText, isNot(contains(r'$1')));
    expect(renderedText, contains('Key characteristics'));
    expect(
      renderedText,
      contains('Mammary glands: Specialized glands that produce milk.'),
    );
    expect(renderedText, contains('Already saved placeholder text.'));
  });

  test('restores an editable lesson plan from a published course', () {
    final package = buildSampleFractionsPackage();

    final plan = CourseLessonPlan.fromCourseDraft(package.course);

    expect(plan.overview, package.course.overview);
    expect(plan.objectives, package.course.objectives);
    expect(plan.goals, [
      for (final goal in package.course.tutorGoals) goal.description,
    ]);
    expect(
      plan.submodules.map((submodule) => submodule['id']),
      package.course.lessons.map((lesson) => lesson.id),
    );
    expect(plan.toEditableDocument().blocks, isNotEmpty);
    expect(
      plan.matchingLessons(package.course.lessons),
      package.course.lessons,
    );
  });

  test('repairs malformed submodule JSON with one structured retry', () async {
    final client = _FakeInferenceClient(
      [const {}, _submoduleResponse('submodule-1', 'What Plants Need')],
      texts: const [
        '```json\n{"id":"submodule-1","content":[{"id":-2",}],}\n```',
      ],
    );
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    final lesson = await service.generateSubmodule(
      lessonPlanJson: jsonEncode(_lessonPlanResponse()),
      submoduleJson: const {'id': 'submodule-1', 'title': 'What Plants Need'},
    );

    expect(lesson.title, 'What Plants Need');
    expect(lesson.blocks, isNotEmpty);
    expect(client.requests, hasLength(2));
    expect(client.requests.first.purpose, 'generate_submodule');
    expect(client.requests.last.purpose, 'repair_submodule');
    expect(client.requests.last.prompt, contains('Malformed candidate'));
  });

  test('salvages renderable blocks when both submodule replies truncate', () async {
    const truncated =
        '{"id":"submodule-1","title":"What Plants Need","content":'
        '[{"id":"intro","type":"markdown","content":"## Start\\n\\nPlants need sunlight and water.","config":null},'
        '{"id":"quiz","type":"quiz","content":{"questions":[{"question":"What helps a plant grow?",'
        '"options":[{"text":"Sunlight"},{"text":"Closed box"}';
    final client = _FakeInferenceClient(
      [const {}, const {}],
      texts: const [truncated, truncated],
    );
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    final lesson = await service.generateSubmodule(
      lessonPlanJson: jsonEncode(_lessonPlanResponse()),
      submoduleJson: const {'id': 'submodule-1', 'title': 'What Plants Need'},
    );

    expect(lesson.title, 'What Plants Need');
    expect(
      lesson.blocks.map((block) => block.type),
      containsAll([
        LessonBlockType.paragraph,
        LessonBlockType.multipleChoice,
        LessonBlockType.textInput,
      ]),
    );
    expect(client.requests, hasLength(2));
  });

  test(
    'generates planned submodules concurrently while preserving order',
    () async {
      final client = _FakeInferenceClient([
        _submoduleResponse('submodule-1', 'What Plants Need'),
        _submoduleResponse('submodule-2', 'Checking Plant Growth'),
      ], completeDelay: const Duration(milliseconds: 30));
      final service = CourseGenerationService(
        router: InferenceRouter(clients: [client]),
      );
      final planJson = Map<String, dynamic>.from(_lessonPlanResponse())
        ..addAll(const {
          'title': 'Plant Growth',
          'subject': 'Basic Science',
          'grade': 'Primary 5',
          'curriculum': 'UBE Basic Education',
          'language': 'English',
        });

      final package = await service.generateCourseFromLessonPlan(
        CourseLessonPlan(json: planJson),
      );

      expect(client.maxConcurrentRequests, 2);
      expect(package.course.lessons.map((lesson) => lesson.title), [
        'What Plants Need',
        'Checking Plant Growth',
      ]);
    },
  );

  test(
    'caps concurrent submodule generation at the configured limit',
    () async {
      const titles = [
        'What Plants Need',
        'Sunlight and Leaves',
        'Water and Roots',
        'Healthy Soil',
        'Checking Plant Growth',
      ];
      final client = _FakeInferenceClient([
        for (var index = 0; index < titles.length; index++)
          _submoduleResponse('submodule-${index + 1}', titles[index]),
      ], completeDelay: const Duration(milliseconds: 30));
      final service = CourseGenerationService(
        router: InferenceRouter(clients: [client]),
        submoduleGenerationPolicy: const SubmoduleGenerationPolicy(
          maxConcurrentSubmodules: 2,
        ),
      );
      final planJson = Map<String, dynamic>.from(_lessonPlanResponse())
        ..addAll(const {
          'title': 'Plant Growth',
          'subject': 'Basic Science',
          'grade': 'Primary 5',
          'curriculum': 'UBE Basic Education',
          'language': 'English',
          'subModules': titles,
        });

      final package = await service.generateCourseFromLessonPlan(
        CourseLessonPlan(json: planJson),
      );

      expect(client.maxConcurrentRequests, 2);
      expect(package.course.lessons.map((lesson) => lesson.title), titles);
    },
  );

  test('round-trips reviewed lesson plan through editable blocks', () {
    final plan = CourseLessonPlan(json: _lessonPlanResponse());
    final document = plan.toEditableDocument();

    final edited = document.copyWith(
      blocks: [
        for (final block in document.blocks)
          if (block.id == 'lesson-plan-overview')
            block.copyWith(text: 'A reviewed plant lesson for Primary 5.')
          else if (block.id == 'lesson-plan-body-2')
            block.copyWith(text: 'A reviewed plant lesson for Primary 5.')
          else if (block.id == 'submodule-1-title')
            block.copyWith(text: 'Reviewed Plant Needs')
          else if (block.id != 'submodule-2-title')
            block,
      ],
    );

    final reviewed = plan.withReviewedDocument(edited);

    expect(
      reviewed.overview,
      contains('A reviewed plant lesson for Primary 5.'),
    );
    expect(reviewed.objectives, hasLength(2));
    expect(reviewed.goals, hasLength(2));
    expect(reviewed.submodules, hasLength(1));
    expect(reviewed.submodules.single['id'], 'submodule-1');
    expect(reviewed.submodules.single['title'], 'Reviewed Plant Needs');
    expect(reviewed.submodules.single['plan'], 'Reviewed Plant Needs');
  });

  test('invalid model JSON fails before replacing a package', () async {
    final client = _FakeInferenceClient([const {}, const {}]);
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    expect(
      () => service.generateLessonPlan(
        title: 'Plant Growth',
        subject: 'Basic Science',
        grade: 'Primary 5',
        curriculum: 'UBE Basic Education',
        sourceMaterial: 'Plants need sunlight.',
      ),
      throwsA(isA<CourseGenerationException>()),
    );
  });

  test('invalid model JSON error hides raw generated text', () async {
    final client = _FakeInferenceClient(
      [const {}, const {}],
      texts: const [
        'I can help, but here is prose instead of JSON.',
        'The repair also returned prose.',
      ],
    );
    final service = CourseGenerationService(
      router: InferenceRouter(clients: [client]),
    );

    expect(
      () => service.generateLessonPlan(
        title: 'Plant Growth',
        subject: 'Basic Science',
        grade: 'Primary 5',
        curriculum: 'UBE Basic Education',
        sourceMaterial: 'Plants need sunlight.',
      ),
      throwsA(
        isA<CourseGenerationException>().having(
          (error) => error.message,
          'message',
          allOf(contains('lesson plan JSON'), isNot(contains('I can help'))),
        ),
      ),
    );
  });
}

class _NeverCompletingInferenceClient implements InferenceClient {
  InferenceRequest? lastRequest;

  @override
  Future<bool> get isAvailable async => true;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) {
    lastRequest = request;
    return Completer<InferenceResponse>().future;
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) {
    lastRequest = request;
    return const Stream<InferenceStreamChunk>.empty();
  }
}

class _CancellationAwareStreamClient implements InferenceClient {
  final cancellationObserved = Completer<void>();
  InferenceRequest? lastRequest;

  @override
  Future<bool> get isAvailable async => true;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) {
    throw StateError('This client only supports streaming.');
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    lastRequest = request;
    unawaited(
      request.cancellationToken!.whenCancelled.then((_) {
        if (!cancellationObserved.isCompleted) cancellationObserved.complete();
      }),
    );
    yield InferenceStreamChunk(
      route: route,
      textDelta: '{}',
      accumulatedText: '{}',
      structured: _lessonPlanResponse(),
    );
    await request.cancellationToken!.whenCancelled;
  }
}

class _FakeInferenceClient implements InferenceClient {
  _FakeInferenceClient(
    this.responses, {
    this.texts = const [],
    this.streamDeltas = const [],
    this.completeDelay = Duration.zero,
  });

  final List<Map<String, Object?>> responses;
  final List<String> texts;
  final List<String> streamDeltas;
  final Duration completeDelay;
  final List<InferenceRequest> requests = [];
  int activeRequests = 0;
  int maxConcurrentRequests = 0;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    requests.add(request);
    final structured = responses.removeAt(0);
    final responseIndex = requests.length - 1;
    activeRequests++;
    if (activeRequests > maxConcurrentRequests) {
      maxConcurrentRequests = activeRequests;
    }
    try {
      if (completeDelay > Duration.zero) {
        await Future<void>.delayed(completeDelay);
      }
      return InferenceResponse(
        route: route,
        text: responseIndex < texts.length
            ? texts[responseIndex]
            : structured.toString(),
        structured: structured,
      );
    } finally {
      activeRequests--;
    }
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    requests.add(request);
    final structured = responses.removeAt(0);
    final rawText = structured.toString();
    final deltas = streamDeltas.isEmpty ? [rawText] : streamDeltas;
    final buffer = StringBuffer();
    for (final delta in deltas) {
      buffer.write(delta);
      yield InferenceStreamChunk(
        route: route,
        textDelta: delta,
        accumulatedText: buffer.toString(),
      );
    }
    yield InferenceStreamChunk(
      route: route,
      textDelta: '',
      accumulatedText: buffer.toString(),
      structured: structured,
      done: true,
    );
  }
}

Map<String, Object?> _lessonPlanResponse() {
  return {
    'lessonPlan':
        '# Plant Needs\n\nA short teacher-editable course on plant needs using a school garden example.\n\n## Teaching Sequence\n\n- Begin with maize and ugu in a school garden.',
    'objectives': [
      'Students will be able to name what plants need to grow.',
      'Students will be able to explain why sunlight and water matter.',
    ],
    'goals': [
      'Guide pupils with warm garden examples.',
      'Check understanding before moving to independent practice.',
    ],
    'subModules': ['What Plants Need', 'Checking Plant Growth'],
  };
}

Map<String, Object?> _submoduleResponse(String id, String title) {
  return {
    'id': id,
    'title': title,
    'content': [
      {
        'id': '$id-intro',
        'type': 'markdown',
        'content':
            '## $title\n\nImagine you are caring for a small ugu plant near your home. You want it to grow strong.',
        'config': null,
      },
      {
        'id': '$id-quiz',
        'type': 'quiz',
        'content': {
          'questions': [
            {
              'id': '$id-question',
              'question': 'Which one helps a plant grow?',
              'options': [
                {'id': '$id-option-1', 'text': 'Sunlight'},
                {'id': '$id-option-2', 'text': 'Plastic bag'},
                {'id': '$id-option-3', 'text': 'Closed box'},
                {'id': '$id-option-4', 'text': 'Dry sand only'},
              ],
              'correctIndex': 0,
              'hint': 'Think about what a green plant uses in the daytime.',
              'explanations': {
                '0': 'Yes. Plants use sunlight to make food.',
                '1': 'Not quite. A plastic bag can block air.',
                '2': 'Not quite. A closed box blocks light.',
                '3': 'Not quite. A plant also needs water and nutrients.',
              },
            },
          ],
        },
        'config': {
          'mastery': true,
          'shuffleOptions': false,
          'feedbackMode': 'afterAnswer',
        },
      },
      {
        'id': '$id-reflect',
        'type': 'textInput',
        'content': {'prompt': 'Tell Kaiwe one thing plants need to grow.'},
        'config': null,
      },
    ],
  };
}
