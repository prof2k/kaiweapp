import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'inference_client.dart';
import 'inference_policy.dart';

class AppleFoundationModelsClient implements InferenceClient {
  const AppleFoundationModelsClient();

  static const _channel = MethodChannel('com.kaiwe.app/apple_inference');
  static int _nextRequest = 0;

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
      final pending = _channel.invokeMethod<String>('generate', {
        'id': requestId,
        'prompt': inferencePrompt(request),
        'instructions': instructions,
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
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    final response = await complete(request);
    yield InferenceStreamChunk(
      route: route,
      textDelta: response.text,
      accumulatedText: response.text,
      structured: response.structured,
      done: true,
    );
  }
}
