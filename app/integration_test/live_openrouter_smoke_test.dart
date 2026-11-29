import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/inference/openrouter_gemma_client.dart';
import 'package:kaiwe/ai/services/course_generation_service.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _runLive = bool.fromEnvironment('KAIWE_RUN_LIVE_OPENROUTER');
const _definedApiKey = String.fromEnvironment('OPENROUTER_API_KEY');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'saved OpenRouter credential generates a real plan and module',
    (tester) async {
      final apiKey = await _loadApiKey();
      expect(
        apiKey,
        isNotEmpty,
        reason: 'Save an OpenRouter key in Kaiwe Settings before this smoke.',
      );
      final service = CourseGenerationService(
        router: InferenceRouter(
          clients: [OpenRouterGemmaClient(apiKeyOverride: apiKey)],
          preferredRoute: () => InferenceRoute.openRouter,
          allowFallback: () => false,
        ),
      );

      final plan = await service.generateLessonPlan(
        title: 'Plant Needs Smoke Test',
        subject: 'Basic Science',
        grade: 'Primary 4',
        curriculum: 'UBE Basic Education',
        sourceMaterial:
            'Plants need sunlight, water, air, nutrients, and suitable warmth. Keep the course concise.',
      );
      expect(plan.objectives.length, greaterThanOrEqualTo(2));
      expect(plan.submodules, isNotEmpty);

      final lesson = await service.generateSubmodule(
        lessonPlanJson: jsonEncode(plan.json),
        submoduleJson: plan.submodules.first,
      );

      expect(lesson.blocks, isNotEmpty);
      expect(
        lesson.blocks.any(
          (block) => block.type == LessonBlockType.multipleChoice,
        ),
        isTrue,
      );
    },
    skip: !_runLive,
    timeout: const Timeout(Duration(minutes: 6)),
  );
}

Future<String> _loadApiKey() async {
  final defined = _definedApiKey.trim();
  if (defined.isNotEmpty) return defined;
  final preferences = await SharedPreferences.getInstance();
  final store = await SharedPreferencesModelRuntimeSettingsStore.load(
    preferences,
  );
  return store.loadSettings().openRouterApiKey.trim();
}
