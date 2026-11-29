import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/inference/openrouter_gemma_client.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:kaiwe/domain/models/ai_edit_action.dart';
import 'package:kaiwe/domain/models/gemma_edit.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/services/learn_codec.dart';
import 'package:kaiwe/domain/services/learn_validator.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _runMatrix = bool.fromEnvironment('KAIWE_RUN_LIVE_OPENROUTER_MATRIX');
const _definedApiKey = String.fromEnvironment('OPENROUTER_API_KEY');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'OpenRouter handles varied lesson plans, modules, and a scoped edit',
    (_) async {
      final apiKey = await _loadApiKey();
      expect(
        apiKey,
        isNotEmpty,
        reason: 'Save an OpenRouter key in Kaiwe Settings before this matrix.',
      );
      expect(OpenRouterGemmaClient.model, 'google/gemma-4-31b-it');

      final services = KaiweServices(
        inferenceRouter: InferenceRouter(
          clients: [OpenRouterGemmaClient(apiKeyOverride: apiKey)],
          preferredRoute: () => InferenceRoute.openRouter,
          allowFallback: () => false,
        ),
      );
      for (final scenario in _scenarios) {
        final plan = await services.generationService.generateLessonPlan(
          title: scenario.title,
          subject: scenario.subject,
          grade: scenario.grade,
          curriculum: scenario.curriculum,
          sourceMaterial: scenario.sourceMaterial,
        );
        expect(
          plan.objectives.length,
          greaterThanOrEqualTo(2),
          reason: '${scenario.title} needs at least two objectives.',
        );
        expect(
          plan.submodules,
          isNotEmpty,
          reason: '${scenario.title} needs at least one submodule.',
        );
        expect(
          plan.submodules
              .map((submodule) => submodule['title'] as String? ?? '')
              .every((title) => title.trim().isNotEmpty),
          isTrue,
        );

        final package = await services.generationService
            .generateCourseFromLessonPlan(plan);
        expect(
          package.course.lessons,
          hasLength(plan.submodules.length),
          reason: '${scenario.title} must generate every planned submodule.',
        );
        expect(
          package.course.lessons.every(
            (lesson) => lesson.blocks.any((block) => block.question == null),
          ),
          isTrue,
          reason:
              '${scenario.title} needs explanatory content in every module.',
        );
        expect(
          package.course.lessons.every(
            (lesson) => lesson.blocks.any(
              (block) => block.type == LessonBlockType.multipleChoice,
            ),
          ),
          isTrue,
          reason: '${scenario.title} needs a local check in every module.',
        );
        final validation = const LearnValidator().validate(
          package,
          level: LearnValidationLevel.preview,
        );
        expect(
          validation.isValid,
          isTrue,
          reason: validation.issues.map((issue) => issue.message).join(' '),
        );
        await _verifyScopedEdit(
          services: services,
          package: package,
          scenarioTitle: scenario.title,
        );
      }
    },
    skip: !_runMatrix,
    timeout: const Timeout(Duration(minutes: 15)),
  );
}

Future<void> _verifyScopedEdit({
  required KaiweServices services,
  required LearnPackage package,
  required String scenarioTitle,
}) async {
  final lesson = package.course.lessons.first;
  final block = lesson.blocks.firstWhere(
    (candidate) =>
        candidate.question == null &&
        (candidate.text?.trim().length ?? 0) >= 20,
  );
  final before = const LearnCodec().encodeCourse(package.course);
  final edit = await services.editService.edit(
    package: package,
    instruction:
        'Replace this target block now with a clearer explanation that '
        'includes one concrete Nigerian classroom example. Apply a scoped '
        'edit instead of returning advice.',
    target: GemmaEditTarget(
      kind: GemmaEditTargetKind.block,
      label: '${lesson.title} explanation',
      lessonId: lesson.id,
      blockId: block.id,
      context: block.text,
    ),
  );
  expect(
    edit.response.actions.any(_isMutatingAction),
    isTrue,
    reason: '$scenarioTitle needs a mutating scoped edit.',
  );

  var edited = package;
  for (final action in edit.response.actions) {
    edited = services.actionApplier.apply(edited, action);
  }
  expect(const LearnCodec().encodeCourse(edited.course), isNot(before));
  final validation = const LearnValidator().validate(
    edited,
    level: LearnValidationLevel.preview,
  );
  expect(
    validation.isValid,
    isTrue,
    reason: validation.issues.map((issue) => issue.message).join(' '),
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

bool _isMutatingAction(AiEditAction action) {
  return switch (action.type) {
    AiEditActionType.askQuestion ||
    AiEditActionType.suggest ||
    AiEditActionType.noAction => false,
    _ => true,
  };
}

class _LessonScenario {
  const _LessonScenario({
    required this.title,
    required this.subject,
    required this.grade,
    required this.curriculum,
    required this.sourceMaterial,
  });

  final String title;
  final String subject;
  final String grade;
  final String curriculum;
  final String sourceMaterial;
}

const _scenarios = [
  _LessonScenario(
    title: 'Direct and Indirect Speech',
    subject: 'English Language',
    grade: 'JSS 3',
    curriculum: 'NERDC (Nigeria)',
    sourceMaterial:
        'Teach reported speech through school, market, and family examples. '
        'Cover tense backshift, pronoun changes, time words, reported '
        'questions, common errors, pair practice, and a short written check.',
  ),
  _LessonScenario(
    title: 'Decimal Place Value',
    subject: 'Mathematics',
    grade: 'Primary 5',
    curriculum: 'UBE Basic Education',
    sourceMaterial:
        'Use naira and kobo, market price labels, and a place-value chart to '
        'teach tenths and hundredths. Include comparison and one misconception '
        'check about trailing zeroes.',
  ),
  _LessonScenario(
    title: 'Responsible Community Leadership',
    subject: 'Civic Education',
    grade: 'JSS 1',
    curriculum: 'NERDC (Nigeria)',
    sourceMaterial:
        'Explain service, fairness, accountability, and listening through a '
        'school prefect and neighbourhood sanitation committee. Include a '
        'short scenario where pupils choose a responsible response.',
  ),
];
