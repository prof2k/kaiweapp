import 'dart:convert';
import 'dart:io';

import 'package:flutter_gemma/flutter_gemma.dart' as gemma;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaiwe/ai/inference/flutter_gemma_local_client.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/services/course_generation_service.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';

const _runLive = bool.fromEnvironment('KAIWE_RUN_LIVE_LOCAL_GEMMA');
const _modelPath = String.fromEnvironment('KAIWE_LOCAL_MODEL_PATH');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'downloaded LiteRT-LM Gemma model loads and completes locally',
    (_) async {
      expect(
        _modelPath,
        isNotEmpty,
        reason:
            'Pass KAIWE_LOCAL_MODEL_PATH for the downloaded .litertlm file.',
      );
      expect(
        File(_modelPath).existsSync(),
        isTrue,
        reason: 'No local Gemma package exists at $_modelPath.',
      );

      final runtime = PluginFlutterGemmaLocalRuntime();
      addTearDown(runtime.cancel);
      final status = await runtime.prepareModel(
        modelPath: _modelPath,
        modelType: gemma.ModelType.gemma4,
        fileType: gemma.ModelFileType.litertlm,
        maxTokens: 8192,
        supportImage: false,
        supportAudio: false,
      );
      expect(status.ready, isTrue, reason: status.message);

      final completion = await runtime.complete(
        modelPath: _modelPath,
        modelType: gemma.ModelType.gemma4,
        fileType: gemma.ModelFileType.litertlm,
        systemPrompt: 'You are a concise device-health checker.',
        prompt: 'Reply with the exact text LOCAL_GEMMA_OK and nothing else.',
        maxTokens: 8192,
        supportImage: false,
        supportAudio: false,
        tools: const [],
        toolChoice: null,
        attachments: const [],
      );

      expect(completion.text.trim(), contains('LOCAL_GEMMA_OK'));

      final settingsRepository = ModelRuntimeSettingsRepository(
        store: MemoryModelRuntimeSettingsStore(
          const ModelRuntimeSettings(
            provider: ModelProvider.liteRtLm,
            selectedModelId: 'gemma-4-e2b-it',
            liteRtModelPath: _modelPath,
          ),
        ),
      );
      final client = FlutterGemmaLocalClient(
        settingsRepository: settingsRepository,
        runtime: runtime,
      );
      final generationService = CourseGenerationService(
        router: InferenceRouter(
          clients: [client],
          preferredRoute: () => InferenceRoute.liteRtLmLocal,
          allowFallback: () => false,
        ),
      );
      final plan = await generationService.generateLessonPlan(
        title: 'Plant Needs Local Smoke',
        subject: 'Basic Science',
        grade: 'Primary 4',
        curriculum: 'UBE Basic Education',
        sourceMaterial:
            'Plants need sunlight, water, air, nutrients, and warmth. Create a concise lesson with one practical activity.',
      );

      expect(plan.objectives.length, greaterThanOrEqualTo(2));
      expect(plan.goals, isNotEmpty);
      expect(plan.submodules, isNotEmpty);

      final lesson = await generationService.generateSubmodule(
        lessonPlanJson: jsonEncode(plan.json),
        submoduleJson: plan.submodules.first,
      );
      expect(lesson.title, isNotEmpty);
      expect(lesson.blocks, isNotEmpty);
    },
    skip: !_runLive,
    timeout: const Timeout(Duration(minutes: 12)),
  );
}
