import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'inference_client.dart';
import 'inference_policy.dart';

class AppleFoundationModelsClient implements InferenceClient {
  const AppleFoundationModelsClient();

  static const _channel = MethodChannel('com.kaiwe.app/apple_inference');
  static int _nextRequest = 0;
  static final _outputs = <String, void Function(String)>{};

  @override
  InferenceRoute get route => InferenceRoute.appleFoundationModels;

  @override
  Future<bool> get isAvailable async => (await modelStatus()).available;

  Future<OnDeviceModelStatus> modelStatus() async {
    final status = await _probe<String>('localStatus');
    return switch (status) {
      'available' => const OnDeviceModelStatus(
        true,
        'Apple Intelligence is ready.',
      ),
      'disabled' => const OnDeviceModelStatus(
        false,
        'Turn on Apple Intelligence in System Settings.',
      ),
      'not_ready' => const OnDeviceModelStatus(
        false,
        'Apple Intelligence is preparing its model. Try again shortly.',
      ),
      'not_eligible' => const OnDeviceModelStatus(
        false,
        'This device does not support Apple Intelligence.',
      ),
      'os_unsupported' => const OnDeviceModelStatus(
        false,
        'The on-device model requires macOS 26 or iOS 26 or later.',
      ),
      _ => const OnDeviceModelStatus(
        false,
        'Kaiwe could not check Apple Intelligence on this device.',
      ),
    };
  }

  Future<bool> get supportsCloudAdapter async =>
      await _probe<bool>('cloudAdapterAvailable') ?? false;

  Future<T?> _probe<T>(String method) async {
    try {
      return await _channel
          .invokeMethod<T>(method)
          .timeout(const Duration(seconds: 3));
    } on Exception {
      return null;
    }
  }

  Future<String> generate(
    InferenceRequest request, {
    ({String model, String location, bool useLimitedUseAppCheckTokens})? cloud,
    void Function(String)? onOutput,
  }) async {
    final requestId = '${_nextRequest++}';
    final cancellation = request.cancellationToken;
    cancellation?.throwIfCancelled();
    final instructions = [
      request.systemPrompt,
      if (request.expectsJson)
        'Respond with only a JSON object matching this schema. '
            '${jsonEncode(inferenceSchema(request))}',
    ].join('\n\n');
    try {
      if (onOutput != null) {
        _channel.setMethodCallHandler(_handleOutput);
        _outputs[requestId] = onOutput;
      }
      final pending = _channel.invokeMethod<String>('generate', {
        'id': requestId,
        'prompt': inferencePrompt(request),
        'instructions': instructions,
        if (onOutput != null) 'streaming': true,
        'maximumTokens':
            request.maxOutputTokens ?? (cloud == null ? 750 : null),
        if (cloud != null) ...{
          'cloudModel': cloud.model,
          'cloudLocation': cloud.location,
          'useLimitedUseAppCheckTokens': cloud.useLimitedUseAppCheckTokens,
        },
      });
      final response = await awaitInference(
        pending,
        cancellation,
        cloud == null
            ? const Duration(seconds: 30)
            : const Duration(seconds: 120),
      );
      if (response == null || response.trim().isEmpty) {
        throw const InvalidInferenceResponseException();
      }
      return response.trim();
    } on TimeoutException {
      unawaited(_cancel(requestId));
      throw const InferenceUnavailableException(
        'Kaiwe AI timed out. Try again.',
      );
    } on InferenceCancelledException {
      unawaited(_cancel(requestId));
      rethrow;
    } on PlatformException {
      cancellation?.throwIfCancelled();
      throw InferenceUnavailableException(
        cloud == null
            ? 'The Apple on-device model could not finish this request. Try again or allow cloud fallback in Settings.'
            : 'Firebase AI could not respond. Check your connection and Firebase setup, then try again.',
      );
    } on MissingPluginException {
      throw const InferenceUnavailableException(
        'Apple Intelligence is unavailable in this build.',
      );
    } finally {
      _outputs.remove(requestId);
    }
  }

  static Future<void> _handleOutput(MethodCall call) async {
    if (call.method == 'output' && call.arguments is Map) {
      final arguments = call.arguments as Map;
      final text = arguments['text'];
      if (text is String) _outputs[arguments['id']]?.call(text);
    }
  }

  Future<void> _cancel(String id) async {
    try {
      await _channel.invokeMethod<void>('cancel', id);
    } on Exception {
      // The UI has already stopped waiting for this request.
    }
  }

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    final text = await generate(request);
    return InferenceResponse(
      route: route,
      text: text,
      structured: request.expectsJson ? parseInferenceJson(text) : const {},
    );
  }

  @override
  Stream<InferenceStreamChunk> completeStream(
    InferenceRequest request, {
    ({String model, String location, bool useLimitedUseAppCheckTokens})? cloud,
  }) => inferenceCallbackStream(request, (request, emit) async {
    final source = cloud == null ? route : InferenceRoute.firebaseAI;
    var previous = '';
    final text = await generate(
      request,
      cloud: cloud,
      onOutput: (snapshot) {
        if (snapshot == previous) return;
        emit(
          InferenceStreamChunk(
            route: source,
            textDelta: snapshot.startsWith(previous)
                ? snapshot.substring(previous.length)
                : snapshot,
            accumulatedText: snapshot,
          ),
        );
        previous = snapshot;
      },
    );
    final structured = request.expectsJson
        ? parseInferenceJson(text)
        : const <String, Object?>{};
    validateStructuredResponse(request, structured);
    emit(
      InferenceStreamChunk(
        route: source,
        textDelta: previous.isEmpty ? text : '',
        accumulatedText: text,
        structured: structured,
        done: true,
      ),
    );
  });
}
