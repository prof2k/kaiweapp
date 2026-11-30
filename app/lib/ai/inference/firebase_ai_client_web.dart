import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'inference_client.dart';
import 'inference_policy.dart';

@JS('kaiweFirebaseAI.prepare')
external void _prepare(JSString configJson);

@JS('kaiweFirebaseAI.generate')
external JSPromise<JSString> _generate(
  JSString requestJson,
  JSFunction? onText,
);

@JS('kaiweFirebaseAI.deviceStatus')
external JSPromise<JSString> _deviceStatus();

@JS('kaiweFirebaseAI.cancel')
external void _cancel(JSString id);

InferenceClient? createFirebaseAIClient({required bool Function() allowCloud}) {
  const apiKey = String.fromEnvironment('KAIWE_FIREBASE_API_KEY');
  const appId = String.fromEnvironment('KAIWE_FIREBASE_APP_ID');
  const projectId = String.fromEnvironment('KAIWE_FIREBASE_PROJECT_ID');
  if (apiKey.isEmpty || appId.isEmpty || projectId.isEmpty) return null;

  _prepare(
    jsonEncode({
      'firebase': {'apiKey': apiKey, 'appId': appId, 'projectId': projectId},
      'appCheckSiteKey': const String.fromEnvironment(
        'KAIWE_FIREBASE_APP_CHECK_SITE_KEY',
      ),
      'appCheckDebug':
          !const bool.fromEnvironment('dart.vm.product') &&
          const bool.fromEnvironment('KAIWE_FIREBASE_APP_CHECK_DEBUG'),
      'cloudModel': const String.fromEnvironment(
        'KAIWE_FIREBASE_CLOUD_MODEL',
        defaultValue: 'gemini-3.5-flash-lite',
      ),
      'cloudLocation': const String.fromEnvironment(
        'KAIWE_FIREBASE_AI_LOCATION',
        defaultValue: 'global',
      ),
    }).toJS,
  );
  return _FirebaseAIClient(allowCloud);
}

Future<OnDeviceModelStatus> firebaseOnDeviceModelStatus() async {
  String? status;
  try {
    status = (await _deviceStatus().toDart.timeout(
      const Duration(seconds: 3),
    )).toDart;
  } catch (_) {
    // Browser policies and settings can prevent the availability check.
  }
  return switch (status) {
    'available' => const OnDeviceModelStatus(
      true,
      'Chrome’s on-device model is ready.',
    ),
    'downloadable' => const OnDeviceModelStatus(
      false,
      'Chrome can prepare its on-device model when you first ask Kaiwe AI.',
    ),
    'downloading' => const OnDeviceModelStatus(
      false,
      'Chrome is preparing its on-device model. Try again shortly.',
    ),
    _ => const OnDeviceModelStatus(
      false,
      'Use a supported desktop Chrome browser with its on-device model enabled.',
    ),
  };
}

class _FirebaseAIClient implements InferenceClient {
  const _FirebaseAIClient(this._allowCloud);

  static int _nextRequest = 0;
  final bool Function() _allowCloud;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    final response = await _request(
      request,
      preferOnDevice: canRunOnDevice(request),
    );
    try {
      return _validated(request, response);
    } on InvalidInferenceResponseException {
      if (response.route != InferenceRoute.browserOnDevice || !_allowCloud()) {
        rethrow;
      }
      return _validated(
        request,
        await _request(request, preferOnDevice: false),
      );
    }
  }

  InferenceResponse _validated(
    InferenceRequest request,
    InferenceResponse response,
  ) {
    if (response.text.isEmpty) throw const InvalidInferenceResponseException();
    validateStructuredResponse(request, response.structured);
    return response;
  }

  InferenceRoute? _source(String? value) => switch (value?.toLowerCase()) {
    'on_device' => InferenceRoute.browserOnDevice,
    'in_cloud' => InferenceRoute.firebaseAI,
    _ => null,
  };

  Future<InferenceResponse> _request(
    InferenceRequest request, {
    required bool preferOnDevice,
    void Function(String, InferenceRoute)? onText,
  }) async {
    final cancellation = request.cancellationToken;
    cancellation?.throwIfCancelled();
    final allowCloud = _allowCloud();
    if (!allowCloud && !preferOnDevice) {
      throw const CloudInferenceRequiredException();
    }
    if (request.attachments.isEmpty &&
        (request.audioAssetPath != null || request.imageAssetPath != null)) {
      throw const InferenceUnavailableException(
        'Kaiwe AI did not receive the attachment. Select or record it again.',
      );
    }
    final id = '${_nextRequest++}'.toJS;
    final requestJson = jsonEncode({
      'id': id.toDart,
      'prompt': '${request.systemPrompt}\n\n${inferencePrompt(request)}',
      'allowCloud': allowCloud,
      'preferOnDevice': preferOnDevice,
      'expectsJson': request.expectsJson,
      if (request.validateStructured != null)
        'responseSchema': inferenceSchema(request),
      'maxOutputTokens': request.maxOutputTokens,
      'attachments': [
        for (final attachment in request.attachments)
          {
            'mimeType': attachment.mimeType,
            'data': base64Encode(attachment.bytes),
          },
      ],
    }).toJS;

    var active = true;
    try {
      final result = await awaitInference(
        _generate(
          requestJson,
          onText == null
              ? null
              : ((JSString delta, JSString source) {
                  final route = _source(source.toDart);
                  if (active && route != null) onText(delta.toDart, route);
                }).toJS,
        ).toDart,
        cancellation,
        const Duration(seconds: 120),
      );
      final payload = jsonDecode(result.toDart) as Map<String, dynamic>;
      final error = payload['error'];
      if (error is String) {
        if (!allowCloud && preferOnDevice) {
          throw CloudInferenceRequiredException(error);
        }
        throw InferenceUnavailableException(error);
      }
      final source =
          _source(payload['inferenceSource'] as String?) ??
          (throw const InvalidInferenceResponseException());
      final text = (payload['text'] as String?)?.trim() ?? '';
      if (text.isEmpty && source == InferenceRoute.firebaseAI) {
        throw const InvalidInferenceResponseException();
      }
      return InferenceResponse(
        route: source,
        text: text,
        structured: request.expectsJson ? parseInferenceJson(text) : const {},
      );
    } on TimeoutException {
      throw const InferenceUnavailableException(
        'Firebase AI timed out. Try again when the model is ready.',
      );
    } finally {
      active = false;
      _cancel(id);
    }
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) =>
      inferenceCallbackStream(request, (request, emit) async {
        InferenceRoute? currentSource;
        final buffer = StringBuffer();
        void onText(String delta, InferenceRoute source) {
          if (source != currentSource) {
            if (currentSource == InferenceRoute.browserOnDevice &&
                source == InferenceRoute.firebaseAI &&
                buffer.toString().trim().isNotEmpty) {
              emit(InferenceStreamChunk.cloudContinuation);
            }
            buffer.clear();
            currentSource = source;
          }
          if (delta.isEmpty) return;
          buffer.write(delta);
          emit(
            InferenceStreamChunk(
              route: source,
              textDelta: delta,
              accumulatedText: buffer.toString(),
            ),
          );
        }

        var response = await _request(
          request,
          preferOnDevice: canRunOnDevice(request),
          onText: onText,
        );
        try {
          _validated(request, response);
        } on InvalidInferenceResponseException {
          if (response.route != InferenceRoute.browserOnDevice ||
              !_allowCloud()) {
            rethrow;
          }
          onText('', InferenceRoute.firebaseAI);
          response = _validated(
            request,
            await _request(request, preferOnDevice: false, onText: onText),
          );
        }
        emit(
          InferenceStreamChunk(
            route: response.route,
            textDelta: buffer.isEmpty ? response.text : '',
            accumulatedText: response.text,
            structured: response.structured,
            done: true,
          ),
        );
      });
}
