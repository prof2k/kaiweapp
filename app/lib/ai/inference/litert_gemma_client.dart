import 'dart:convert';

import '../../app/model_runtime/model_runtime_settings.dart';
import 'inference_client.dart';
import 'litert/flutter_litert_runtime.dart';

class LiteRtGemmaClient implements InferenceClient {
  LiteRtGemmaClient({
    required ModelRuntimeSettingsRepository settingsRepository,
    FlutterLiteRtRuntime? runtime,
  }) : _settingsRepository = settingsRepository,
       _runtime = runtime ?? FlutterLiteRtLocalRuntime();

  final ModelRuntimeSettingsRepository _settingsRepository;
  final FlutterLiteRtRuntime _runtime;

  @override
  InferenceRoute get route => InferenceRoute.liteRtLmLocal;

  @override
  Future<bool> get isAvailable async {
    final settings = _settingsRepository.settings;
    final modelPath = settings.liteRtModelPath.trim();
    if (modelPath.isEmpty) return false;
    try {
      final status = await _runtime.initialize(modelPath: modelPath);
      return status.supported && status.ready;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    final settings = _settingsRepository.settings;
    final modelPath = settings.liteRtModelPath.trim();
    if (modelPath.isEmpty) {
      throw const InferenceUnavailableException(
        'Local Gemma is not configured. Download and select a local model in Settings.',
      );
    }

    try {
      final status = await _runtime.initialize(modelPath: modelPath);
      if (!status.supported || !status.ready) {
        throw InferenceUnavailableException(
          status.message.isEmpty
              ? 'LiteRT is not ready on this device.'
              : status.message,
        );
      }

      final buffer = StringBuffer();
      await for (final chunk in completeStream(request)) {
        buffer.write(chunk.textDelta);
      }
      final text = buffer.toString();
      return InferenceResponse(
        route: route,
        text: text,
        structured: _tryParseStructured(text),
      );
    } on InferenceUnavailableException {
      rethrow;
    } on UnsupportedError catch (error) {
      throw InferenceUnavailableException(error.message ?? error.toString());
    } catch (error) {
      throw InferenceUnavailableException('LiteRT request failed: $error');
    }
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    final settings = _settingsRepository.settings;
    final modelPath = settings.liteRtModelPath.trim();
    if (modelPath.isEmpty) {
      throw const InferenceUnavailableException(
        'Local Gemma is not configured. Download and select a local model in Settings.',
      );
    }

    final status = await _runtime.initialize(modelPath: modelPath);
    if (!status.supported || !status.ready) {
      throw InferenceUnavailableException(
        status.message.isEmpty
            ? 'LiteRT is not ready on this device.'
            : status.message,
      );
    }

    final accumulated = StringBuffer();
    await for (final textDelta in _runtime.stream(
      modelPath: modelPath,
      systemPrompt: request.systemPrompt,
      prompt: _promptFor(request),
      attachments: request.attachments,
    )) {
      accumulated.write(textDelta);
      final maxOutputTokens = request.maxOutputTokens;
      if (maxOutputTokens != null && accumulated.length > maxOutputTokens * 5) {
        await _runtime.cancel();
        throw InferenceUnavailableException(
          'Local Gemma exceeded the ${request.purpose ?? 'request'} output limit before returning valid JSON.',
        );
      }
      yield InferenceStreamChunk(
        route: route,
        textDelta: textDelta,
        accumulatedText: accumulated.toString(),
      );
    }
    final response = InferenceResponse(
      route: route,
      text: accumulated.toString(),
      structured: _tryParseStructured(accumulated.toString()),
    );
    yield InferenceStreamChunk(
      route: route,
      textDelta: '',
      accumulatedText: response.text,
      structured: response.structured,
      done: true,
    );
  }

  String _promptFor(InferenceRequest request) {
    final parts = <String>[
      request.prompt,
      if (request.context.isNotEmpty) ...[
        '',
        'Kaiwe lesson context:',
        const JsonEncoder.withIndent('  ').convert(request.context),
      ],
      if (request.attachments.isNotEmpty) ...[
        '',
        'Attached source media:',
        for (final attachment in request.attachments)
          '- ${attachment.name} (${attachment.mimeType}, ${attachment.bytes.length} bytes). The local LiteRT-LM runtime receives supported image and audio bytes directly.',
      ],
      if (request.expectedSchema != null) ...[
        '',
        'Return format hint:',
        const JsonEncoder.withIndent('  ').convert(request.expectedSchema),
      ],
      if (request.maxOutputTokens != null) ...[
        '',
        'Length limit: keep the response under ${request.maxOutputTokens} output tokens and finish with complete valid JSON.',
      ],
      if (request.tools.isNotEmpty) ...[
        '',
        'Available app actions:',
        const JsonEncoder.withIndent(
          '  ',
        ).convert([for (final tool in request.tools) tool.toJson()]),
        'If you cannot call tools directly, return JSON that matches the return format hint.',
      ],
    ];
    return parts.join('\n');
  }

  Map<String, Object?> _tryParseStructured(String text) {
    try {
      var cleaned = text.trim();
      if (cleaned.contains('```json')) {
        final start = cleaned.indexOf('```json') + 7;
        final end = cleaned.indexOf('```', start);
        if (end != -1) cleaned = cleaned.substring(start, end).trim();
      } else if (cleaned.contains('```')) {
        final start = cleaned.indexOf('```') + 3;
        final end = cleaned.indexOf('```', start);
        if (end != -1) cleaned = cleaned.substring(start, end).trim();
      }
      final parsed = json.decode(cleaned);
      if (parsed is Map<String, dynamic>) return parsed;
      if (parsed is List<dynamic>) return {'items': parsed};
    } catch (_) {
      // Natural-language student tutor responses are expected for this adapter.
    }
    return const {};
  }
}
