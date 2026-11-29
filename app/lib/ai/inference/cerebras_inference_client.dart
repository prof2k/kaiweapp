import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'inference_client.dart';
import 'openrouter_gemma_client.dart';

class CerebrasInferenceClient implements InferenceClient {
  CerebrasInferenceClient({
    String? apiKeyOverride,
    String Function()? apiKeyLookup,
    String Function(InferenceRequest request)? modelLookup,
    @visibleForTesting Dio? dio,
  }) : _delegate = OpenRouterGemmaClient(
         apiKeyOverride: apiKeyOverride,
         apiKeyLookup: () {
           final saved = apiKeyLookup?.call().trim() ?? '';
           if (saved.isNotEmpty) return saved;
           if (_dartDefineApiKey.isNotEmpty) return _dartDefineApiKey;
           if (kIsWeb) return '';
           return Platform.environment['CEREBRAS_API_KEY']?.trim() ?? '';
         },
         modelLookup: modelLookup,
         routeOverride: InferenceRoute.cerebras,
         providerName: 'Cerebras',
         providerMetadataName: 'cerebras',
         endpoint: endpoint,
         useDefaultApiKeyFallback: false,
         transcribeAudio: false,
         sendResponseFormat: false,
         dio: dio,
       );

  static const model = 'gemma-4-31b';
  static const endpoint = 'https://api.cerebras.ai/v1/chat/completions';
  static const _dartDefineApiKey = String.fromEnvironment('CEREBRAS_API_KEY');

  final OpenRouterGemmaClient _delegate;

  @override
  InferenceRoute get route => InferenceRoute.cerebras;

  @override
  Future<bool> get isAvailable => _delegate.isAvailable;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) {
    return _delegate.complete(request);
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) {
    return _delegate.completeStream(request);
  }
}
