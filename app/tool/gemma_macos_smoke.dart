import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_gemma/flutter_gemma.dart' as gemma;
import 'package:flutter_gemma_litertlm/flutter_gemma_litertlm.dart';
import 'package:flutter_gemma_litertlm/src/ffi/litert_lm_client.dart';
import 'package:kaiwe/ai/inference/flutter_gemma_local_client.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/services/course_generation_service.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:path_provider/path_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());

  const modelPath = String.fromEnvironment('KAIWE_SMOKE_MODEL_PATH');
  const backendName = String.fromEnvironment(
    'KAIWE_SMOKE_BACKEND',
    defaultValue: 'gpu',
  );
  const maxTokens = int.fromEnvironment(
    'KAIWE_SMOKE_MAX_TOKENS',
    defaultValue: 256,
  );
  const mode = String.fromEnvironment(
    'KAIWE_SMOKE_MODE',
    defaultValue: 'direct',
  );
  const resultPath = String.fromEnvironment(
    'KAIWE_SMOKE_RESULT_PATH',
    defaultValue: '',
  );
  const lessonTitle = String.fromEnvironment(
    'KAIWE_SMOKE_LESSON_TITLE',
    defaultValue: 'Fractions',
  );
  const lessonSubject = String.fromEnvironment(
    'KAIWE_SMOKE_LESSON_SUBJECT',
    defaultValue: 'Mathematics',
  );
  const lessonGrade = String.fromEnvironment(
    'KAIWE_SMOKE_LESSON_GRADE',
    defaultValue: 'Primary 5',
  );
  const lessonCurriculum = String.fromEnvironment(
    'KAIWE_SMOKE_LESSON_CURRICULUM',
    defaultValue: 'UBE Basic Education',
  );
  final resultFile = resultPath.trim().isEmpty ? null : File(resultPath);

  void record(String message) {
    final line = '$message\n';
    stdout.write(line);
    stderr.write(line);
    final file = resultFile;
    if (file == null) return;
    try {
      file.writeAsStringSync(line, mode: FileMode.append, flush: true);
    } on FileSystemException {
      // macOS sandboxed runs may not be allowed to write arbitrary result paths.
    }
  }

  try {
    if (resultFile case final file? when file.existsSync()) {
      file.deleteSync();
    }
  } on FileSystemException {
    // Best effort only; stdout/stderr remain the primary smoke-test signal.
  }

  if (modelPath.trim().isEmpty) {
    record('KAIWE_GEMMA_SMOKE_ERROR missing KAIWE_SMOKE_MODEL_PATH');
    exit(64);
  }

  final preferredBackend = switch (backendName.trim().toLowerCase()) {
    'cpu' => gemma.PreferredBackend.cpu,
    'gpu' => gemma.PreferredBackend.gpu,
    'npu' => gemma.PreferredBackend.npu,
    'auto' || '' => null,
    final unknown => throw ArgumentError('Unknown backend: $unknown'),
  };

  final normalizedMode = mode.trim().toLowerCase();

  try {
    record(
      'KAIWE_GEMMA_SMOKE_START modelPath=$modelPath '
      'backend=${backendName.trim()} maxTokens=$maxTokens mode=$mode',
    );
    await gemma.FlutterGemma.initialize(inferenceEngines: [LiteRtLmEngine()]);
    record('KAIWE_GEMMA_SMOKE_INITIALIZED');

    if (normalizedMode == 'lesson-plan') {
      final settingsRepository = ModelRuntimeSettingsRepository(
        store: MemoryModelRuntimeSettingsStore(
          const ModelRuntimeSettings(
            provider: ModelProvider.liteRtLm,
            selectedModelId: 'gemma-4-e2b',
            liteRtModelPath: modelPath,
            liteRtStatus: LiteRtRuntimeStatus.ready,
          ),
        ),
      );
      final service = CourseGenerationService(
        router: InferenceRouter(
          clients: [
            FlutterGemmaLocalClient(settingsRepository: settingsRepository),
          ],
          preferredRoute: () => InferenceRoute.liteRtLmLocal,
          allowFallback: () => false,
        ),
      );
      var rawText = '';
      CourseLessonPlan? lessonPlan;
      try {
        await for (final update in service.streamLessonPlan(
          title: lessonTitle,
          subject: lessonSubject,
          grade: lessonGrade,
          curriculum: lessonCurriculum,
          sourceMaterial: '',
        )) {
          rawText = update.rawText;
          lessonPlan = update.lessonPlan ?? lessonPlan;
        }
      } catch (_) {
        record('KAIWE_GEMMA_SMOKE_LESSON_RAW ${jsonEncode(rawText)}');
        rethrow;
      }
      final plan = lessonPlan;
      if (plan == null) {
        record('KAIWE_GEMMA_SMOKE_LESSON_RAW ${jsonEncode(rawText)}');
        throw StateError('Lesson-plan stream completed without a plan.');
      }
      record(
        'KAIWE_GEMMA_SMOKE_LESSON_READY '
        'objectives=${plan.objectives.length} goals=${plan.goals.length} '
        'submodules=${plan.submodules.length}',
      );
      record('KAIWE_GEMMA_SMOKE_LESSON_RAW ${jsonEncode(rawText)}');
      exit(0);
    }

    if (normalizedMode == 'ffi') {
      final supportDir = await getApplicationSupportDirectory();
      final client = LiteRtLmFfiClient();
      try {
        await client.initialize(
          modelPath: modelPath,
          backend: backendName.trim().toLowerCase(),
          maxTokens: maxTokens,
          cacheDir: supportDir.path,
          enableVision: false,
          maxNumImages: 0,
          enableAudio: false,
        );
        record(
          'KAIWE_GEMMA_SMOKE_FFI_READY backend=${backendName.trim()} '
          'maxTokens=$maxTokens',
        );
      } finally {
        client.shutdown();
      }
      exit(0);
    }

    if (normalizedMode == 'wrapper') {
      final runtime = PluginFlutterGemmaLocalRuntime();
      final status = await runtime.prepareModel(
        modelPath: modelPath,
        modelType: gemma.ModelType.gemma4,
        fileType: gemma.ModelFileType.litertlm,
        maxTokens: maxTokens,
        supportImage: false,
        supportAudio: false,
      );
      record(
        'KAIWE_GEMMA_SMOKE_WRAPPER_STATUS ready=${status.ready} '
        'status=${status.status} message=${status.message}',
      );
      exit(status.ready ? 0 : 70);
    }

    await gemma.FlutterGemma.installModel(
      modelType: gemma.ModelType.gemma4,
      fileType: gemma.ModelFileType.litertlm,
    ).fromFile(modelPath).install();
    record('KAIWE_GEMMA_SMOKE_INSTALLED');

    final model = await gemma.FlutterGemma.getActiveModel(
      maxTokens: maxTokens,
      preferredBackend: preferredBackend,
      maxConcurrentSessions: 1,
    );
    record(
      'KAIWE_GEMMA_SMOKE_READY activeBackend=${model.activeBackend?.name} '
      'maxTokens=${model.maxTokens} fileType=${model.fileType.name}',
    );
    await model.close();

    exit(0);
  } catch (error, stackTrace) {
    record('KAIWE_GEMMA_SMOKE_EXCEPTION $error');
    record(stackTrace.toString());
    exit(70);
  }
}
