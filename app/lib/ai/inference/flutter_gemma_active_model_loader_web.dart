// Flutter Gemma's current web engine constructs an uninitialized model manager.
// This loader keeps resolution tied to the manager initialized by the plugin.
// ignore_for_file: implementation_imports

import 'package:flutter_gemma/core/model_management/managers/web_model_manager.dart';
import 'package:flutter_gemma/flutter_gemma.dart' as gemma;
import 'package:flutter_gemma/web/web_model_source.dart';
import 'package:flutter_gemma_litertlm/src/web/litert_lm_web_inference.dart';
import 'package:flutter_gemma_mediapipe/src/web/web_inference_model.dart';

Future<gemma.InferenceModel> loadFlutterGemmaActiveModel({
  required gemma.ModelType modelType,
  required gemma.ModelFileType fileType,
  required int maxTokens,
  required gemma.PreferredBackend preferredBackend,
  required bool supportImage,
  required bool supportAudio,
}) async {
  final manager = gemma.FlutterGemmaPlugin.instance.modelManager;
  if (manager is! WebModelManager) {
    throw StateError(
      'Flutter Gemma did not provide the expected web model manager.',
    );
  }
  await manager.ensureInitialized();
  if (manager.activeInferenceModel == null) {
    throw StateError(
      'No active inference model set. Install a local model first.',
    );
  }

  final sourceResolver = WebModelSourceResolver(manager);
  if (fileType == gemma.ModelFileType.litertlm) {
    return LiteRtLmWebInferenceModel(
      sourceResolver: sourceResolver,
      maxTokens: maxTokens,
      modelType: modelType,
      fileType: fileType,
      maxConcurrentSessions: 1,
      onClose: () {},
    );
  }
  return WebInferenceModel(
    sourceResolver: sourceResolver,
    maxTokens: maxTokens,
    modelType: modelType,
    fileType: fileType,
    supportImage: supportImage,
    supportAudio: supportAudio,
    maxNumImages: supportImage ? 4 : null,
    maxConcurrentSessions: 1,
    onClose: () {},
  );
}
