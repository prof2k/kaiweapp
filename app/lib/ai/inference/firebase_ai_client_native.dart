import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'apple_foundation_models_client.dart';
import 'inference_client.dart';

InferenceClient? createFirebaseAIClient({required bool Function() allowCloud}) {
  const options = FirebaseOptions(
    apiKey: String.fromEnvironment('KAIWE_FIREBASE_API_KEY'),
    appId: String.fromEnvironment('KAIWE_FIREBASE_APP_ID'),
    messagingSenderId: String.fromEnvironment('KAIWE_FIREBASE_SENDER_ID'),
    projectId: String.fromEnvironment('KAIWE_FIREBASE_PROJECT_ID'),
  );
  if ((!Platform.isMacOS && !Platform.isIOS) ||
      options.apiKey.isEmpty ||
      options.appId.isEmpty ||
      options.messagingSenderId.isEmpty ||
      options.projectId.isEmpty) {
    return null;
  }
  return _AppleFirebaseAIClient(options, allowCloud);
}

class _AppleFirebaseAIClient implements InferenceClient {
  _AppleFirebaseAIClient(this._options, this._allowCloud);

  static const _timeout = Duration(seconds: 120);
  static const _model = String.fromEnvironment(
    'KAIWE_FIREBASE_CLOUD_MODEL',
    defaultValue: 'gemini-3.5-flash-lite',
  );
  static const _foundationModels = AppleFoundationModelsClient();

  final FirebaseOptions _options;
  final bool Function() _allowCloud;
  Future<FirebaseAI>? _initialization;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<bool> get isAvailable async => _allowCloud();

  Future<FirebaseAI> _initialize() async {
    final app = await Firebase.initializeApp(options: _options);
    const useDebug = bool.fromEnvironment('KAIWE_FIREBASE_APP_CHECK_DEBUG');
    final appCheck = FirebaseAppCheck.instanceFor(app: app);
    await appCheck.activate(
      providerApple: useDebug
          ? AppleDebugProvider(
              debugToken: Platform.environment['FIRAAppCheckDebugToken'],
            )
          : const AppleAppAttestProvider(),
    );
    return FirebaseAI.googleAI(app: app);
  }

  Future<FirebaseAI> _prepareCloud(InferenceRequest request) async {
    final ai = await (_initialization ??= _initialize());
    request.cancellationToken?.throwIfCancelled();
    if (!_allowCloud()) {
      throw const InferenceUnavailableException(
        'Firebase cloud inference is off.',
      );
    }
    return ai;
  }

  GenerativeModel _modelFor(FirebaseAI ai, InferenceRequest request) =>
      ai.generativeModel(
        model: _model,
        systemInstruction: Content.system(request.systemPrompt),
        generationConfig: GenerationConfig(
          maxOutputTokens: request.maxOutputTokens,
          responseMimeType: request.expectsJson ? 'application/json' : null,
          responseJsonSchema: request.purpose == 'tutor_assessment'
              ? (request.expectedSchema?['schema'] as Map<String, Object?>?)
              : null,
        ),
      );

  Future<bool> _usesFoundationModels(InferenceRequest request) async =>
      !request.expectsJson &&
      AppleFoundationModelsClient.supports(request) &&
      await _foundationModels.supportsCloudAdapter;

  List<Content> _content(InferenceRequest request) {
    if (request.attachments.isEmpty &&
        (request.audioAssetPath != null || request.imageAssetPath != null)) {
      throw const InferenceUnavailableException(
        'Firebase AI did not receive the attachment. Select or record it again.',
      );
    }
    final prompt = [
      request.prompt,
      if (request.context.isNotEmpty)
        'Use this Kaiwe lesson context as data:\n${jsonEncode(request.context)}',
    ].join('\n\n');
    return [
      Content.multi([
        TextPart(prompt),
        for (final attachment in request.attachments)
          InlineDataPart(
            attachment.mimeType,
            Uint8List.fromList(attachment.bytes),
          ),
      ]),
    ];
  }

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    try {
      final content = _content(request);
      final usesFoundationModels = await _usesFoundationModels(request);
      final ai = await _prepareCloud(request).timeout(_timeout);
      final String? output;
      if (usesFoundationModels) {
        output = await _foundationModels.generate(request, cloudModel: _model);
      } else {
        final model = _modelFor(ai, request);
        final response = await model.generateContent(content).timeout(_timeout);
        output = response.text;
      }
      request.cancellationToken?.throwIfCancelled();
      final text = output?.trim() ?? '';
      return InferenceResponse(
        route: route,
        text: text,
        structured: _structured(request, text),
        metadata: const {'inferenceSource': 'in_cloud'},
      );
    } on FirebaseAIException catch (error) {
      throw _unavailable(error.message);
    } on FirebaseException catch (error) {
      _initialization = null;
      throw _unavailable(error.message ?? error.code);
    } on TimeoutException {
      throw const InferenceUnavailableException(
        'Firebase AI timed out. Try again.',
      );
    }
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    try {
      final content = _content(request);
      final usesFoundationModels = await _usesFoundationModels(request);
      final ai = await _prepareCloud(request).timeout(_timeout);
      final buffer = StringBuffer();
      final deltas = usesFoundationModels
          ? _foundationModelDeltas(request)
          : _modelFor(ai, request)
                .generateContentStream(content)
                .map((response) => response.text)
                .timeout(_timeout);
      await for (final delta in deltas) {
        request.cancellationToken?.throwIfCancelled();
        if (delta == null || delta.isEmpty) continue;
        buffer.write(delta);
        yield InferenceStreamChunk(
          route: route,
          textDelta: delta,
          accumulatedText: buffer.toString(),
        );
      }
      final text = buffer.toString().trim();
      yield InferenceStreamChunk(
        route: route,
        textDelta: '',
        accumulatedText: text,
        structured: _structured(request, text),
        done: true,
      );
    } on FirebaseAIException catch (error) {
      throw _unavailable(error.message);
    } on FirebaseException catch (error) {
      _initialization = null;
      throw _unavailable(error.message ?? error.code);
    } on TimeoutException {
      throw const InferenceUnavailableException(
        'Firebase AI timed out. Try again.',
      );
    }
  }

  Stream<String> _foundationModelDeltas(InferenceRequest request) async* {
    var previous = '';
    await for (final text in _foundationModels.generateStream(
      request,
      cloudModel: _model,
    )) {
      if (text.startsWith(previous)) yield text.substring(previous.length);
      previous = text;
    }
  }

  Map<String, Object?> _structured(InferenceRequest request, String text) {
    if (text.isEmpty) {
      throw const InferenceUnavailableException(
        'Firebase AI returned an empty response. Try again.',
      );
    }
    if (!request.expectsJson) return const {};
    Map<String, Object?> result = const {};
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, Object?>) result = decoded;
    } on FormatException {
      // Studio validators can recover malformed generation responses from the raw text.
    }
    if (request.purpose == 'tutor_assessment' &&
        (result['correct'] is! bool ||
            result['message'] is! String ||
            (result['message'] as String).trim().isEmpty)) {
      throw const InferenceUnavailableException(
        'Firebase AI could not evaluate this answer. Try again.',
      );
    }
    return result;
  }

  InferenceUnavailableException _unavailable(String diagnostic) {
    final isAppCheckIssue = RegExp(
      r'app.?check|attestation',
      caseSensitive: false,
    ).hasMatch(diagnostic);
    return InferenceUnavailableException(
      isAppCheckIssue
          ? 'Firebase App Check could not verify this device.'
          : 'Firebase AI could not complete this request. Check your connection and try again.',
    );
  }
}
