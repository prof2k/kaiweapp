import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/app/kaiwe_app.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile_store.dart';
import 'package:kaiwe/data/repositories/draft_editor_progress_store.dart';
import 'package:kaiwe/domain/services/learn_bundle_codec.dart';
import 'package:kaiwe/playground/screens/playground_screen.dart';
import 'package:kaiwe/studio/screens/draft_editor_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'teacher exports, opens, and practices the generated .learn course',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(1400, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final directory = await Directory.systemTemp.createTemp(
        'kaiwe-product-spine-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final learnFile = File('${directory.path}/Plant-Growth.learn');
      const filePickerChannel = MethodChannel(
        'miguelruivo.flutter.plugins.filepicker',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(filePickerChannel, (call) async {
            if (call.method == 'saveFile') return learnFile.path;
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(filePickerChannel, null),
      );

      final client = _ProductSpineInferenceClient();
      final progressStore = MemoryDraftEditorProgressStore();
      final services = KaiweServices(
        userProfileStore: MemoryUserProfileStore(
          const KaiweUserProfile(
            firstName: 'Nene',
            lastName: 'Ade',
            role: KaiweUserRole.teacher,
          ),
        ),
        inferenceRouter: InferenceRouter(clients: [client]),
        draftEditorProgressStore: progressStore,
      );

      final generated = await services.generationService.generate(
        title: 'Plant Growth',
        subject: 'Basic Science',
        grade: 'Primary 5',
        curriculum: 'UBE Basic Education',
        sourceMaterial: 'Plants need sunlight, water, air, and healthy soil.',
      );
      final edit = await services.editService.edit(
        package: generated,
        instruction: 'Make the first explanation more concrete.',
      );
      final edited = services.actionApplier.apply(generated, edit.action);

      expect(edited.course.lessons, hasLength(2));
      expect(
        edited.course.lessons.first.blocks.any(
          (block) => block.text?.contains('school garden') ?? false,
        ),
        isTrue,
      );
      await services.repository.savePackage(edited);
      await progressStore.saveProgress(
        DraftEditorProgress(
          packageId: edited.manifest.packageId,
          currentStep: 6,
          maxUnlockedStep: 6,
          completedSteps: const {1, 2, 3, 4, 5},
          completedModuleCount: edited.course.lessons.length,
        ),
      );

      await tester.pumpWidget(KaiweApp(services: services));
      await _pumpFrames(tester);
      expect(find.text('Courses'), findsOneWidget);
      expect(find.text('Plant Growth'), findsOneWidget);

      await tester.tap(find.text('Plant Growth'));
      await _pumpFrames(tester);
      expect(find.byType(DraftEditorScreen), findsOneWidget);

      final export = find.text('Export');
      await tester.ensureVisible(export);
      await _pumpFrames(tester, frames: 2);
      await tester.tap(export);
      await tester.pumpAndSettle();
      expect(find.text('Export course'), findsOneWidget);

      final downloadLearn = find.text('Download .learn');
      expect(downloadLearn, findsNWidgets(2));
      await tester.tap(downloadLearn.last);
      await _pumpUntil(
        tester,
        () => find.text('Export complete.').evaluate().isNotEmpty,
      );
      expect(await learnFile.exists(), isTrue);
      final exported = const LearnBundleCodec().decode(
        await learnFile.readAsBytes(),
      );
      expect(exported.course.title, 'Plant Growth');
      expect(
        exported.course.lessons.first.blocks.any(
          (block) => block.text?.contains('school garden') ?? false,
        ),
        isTrue,
      );

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      const fileOpenChannel = MethodChannel('com.kaiwe.app/file_open');
      final message = const StandardMethodCodec().encodeMethodCall(
        MethodCall('onFileOpened', learnFile.path),
      );
      final delivery = TestDefaultBinaryMessengerBinding
          .instance
          .defaultBinaryMessenger
          .handlePlatformMessage(fileOpenChannel.name, message, (_) {});
      await _pumpUntil(
        tester,
        () => find.text('Switch to Student Mode?').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Switch Mode & Open'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => delivery);

      expect(find.byType(StudentCourseScreen), findsOneWidget);
      expect(services.userProfileRepository.profile?.role, KaiweUserRole.pupil);
      final firstModule = find.textContaining('What Plants Need');
      expect(firstModule, findsOneWidget);
      await tester.ensureVisible(firstModule);
      await _pumpFrames(tester, frames: 2);
      await tester.tap(firstModule);
      await _pumpFrames(tester);

      final question = find.text('Which one helps a plant grow?');
      await tester.ensureVisible(question);
      await _pumpFrames(tester, frames: 2);
      expect(question, findsOneWidget);

      final inferenceCallsBeforeAnswer = client.requestCount;
      await tester.tap(find.text('Sunlight'));
      await _pumpFrames(tester, frames: 3);

      expect(client.requestCount, inferenceCallsBeforeAnswer);
      expect(find.byIcon(Icons.check_circle), findsWidgets);
      expect(find.text('Plants use sunlight to make food.'), findsOneWidget);
    },
  );
}

Future<void> _pumpFrames(WidgetTester tester, {int frames = 5}) async {
  for (var frame = 0; frame < frames; frame++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (condition()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  fail('Timed out waiting for the product-spine UI.');
}

class _ProductSpineInferenceClient implements InferenceClient {
  int requestCount = 0;

  @override
  Future<bool> get isAvailable async => true;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    requestCount++;
    final structured = switch (request.purpose) {
      'generate_lesson_plan' => _lessonPlanResponse,
      'generate_submodule' => _submoduleResponse(request.prompt),
      _ => const <String, Object?>{},
    };
    if (request.purpose == 'ai_edit_course') {
      final targetId = _firstBlockId(request.context);
      return InferenceResponse(
        route: route,
        text: 'Updated the opening explanation.',
        structured: {
          'message': 'Updated the opening explanation.',
          'summary': 'Used a concrete school-garden example.',
          'actions': [
            {
              'action': 'apply_edit',
              'targetId': targetId,
              'targetType': 'block',
              'replacementText':
                  '## What Plants Need\n\nIn our school garden, sunlight, water, air, and healthy soil help plants grow.',
              'summary': 'Used a concrete school-garden example.',
            },
          ],
        },
      );
    }
    return InferenceResponse(
      route: route,
      text: jsonEncode(structured),
      structured: structured,
    );
  }

  static String _firstBlockId(Map<String, Object?> context) {
    final encodedCourse = context['courseJson'];
    if (encodedCourse is! String) {
      throw StateError('Kaiwe AI edit request did not include courseJson.');
    }
    final course = jsonDecode(encodedCourse) as Map<String, dynamic>;
    final lessons = course['lessons'] as List<dynamic>;
    final firstLesson = lessons.first as Map<String, dynamic>;
    final content = firstLesson['content'] as List<dynamic>;
    final explanationBlock = content.cast<Map<String, dynamic>>().firstWhere(
      (block) =>
          block['type'] == 'markdown' &&
          (block['content'] as String? ?? '').contains('Plants need'),
    );
    return explanationBlock['id'] as String;
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    final response = await complete(request);
    yield InferenceStreamChunk(
      route: route,
      textDelta: response.text,
      accumulatedText: response.text,
      structured: response.structured,
      done: true,
    );
  }

  static const Map<String, Object?> _lessonPlanResponse = {
    'lessonPlan':
        '# Plant Growth\n\nUse familiar garden examples to explain what plants need.',
    'objectives': [
      'Students will be able to name what plants need to grow.',
      'Students will be able to explain why sunlight and water matter.',
    ],
    'goals': [
      'Guide pupils with familiar garden examples.',
      'Check understanding with short practice questions.',
    ],
    'subModules': ['What Plants Need', 'Checking Plant Growth'],
  };

  static Map<String, Object?> _submoduleResponse(String prompt) {
    const marker = 'Target submodule JSON:';
    final markerIndex = prompt.indexOf(marker);
    final targetPrompt = markerIndex < 0
        ? prompt
        : prompt.substring(markerIndex + marker.length);
    final second = targetPrompt.contains('"id": "submodule-2"');
    final id = second ? 'submodule-2' : 'submodule-1';
    final title = second ? 'Checking Plant Growth' : 'What Plants Need';
    return {
      'id': id,
      'title': title,
      'content': [
        {
          'id': '$id-intro',
          'type': 'markdown',
          'content':
              '## $title\n\nPlants need sunlight, water, air, and healthy soil.',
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
                  {'id': '$id-option-2', 'text': 'A closed box'},
                ],
                'correctIndex': 0,
                'hint': 'Think about what green leaves use in daytime.',
                'explanations': {
                  '0': 'Plants use sunlight to make food.',
                  '1': 'A closed box blocks the light.',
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
      ],
    };
  }
}
