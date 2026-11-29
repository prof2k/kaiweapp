import 'package:flutter_gemma/flutter_gemma.dart' as gemma;

Future<gemma.InferenceModel> loadFlutterGemmaActiveModel({
  required gemma.ModelType modelType,
  required gemma.ModelFileType fileType,
  required int maxTokens,
  required gemma.PreferredBackend preferredBackend,
  required bool supportImage,
  required bool supportAudio,
}) {
  return gemma.FlutterGemma.getActiveModel(
    maxTokens: maxTokens,
    preferredBackend: preferredBackend,
    supportImage: supportImage,
    supportAudio: supportAudio,
    maxNumImages: supportImage ? 4 : null,
    maxConcurrentSessions: 1,
  );
}
