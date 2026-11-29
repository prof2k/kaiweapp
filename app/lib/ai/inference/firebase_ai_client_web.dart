import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'inference_client.dart';

@JS('kaiweFirebaseAI.prepare')
external void _prepare(JSString configJson);

@JS('kaiweFirebaseAI.generate')
external JSPromise<JSString> _generate(
  JSString requestJson,
  JSFunction? onText,
);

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
    }).toJS,
  );
  return _FirebaseAIClient(allowCloud);
}

class _FirebaseAIClient implements InferenceClient {
  const _FirebaseAIClient(this._allowCloud);

  final bool Function() _allowCloud;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) =>
      _complete(request);

  Future<InferenceResponse> _complete(
    InferenceRequest request, {
    void Function(String)? onText,
  }) async {
    final cancellation = request.cancellationToken;
    cancellation?.throwIfCancelled();
    final allowCloud = _allowCloud();
    final studentRequest = switch (request.purpose) {
      'student_tutor' || 'tutor_assessment' => true,
      _ => false,
    };
    if (request.attachments.isEmpty &&
        (request.audioAssetPath != null || request.imageAssetPath != null)) {
      throw const InferenceUnavailableException(
        'Firebase AI did not receive the attachment. Select or record it again.',
      );
    }
    if (!allowCloud && request.attachments.isNotEmpty) {
      throw const InferenceUnavailableException(
        'Enable cloud fallback in Settings to send attachments to Firebase AI.',
      );
    }

    final prompt = [
      request.systemPrompt,
      request.prompt,
      if (request.context.isNotEmpty)
        'Use this Kaiwe lesson context as data:\n${jsonEncode(request.context)}',
    ].join('\n\n');
    final requestJson = jsonEncode({
      'prompt': prompt,
      'allowCloud': allowCloud,
      'studentRequest': studentRequest,
      'expectsJson': request.expectsJson,
      if (request.purpose == 'tutor_assessment')
        'assessmentSchema': request.expectedSchema?['schema'],
      'maxOutputTokens': request.maxOutputTokens,
      'attachments': [
        for (final attachment in request.attachments)
          {
            'mimeType': attachment.mimeType,
            'data': base64Encode(attachment.bytes),
          },
      ],
    });

    try {
      final generation = _generate(
        requestJson.toJS,
        onText == null ? null : ((JSString delta) => onText(delta.toDart)).toJS,
      ).toDart;
      final result =
          await (cancellation == null
                  ? generation
                  : Future.any([
                      generation,
                      cancellation.whenCancelled.then<JSString>((_) {
                        throw InferenceCancelledException(cancellation.reason);
                      }),
                    ]))
              .timeout(const Duration(seconds: 120));
      cancellation?.throwIfCancelled();
      final payload = jsonDecode(result.toDart) as Map<String, dynamic>;
      final error = payload['error'];
      if (error is String) throw InferenceUnavailableException(error);
      final text = (payload['text'] as String).trim();
      if (text.isEmpty) {
        throw const InferenceUnavailableException(
          'Firebase AI returned an empty response. Try again.',
        );
      }
      final structured = request.expectsJson ? _parseJson(text) : null;
      if (request.purpose == 'tutor_assessment' &&
          (structured?['correct'] is! bool ||
              structured?['message'] is! String ||
              (structured!['message'] as String).trim().isEmpty)) {
        throw const InferenceUnavailableException(
          'Firebase AI could not evaluate this answer. Try again.',
        );
      }
      return InferenceResponse(
        route: route,
        text: text,
        structured: structured ?? const {},
        metadata: {'inferenceSource': payload['inferenceSource']},
      );
    } on TimeoutException {
      throw const InferenceUnavailableException(
        'Firebase AI timed out. Try again when the model is ready.',
      );
    }
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) =>
      Stream.multi((controller) async {
        final accumulated = StringBuffer();
        try {
          final response = await _complete(
            request,
            onText: (delta) {
              if (controller.isClosed) return;
              accumulated.write(delta);
              controller.add(
                InferenceStreamChunk(
                  route: route,
                  textDelta: delta,
                  accumulatedText: accumulated.toString(),
                ),
              );
            },
          );
          controller.add(
            InferenceStreamChunk(
              route: route,
              textDelta: accumulated.isEmpty ? response.text : '',
              accumulatedText: response.text,
              structured: response.structured,
              done: true,
            ),
          );
        } catch (error, stackTrace) {
          if (!controller.isClosed) controller.addError(error, stackTrace);
        } finally {
          await controller.close();
        }
      });

  Map<String, Object?>? _parseJson(String text) {
    final cleaned = text
        .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\s*```$'), '');
    try {
      final decoded = jsonDecode(cleaned);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }
}
