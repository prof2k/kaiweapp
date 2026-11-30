import 'dart:async';
import 'dart:io';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'apple_foundation_models_client.dart';
import 'inference_client.dart';
import 'inference_policy.dart';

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

Future<OnDeviceModelStatus> firebaseOnDeviceModelStatus() =>
    const AppleFoundationModelsClient().modelStatus();

class _AppleFirebaseAIClient implements InferenceClient {
  _AppleFirebaseAIClient(this._options, this._allowCloud);

  static const _timeout = Duration(seconds: 120);
  static const _model = String.fromEnvironment(
    'KAIWE_FIREBASE_CLOUD_MODEL',
    defaultValue: 'gemini-3.5-flash-lite',
  );
  static const _location = String.fromEnvironment(
    'KAIWE_FIREBASE_AI_LOCATION',
    defaultValue: 'global',
  );
  static const _useDebugAppCheck = bool.fromEnvironment(
    'KAIWE_FIREBASE_APP_CHECK_DEBUG',
  );
  // Ad-hoc macOS builds cannot persist Firebase App Check tokens in Keychain.
  static final _useLimitedUseAppCheckTokens =
      Platform.isMacOS && _useDebugAppCheck;
  static const _foundationModels = AppleFoundationModelsClient();

  final FirebaseOptions _options;
  final bool Function() _allowCloud;
  Future<FirebaseAI>? _initialization;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<bool> get isAvailable async => _allowCloud();

  Future<FirebaseAI> _initialize() async {
    final app = Firebase.apps.isEmpty
        ? await Firebase.initializeApp(options: _options)
        : Firebase.app();
    const configuredDebugToken = String.fromEnvironment(
      'KAIWE_FIREBASE_APP_CHECK_DEBUG_TOKEN',
    );
    final appCheck = FirebaseAppCheck.instanceFor(app: app);
    await appCheck.activate(
      providerApple: _useDebugAppCheck
          ? AppleDebugProvider(
              debugToken: configuredDebugToken.isNotEmpty
                  ? configuredDebugToken
                  : Platform.environment['FIRAAppCheckDebugToken'],
            )
          : const AppleAppAttestProvider(),
    );
    return FirebaseAI.agentPlatform(
      app: app,
      location: _location,
      useLimitedUseAppCheckTokens: _useLimitedUseAppCheckTokens,
    );
  }

  void _requireCloud(InferenceRequest request) {
    request.cancellationToken?.throwIfCancelled();
    if (!_allowCloud()) {
      throw const CloudInferenceRequiredException();
    }
  }

  Future<FirebaseAI> _prepareCloud(InferenceRequest request) async {
    _requireCloud(request);
    final pending = _initialization ??= _initialize();
    try {
      final ai = await awaitInference(
        pending,
        request.cancellationToken,
        _timeout,
      );
      _requireCloud(request);
      return ai;
    } on InferenceCancelledException {
      rethrow;
    } catch (_) {
      if (identical(_initialization, pending)) _initialization = null;
      rethrow;
    }
  }

  GenerativeModel _modelFor(FirebaseAI ai, InferenceRequest request) =>
      ai.generativeModel(
        model: _model,
        systemInstruction: Content.system(request.systemPrompt),
        generationConfig: GenerationConfig(
          maxOutputTokens: request.maxOutputTokens,
          responseMimeType: request.expectsJson ? 'application/json' : null,
          responseJsonSchema: request.validateStructured != null
              ? inferenceSchema(request)
              : null,
        ),
      );

  List<Content> _content(InferenceRequest request) {
    if (request.attachments.isEmpty &&
        (request.audioAssetPath != null || request.imageAssetPath != null)) {
      throw const InferenceUnavailableException(
        'Kaiwe AI did not receive the attachment. Select or record it again.',
      );
    }
    return [
      Content.multi([
        TextPart(inferencePrompt(request)),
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
      final ai = await _prepareCloud(request);
      final useAdapter =
          !request.expectsJson &&
          request.attachments.isEmpty &&
          await _foundationModels.supportsCloudAdapter;
      _requireCloud(request);
      final output = useAdapter
          ? await _foundationModels.generate(
              request,
              cloud: (
                model: _model,
                location: _location,
                useLimitedUseAppCheckTokens: _useLimitedUseAppCheckTokens,
              ),
            )
          : (await awaitInference(
              _modelFor(ai, request).generateContent(content),
              request.cancellationToken,
              _timeout,
            )).text;
      final text = output?.trim() ?? '';
      return InferenceResponse(
        route: route,
        text: text,
        structured: _structured(request, text),
      );
    } on FirebaseAIException catch (error) {
      throw _unavailable(error.message);
    } on FirebaseException catch (error) {
      throw _unavailable(error.message ?? error.code);
    } on TimeoutException {
      throw const InferenceUnavailableException(
        'Firebase AI timed out. Try again.',
      );
    }
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) =>
      inferenceCallbackStream(request, _stream);

  Future<void> _stream(
    InferenceRequest request,
    void Function(InferenceStreamChunk) emit,
  ) async {
    StreamIterator<GenerateContentResponse>? responses;
    try {
      final content = _content(request);
      final ai = await _prepareCloud(request);
      if (request.purpose == 'student_tutor' &&
          !request.expectsJson &&
          request.attachments.isEmpty &&
          await _foundationModels.supportsCloudAdapter) {
        _requireCloud(request);
        await for (final chunk in _foundationModels.completeStream(
          request,
          cloud: (
            model: _model,
            location: _location,
            useLimitedUseAppCheckTokens: _useLimitedUseAppCheckTokens,
          ),
        )) {
          emit(chunk);
        }
        return;
      }
      final buffer = StringBuffer();
      responses = StreamIterator(
        _modelFor(ai, request).generateContentStream(content),
      );
      while (await awaitInference(
        responses.moveNext(),
        request.cancellationToken,
        _timeout,
      )) {
        final delta = responses.current.text;
        if (delta == null || delta.isEmpty) continue;
        buffer.write(delta);
        emit(
          InferenceStreamChunk(
            route: route,
            textDelta: delta,
            accumulatedText: buffer.toString(),
          ),
        );
      }
      request.cancellationToken?.throwIfCancelled();
      final text = buffer.toString().trim();
      emit(
        InferenceStreamChunk(
          route: route,
          textDelta: '',
          accumulatedText: text,
          structured: _structured(request, text),
          done: true,
        ),
      );
    } on FirebaseAIException catch (error) {
      throw _unavailable(error.message);
    } on FirebaseException catch (error) {
      throw _unavailable(error.message ?? error.code);
    } on TimeoutException {
      throw const InferenceUnavailableException(
        'Firebase AI timed out. Try again.',
      );
    } finally {
      unawaited(responses?.cancel());
    }
  }

  Map<String, Object?> _structured(InferenceRequest request, String text) {
    if (text.isEmpty) throw const InvalidInferenceResponseException();
    if (!request.expectsJson) return const {};
    final data = parseInferenceJson(text);
    validateStructuredResponse(request, data);
    return data;
  }

  InferenceUnavailableException _unavailable(String diagnostic) {
    final hint = diagnostic.toLowerCase();
    if (RegExp(r'app.?check|attestation').hasMatch(hint)) {
      return const InferenceUnavailableException(
        'Firebase App Check could not verify this device. Check the app setup and try again.',
      );
    }
    if (hint.contains('billing') ||
        hint.contains('paid tier') ||
        hint.contains('free tier')) {
      return const InferenceUnavailableException(
        'Gemini cloud access is unavailable for this Firebase project. Check the Gemini API billing setup and try again.',
      );
    }
    return const InferenceUnavailableException(
      'Firebase AI could not complete this request. Check your connection and try again.',
    );
  }
}
