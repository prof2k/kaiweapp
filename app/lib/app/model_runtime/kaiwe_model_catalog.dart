import 'package:flutter/foundation.dart';

import 'model_download_manager.dart';

abstract final class KaiweModelCatalog {
  static const gemma4E2bNative = DownloadableModel(
    id: 'gemma-4-e2b',
    name: 'Gemma 4 E2B',
    fileName: 'gemma-4-e2b-it.litertlm',
    sizeBytes: 2588147712,
    minimumRamGb: 6,
    capabilityLabel: 'Lightweight text',
    description:
        'Fast edge model for lightweight real-time tutoring and chatbot flows.',
    runtime: DownloadableModelRuntime.liteRtLmPackage,
    downloadUrl:
        'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/main/gemma-4-E2B-it.litertlm?download=true',
  );

  static const gemma4E2bWeb = DownloadableModel(
    id: 'gemma-4-e2b',
    name: 'Gemma 4 E2B',
    fileName: 'gemma-4-e2b-it-web.task',
    sizeBytes: 2003697664,
    minimumRamGb: 6,
    capabilityLabel: 'Private web text',
    description:
        'Web-optimized text model for private tutoring in this browser.',
    runtime: DownloadableModelRuntime.liteRtLmPackage,
    downloadUrl:
        'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/main/gemma-4-E2B-it-web.task?download=true',
  );

  static const gemma4E4bNative = DownloadableModel(
    id: 'gemma-4-e4b',
    name: 'Gemma 4 E4B',
    fileName: 'gemma-4-e4b-it.litertlm',
    sizeBytes: 3659530240,
    minimumRamGb: 10,
    capabilityLabel: 'Image and audio',
    description:
        'Larger local model with multimodal student support when the device has room for it.',
    runtime: DownloadableModelRuntime.liteRtLmPackage,
    downloadUrl:
        'https://huggingface.co/litert-community/gemma-4-E4B-it-litert-lm/resolve/main/gemma-4-E4B-it.litertlm?download=true',
  );

  static DownloadableModel get smallestLocalModel {
    return kIsWeb ? gemma4E2bWeb : gemma4E2bNative;
  }

  static List<DownloadableModel> get availableLocalModels {
    return kIsWeb
        ? const [gemma4E2bWeb]
        : const [gemma4E2bNative, gemma4E4bNative];
  }
}
