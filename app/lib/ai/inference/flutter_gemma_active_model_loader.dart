import 'package:flutter_gemma/flutter_gemma.dart' as gemma;

import 'flutter_gemma_active_model_loader_native.dart'
    if (dart.library.js_interop) 'flutter_gemma_active_model_loader_web.dart'
    as platform;

Future<gemma.InferenceModel> loadFlutterGemmaActiveModel({
  required gemma.ModelType modelType,
  required gemma.ModelFileType fileType,
  required int maxTokens,
  required gemma.PreferredBackend preferredBackend,
  required bool supportImage,
  required bool supportAudio,
}) {
  return platform.loadFlutterGemmaActiveModel(
    modelType: modelType,
    fileType: fileType,
    maxTokens: maxTokens,
    preferredBackend: preferredBackend,
    supportImage: supportImage,
    supportAudio: supportAudio,
  );
}
