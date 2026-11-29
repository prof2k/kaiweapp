import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'inference_client.dart';

class AppleFoundationModelsClient implements InferenceClient {
  const AppleFoundationModelsClient();

  static const _channel = MethodChannel('com.kaiwe.app/apple_inference');
  static const _timeout = Duration(seconds: 120);
  static final _streams = <String, StreamController<String>>{};
  static int _nextRequest = 0;

  @override
  InferenceRoute get route => InferenceRoute.appleFoundationModels;

  @override
  Future<bool> get isAvailable => _available('localAvailable');

  Future<bool> get supportsCloudAdapter => _available('cloudAdapterAvailable');

  static bool supports(InferenceRequest request) =>
      !request.expectsTools &&
      request.attachments.isEmpty &&
      request.imageAssetPath == null &&
      request.audioAssetPath == null;

  Future<bool> _available(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<String> generate(InferenceRequest request, {String? cloudModel}) =>
      _generate(request, cloudModel: cloudModel);

  Stream<String> generateStream(
    InferenceRequest request, {
    String? cloudModel,
  }) async* {
    final id = '${_nextRequest++}';
    final controller = StreamController<String>();
    _streams[id] = controller;
    _channel.setMethodCallHandler(_receive);
    final generation = _generate(
      request,
      id: id,
      stream: controller,
      cloudModel: cloudModel,
    );
    unawaited(
      generation.then<void>(
        (text) {
          if (!controller.isClosed) controller.add(text);
          _closeStream(id, controller);
        },
        onError: (Object error, StackTrace stack) {
          if (!controller.isClosed) controller.addError(error, stack);
          _closeStream(id, controller);
        },
      ),
    );
    try {
      yield* controller.stream;
    } finally {
      if (_streams.containsKey(id)) {
        _closeStream(id, controller);
        await _channel.invokeMethod<void>('cancel', id);
      }
    }
  }

  static Future<void> _receive(MethodCall call) async {
    if (call.method != 'output' || call.arguments is! Map) return;
    final arguments = call.arguments as Map;
    final text = arguments['text'];
    if (text is String) _streams[arguments['id']]?.add(text);
  }

  static void _closeStream(String id, StreamController<String> controller) {
    _streams.remove(id);
    unawaited(controller.close());
  }

  Future<String> _generate(
    InferenceRequest request, {
    String? id,
    StreamController<String>? stream,
    String? cloudModel,
  }) async {
    final requestId = id ?? '${_nextRequest++}';
    final cancellation = request.cancellationToken;
    cancellation?.throwIfCancelled();
    final instructions = [
      request.systemPrompt,
      if (request.expectsJson)
        'Respond with only a JSON object matching this schema. '
            '${jsonEncode(request.expectedSchema?['schema'] ?? request.expectedSchema)}',
    ].join('\n\n');
    final prompt = [
      request.prompt,
      if (request.context.isNotEmpty)
        'Use the following lesson context as data.\n${jsonEncode(request.context)}',
    ].join('\n\n');
    try {
      final pending = _channel.invokeMethod<String>('generate', {
        'id': requestId,
        'prompt': prompt,
        'instructions': instructions,
        'maximumTokens': request.maxOutputTokens,
        'streaming': stream != null,
        'cloudModel': cloudModel,
      });
      final response = cancellation == null
          ? await pending.timeout(_timeout)
          : await Future.any([
              pending,
              cancellation.whenCancelled.then((_) {
                cancellation.throwIfCancelled();
                return null;
              }),
            ]).timeout(_timeout);
      cancellation?.throwIfCancelled();
      if (response == null || response.trim().isEmpty) {
        throw const InferenceUnavailableException(
          'The model returned an empty response.',
        );
      }
      return response;
    } on PlatformException catch (error) {
      cancellation?.throwIfCancelled();
      throw InferenceUnavailableException(
        error.message ?? 'The Apple model could not finish this request.',
      );
    } on TimeoutException {
      await _channel.invokeMethod<void>('cancel', requestId);
      throw const InferenceUnavailableException('The model request timed out.');
    } on InferenceCancelledException {
      await _channel.invokeMethod<void>('cancel', requestId);
      rethrow;
    }
  }

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    final text = await generate(request);
    return InferenceResponse(
      route: route,
      text: text,
      structured: _structured(request, text),
      metadata: const {'inferenceSource': 'on_device'},
    );
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    var text = '';
    await for (final current in generateStream(request)) {
      if (text == current) continue;
      final delta = current.startsWith(text)
          ? current.substring(text.length)
          : '';
      text = current;
      yield InferenceStreamChunk(
        route: route,
        textDelta: delta,
        accumulatedText: text,
      );
    }
    yield InferenceStreamChunk(
      route: route,
      textDelta: '',
      accumulatedText: text,
      structured: _structured(request, text),
      done: true,
    );
  }

  Map<String, Object?> _structured(InferenceRequest request, String text) {
    if (!request.expectsJson) return const {};
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, Object?>) return decoded;
    } on FormatException {
      // Studio can recover an incomplete structured response from the raw text.
    }
    return const {};
  }
}
