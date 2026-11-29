import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../debug/generation_debug_log.dart';
import 'inference_client.dart';

class OpenRouterGemmaClient implements InferenceClient {
  const OpenRouterGemmaClient({
    String? apiKeyOverride,
    String Function()? apiKeyLookup,
    String Function(InferenceRequest request)? modelLookup,
    InferenceRoute routeOverride = InferenceRoute.openRouter,
    String providerName = 'OpenRouter',
    String providerMetadataName = 'openRouter',
    String endpoint = _endpoint,
    bool useDefaultApiKeyFallback = true,
    bool transcribeAudio = true,
    bool sendResponseFormat = true,
    bool supportsJsonObjectFallback = true,
    Dio? dio,
    @visibleForTesting Future<void> Function(Duration)? delay,
    @visibleForTesting double Function()? randomDouble,
    @visibleForTesting DateTime Function()? now,
    Duration connectTimeout = const Duration(seconds: 15),
    Duration sendTimeout = const Duration(seconds: 30),
    Duration requestTimeout = const Duration(minutes: 2),
    Duration streamIdleTimeout = const Duration(seconds: 45),
    int maxAttempts = 3,
    Duration baseRetryDelay = const Duration(milliseconds: 500),
    Duration maxRetryDelay = const Duration(seconds: 30),
  }) : _apiKeyOverride = apiKeyOverride,
       _apiKeyLookup = apiKeyLookup,
       _modelLookup = modelLookup,
       _routeOverride = routeOverride,
       _providerName = providerName,
       _providerMetadataName = providerMetadataName,
       _endpointOverride = endpoint,
       _useDefaultApiKeyFallback = useDefaultApiKeyFallback,
       _transcribeAudioAttachments = transcribeAudio,
       _sendResponseFormat = sendResponseFormat,
       _supportsJsonObjectFallback = supportsJsonObjectFallback,
       _dioOverride = dio,
       _delayOverride = delay,
       _randomDoubleOverride = randomDouble,
       _nowOverride = now,
       _connectTimeout = connectTimeout,
       _sendTimeout = sendTimeout,
       _requestTimeout = requestTimeout,
       _streamIdleTimeout = streamIdleTimeout,
       _maxAttempts = maxAttempts,
       _baseRetryDelay = baseRetryDelay,
       _maxRetryDelay = maxRetryDelay,
       assert(maxAttempts > 0);

  static const studioModel = 'openai/gpt-5.6-sol';
  static const playgroundModel = 'openai/gpt-5.6-luna';
  static const model = studioModel;
  static const transcriptionModel = 'openai/gpt-4o-mini-transcribe';
  static const _endpoint = 'https://openrouter.ai/api/v1/chat/completions';
  static const _transcriptionEndpoint =
      'https://openrouter.ai/api/v1/audio/transcriptions';
  static const _dartDefineApiKey = String.fromEnvironment('OPENROUTER_API_KEY');
  static final _retryRandom = Random();
  final String? _apiKeyOverride;
  final String Function()? _apiKeyLookup;
  final String Function(InferenceRequest request)? _modelLookup;
  final InferenceRoute _routeOverride;
  final String _providerName;
  final String _providerMetadataName;
  final String _endpointOverride;
  final bool _useDefaultApiKeyFallback;
  final bool _transcribeAudioAttachments;
  final bool _sendResponseFormat;
  final bool _supportsJsonObjectFallback;
  final Dio? _dioOverride;
  final Future<void> Function(Duration)? _delayOverride;
  final double Function()? _randomDoubleOverride;
  final DateTime Function()? _nowOverride;
  final Duration _connectTimeout;
  final Duration _sendTimeout;
  final Duration _requestTimeout;
  final Duration _streamIdleTimeout;
  final int _maxAttempts;
  final Duration _baseRetryDelay;
  final Duration _maxRetryDelay;

  @visibleForTesting
  Map<String, Object?> tryParseStructuredForTesting(String text) {
    return _tryParseStructured(text);
  }

  String get _apiKey {
    final override = _apiKeyOverride?.trim() ?? '';
    if (override.isNotEmpty) return override;
    final savedKey = _apiKeyLookup?.call().trim() ?? '';
    if (savedKey.isNotEmpty) return savedKey;
    if (!_useDefaultApiKeyFallback) return '';
    if (_dartDefineApiKey.isNotEmpty) return _dartDefineApiKey;
    if (kIsWeb) return '';
    return Platform.environment['OPENROUTER_API_KEY']?.trim() ?? '';
  }

  @override
  InferenceRoute get route => _routeOverride;

  @override
  Future<bool> get isAvailable async => _apiKey.isNotEmpty;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    request.cancellationToken?.throwIfCancelled();
    final apiKey = _apiKey;
    if (apiKey.isEmpty) {
      throw InferenceUnavailableException(
        '$_providerName is not configured. Enter its API key in Kaiwe Settings.',
      );
    }
    final preparedRequest = _transcribeAudioAttachments
        ? await _withAudioTranscripts(request, apiKey)
        : request;

    try {
      return await _completeWithFormat(
        preparedRequest,
        _responseFormatFor(preparedRequest),
        apiKey,
      );
    } on _RetryOpenRouterJsonObject {
      return _completeWithFormat(preparedRequest, const {
        'type': 'json_object',
      }, apiKey);
    }
  }

  Future<InferenceResponse> _completeWithFormat(
    InferenceRequest request,
    Map<String, Object?>? responseFormat,
    String apiKey,
  ) async {
    final dio = _dioOverride ?? Dio();
    final ownsDio = _dioOverride == null;
    try {
      for (var attempt = 1; attempt <= _maxAttempts; attempt++) {
        request.cancellationToken?.throwIfCancelled();
        final cancelToken = CancelToken();
        _linkCancellation(request.cancellationToken, cancelToken);
        try {
          _logRequestStart(
            request: request,
            responseFormat: responseFormat,
            streaming: false,
            attempt: attempt,
          );
          final response = await _post<String>(
            dio: dio,
            request: request,
            responseFormat: responseFormat,
            apiKey: apiKey,
            streaming: false,
            cancelToken: cancelToken,
          );
          final statusCode = response.statusCode ?? 0;
          final responseBody = response.data ?? '';

          if (_shouldRetryWithJsonObject(
            statusCode,
            request,
            responseBody,
            responseFormat,
          )) {
            throw const _RetryOpenRouterJsonObject();
          }
          if (statusCode != HttpStatus.ok) {
            throw _failureFromHttpResponse(
              statusCode,
              responseBody,
              response.headers,
            );
          }

          final decoded = json.decode(responseBody);
          if (decoded is! Map<String, dynamic>) {
            throw const FormatException(
              'OpenRouter response root was not a JSON object.',
            );
          }
          final embeddedFailure = _embeddedFailure(decoded);
          if (embeddedFailure != null) throw embeddedFailure;

          final choices = decoded['choices'];
          if (choices is! List || choices.isEmpty) {
            throw const FormatException(
              'OpenRouter response did not include a completion choice.',
            );
          }
          final firstChoice = choices.first;
          if (firstChoice is! Map) {
            throw const FormatException(
              'OpenRouter completion choice was malformed.',
            );
          }
          final rawMessage = firstChoice['message'];
          if (rawMessage is! Map) {
            throw const FormatException(
              'OpenRouter completion did not include a message.',
            );
          }
          final message = Map<String, dynamic>.from(rawMessage);
          final text = message['content'] as String? ?? '';
          final toolCalls = _toolCallsFromMessage(message);
          final finishReason = firstChoice['finish_reason']?.toString();
          GenerationDebugLog.gemma('complete response received', {
            'provider': _providerMetadataName,
            'route': route.name,
            'responseLength': text.length,
            'toolCalls': toolCalls.length,
            'finishReason': finishReason,
            'attempt': attempt,
          });

          return InferenceResponse(
            route: route,
            text: text,
            structured: _tryParseStructured(text),
            toolCalls: toolCalls,
            metadata: {
              'provider': _providerMetadataName,
              'model': _modelFor(request),
              'finishReason': ?finishReason,
            },
          );
        } catch (error) {
          request.cancellationToken?.throwIfCancelled();
          if (error is _RetryOpenRouterJsonObject) rethrow;
          if (_canRetry(error, attempt: attempt, emittedContent: false)) {
            await _waitBeforeRetry(
              error,
              attempt: attempt,
              responseFormat: responseFormat,
              streaming: false,
              cancellationToken: request.cancellationToken,
            );
            continue;
          }
          throw _asInferenceUnavailable(error, streaming: false);
        } finally {
          if (!cancelToken.isCancelled) {
            cancelToken.cancel('OpenRouter request finished.');
          }
        }
      }
      throw const InferenceUnavailableException(
        'OpenRouter request exhausted its retry attempts.',
      );
    } finally {
      if (ownsDio) dio.close(force: true);
    }
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    request.cancellationToken?.throwIfCancelled();
    final apiKey = _apiKey;
    if (apiKey.isEmpty) {
      throw InferenceUnavailableException(
        '$_providerName is not configured. Enter its API key in Kaiwe Settings.',
      );
    }
    final preparedRequest = _transcribeAudioAttachments
        ? await _withAudioTranscripts(request, apiKey)
        : request;

    try {
      await for (final chunk in _streamWithFormat(
        preparedRequest,
        _responseFormatFor(preparedRequest),
        apiKey,
      )) {
        yield chunk;
      }
    } on _RetryOpenRouterJsonObject {
      await for (final chunk in _streamWithFormat(preparedRequest, const {
        'type': 'json_object',
      }, apiKey)) {
        yield chunk;
      }
    }
  }

  Stream<InferenceStreamChunk> _streamWithFormat(
    InferenceRequest request,
    Map<String, Object?>? responseFormat,
    String apiKey,
  ) async* {
    final dio = _dioOverride ?? Dio();
    final ownsDio = _dioOverride == null;
    try {
      for (var attempt = 1; attempt <= _maxAttempts; attempt++) {
        request.cancellationToken?.throwIfCancelled();
        var emittedContent = false;
        try {
          _logRequestStart(
            request: request,
            responseFormat: responseFormat,
            streaming: true,
            attempt: attempt,
          );
          await for (final chunk in _streamAttempt(
            dio: dio,
            request: request,
            responseFormat: responseFormat,
            apiKey: apiKey,
          )) {
            if (chunk.textDelta.isNotEmpty) emittedContent = true;
            yield chunk;
          }
          return;
        } catch (error) {
          request.cancellationToken?.throwIfCancelled();
          if (error is _RetryOpenRouterJsonObject) rethrow;
          if (_canRetry(
            error,
            attempt: attempt,
            emittedContent: emittedContent,
          )) {
            await _waitBeforeRetry(
              error,
              attempt: attempt,
              responseFormat: responseFormat,
              streaming: true,
              cancellationToken: request.cancellationToken,
            );
            continue;
          }
          throw _asInferenceUnavailable(error, streaming: true);
        }
      }
      throw const InferenceUnavailableException(
        'OpenRouter stream exhausted its retry attempts.',
      );
    } finally {
      if (ownsDio) dio.close(force: true);
    }
  }

  Stream<InferenceStreamChunk> _streamAttempt({
    required Dio dio,
    required InferenceRequest request,
    required Map<String, Object?>? responseFormat,
    required String apiKey,
  }) async* {
    final cancelToken = CancelToken();
    _linkCancellation(request.cancellationToken, cancelToken);
    try {
      final response = await _post<ResponseBody>(
        dio: dio,
        request: request,
        responseFormat: responseFormat,
        apiKey: apiKey,
        streaming: true,
        cancelToken: cancelToken,
      );
      final statusCode = response.statusCode ?? 0;
      final body = response.data;
      if (body == null) {
        throw const _OpenRouterTransportFailure(
          'OpenRouter streaming response had no body.',
        );
      }

      if (statusCode != HttpStatus.ok) {
        final errorText = await _readBodyWithTimeout(body.stream, cancelToken);
        if (_shouldRetryWithJsonObject(
          statusCode,
          request,
          errorText,
          responseFormat,
        )) {
          throw const _RetryOpenRouterJsonObject();
        }
        throw _failureFromHttpResponse(statusCode, errorText, response.headers);
      }

      final buffer = StringBuffer();
      var chunkCount = 0;
      var sawCompletionMarker = false;
      var sawTerminalChoice = false;
      final timedStream = body.stream.timeout(
        _streamIdleTimeout,
        onTimeout: (sink) {
          cancelToken.cancel('OpenRouter stream became idle.');
          sink.addError(
            TimeoutException(
              'OpenRouter stream received no data before the idle timeout.',
              _streamIdleTimeout,
            ),
          );
          sink.close();
        },
      );
      await for (final line
          in utf8.decoder.bind(timedStream).transform(const LineSplitter())) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith(':')) continue;
        if (!trimmed.startsWith('data:')) continue;
        final payload = trimmed.substring(5).trim();
        if (payload == '[DONE]') {
          sawCompletionMarker = true;
          break;
        }

        final decoded = json.decode(payload);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException(
            'OpenRouter stream event was not a JSON object.',
          );
        }
        final error = decoded['error'];
        if (error is Map) {
          throw _failureFromErrorObject(
            error,
            fallbackStatus: HttpStatus.ok,
            rawBody: payload,
          );
        }

        final choices = decoded['choices'];
        if (choices is! List || choices.isEmpty) continue;
        final firstChoice = choices.first;
        if (firstChoice is! Map) continue;
        final finishReason = firstChoice['finish_reason'];
        if (finishReason != null && finishReason != 'error') {
          sawTerminalChoice = true;
        }
        final delta = firstChoice['delta'];
        if (delta is! Map) continue;
        final content = delta['content'];
        if (content is! String || content.isEmpty) continue;

        buffer.write(content);
        chunkCount++;
        final accumulated = buffer.toString();
        final structured = _tryParseStructured(accumulated);
        if (GenerationDebugLog.shouldSampleStreamEvent(
          chunkCount,
          structured: structured.isNotEmpty,
        )) {
          GenerationDebugLog.gemma('stream chunk received', {
            'chunk': chunkCount,
            'chunkLength': content.length,
            'totalLength': accumulated.length,
          });
        }
        yield InferenceStreamChunk(
          route: route,
          textDelta: content,
          accumulatedText: accumulated,
          structured: structured,
        );
      }

      if (!sawCompletionMarker && !sawTerminalChoice) {
        throw const _OpenRouterTransportFailure(
          'OpenRouter stream ended before a completion marker.',
        );
      }
      final accumulated = buffer.toString();
      GenerationDebugLog.gemma('stream response end', {
        'chunks': chunkCount,
        'totalLength': accumulated.length,
      });
      yield InferenceStreamChunk(
        route: route,
        textDelta: '',
        accumulatedText: accumulated,
        structured: _tryParseStructured(accumulated),
        done: true,
      );
    } finally {
      if (!cancelToken.isCancelled) {
        cancelToken.cancel('OpenRouter stream finished.');
      }
    }
  }

  Future<Response<T>> _post<T>({
    required Dio dio,
    required InferenceRequest request,
    required Map<String, Object?>? responseFormat,
    required String apiKey,
    required bool streaming,
    required CancelToken cancelToken,
  }) {
    final future = dio.post<T>(
      _endpointOverride,
      data: _requestBody(request, responseFormat, streaming: streaming),
      cancelToken: cancelToken,
      options: Options(
        responseType: streaming ? ResponseType.stream : ResponseType.plain,
        connectTimeout: _connectTimeout,
        sendTimeout: _sendTimeout,
        receiveTimeout: _requestTimeout,
        headers: {
          Headers.contentTypeHeader: Headers.jsonContentType,
          'Authorization': 'Bearer $apiKey',
          if (route == InferenceRoute.openRouter) ...{
            'HTTP-Referer': 'https://kaiwe.studio',
            'X-Title': 'Kaiwe Studio',
          },
        },
        receiveDataWhenStatusError: true,
        validateStatus: (_) => true,
      ),
    );
    return future.timeout(
      _requestTimeout,
      onTimeout: () {
        cancelToken.cancel('OpenRouter request timed out.');
        throw TimeoutException(
          'OpenRouter did not respond before the request timeout.',
          _requestTimeout,
        );
      },
    );
  }

  Map<String, Object?> _requestBody(
    InferenceRequest request,
    Map<String, Object?>? responseFormat, {
    required bool streaming,
  }) {
    return {
      'model': _modelFor(request),
      'temperature': 0.3,
      if (request.maxOutputTokens != null)
        if (route == InferenceRoute.cerebras)
          'max_completion_tokens': request.maxOutputTokens
        else
          'max_tokens': request.maxOutputTokens,
      if (_modelFor(request) == studioModel) 'reasoning_effort': 'medium',
      if (streaming) 'stream': true,
      ...?responseFormat == null ? null : {'response_format': responseFormat},
      if (request.tools.isNotEmpty)
        'tools': [for (final tool in request.tools) tool.toJson()],
      if (request.toolChoice != null) 'tool_choice': request.toolChoice,
      if (route == InferenceRoute.openRouter &&
          (responseFormat != null || request.tools.isNotEmpty))
        'provider': const {'require_parameters': true},
      'messages': [
        if (request.systemPrompt.isNotEmpty)
          {'role': 'system', 'content': request.systemPrompt},
        {'role': 'user', 'content': _requestContent(request)},
      ],
    };
  }

  Future<InferenceRequest> _withAudioTranscripts(
    InferenceRequest request,
    String apiKey,
  ) async {
    final audioAttachments = request.attachments
        .where((attachment) => attachment.isAudio)
        .toList(growable: false);
    if (audioAttachments.isEmpty) return request;

    final transcripts = <String>[];
    for (final attachment in audioAttachments) {
      final transcript = await _transcribeAudio(
        attachment,
        apiKey,
        request.cancellationToken,
      );
      transcripts.add('${attachment.name}: $transcript');
    }

    return InferenceRequest(
      systemPrompt: request.systemPrompt,
      prompt: [
        request.prompt,
        '',
        'Transcribed audio attachments:',
        for (final transcript in transcripts) '- $transcript',
      ].join('\n'),
      context: request.context,
      imageAssetPath: request.imageAssetPath,
      audioAssetPath: request.audioAssetPath,
      attachments: request.attachments
          .where((attachment) => !attachment.isAudio)
          .toList(growable: false),
      expectedSchema: request.expectedSchema,
      tools: request.tools,
      toolChoice: request.toolChoice,
      purpose: request.purpose,
      maxOutputTokens: request.maxOutputTokens,
      cancellationToken: request.cancellationToken,
    );
  }

  Future<String> _transcribeAudio(
    InferenceAttachment attachment,
    String apiKey,
    InferenceCancellationToken? cancellationToken,
  ) async {
    final dio = _dioOverride ?? Dio();
    final ownsDio = _dioOverride == null;
    try {
      for (var attempt = 1; attempt <= _maxAttempts; attempt++) {
        cancellationToken?.throwIfCancelled();
        final cancelToken = CancelToken();
        _linkCancellation(cancellationToken, cancelToken);
        try {
          GenerationDebugLog.gemma('audio transcription request start', {
            'provider': 'openRouter',
            'model': transcriptionModel,
            'format': _audioFormat(attachment.mimeType, attachment.name),
            'bytes': attachment.bytes.length,
            'attempt': attempt,
            'maxAttempts': _maxAttempts,
          });
          final future = dio.post<String>(
            _transcriptionEndpoint,
            data: {
              'model': transcriptionModel,
              'language': 'en',
              'input_audio': {
                'data': base64Encode(attachment.bytes),
                'format': _audioFormat(attachment.mimeType, attachment.name),
              },
              'provider': const {'require_parameters': true},
            },
            cancelToken: cancelToken,
            options: Options(
              responseType: ResponseType.plain,
              connectTimeout: _connectTimeout,
              sendTimeout: _sendTimeout,
              receiveTimeout: _requestTimeout,
              headers: {
                Headers.contentTypeHeader: Headers.jsonContentType,
                'Authorization': 'Bearer $apiKey',
                'HTTP-Referer': 'https://kaiwe.studio',
                'X-Title': 'Kaiwe Studio',
              },
              receiveDataWhenStatusError: true,
              validateStatus: (_) => true,
            ),
          );
          final response = await future.timeout(
            _requestTimeout,
            onTimeout: () {
              cancelToken.cancel('OpenRouter transcription timed out.');
              throw TimeoutException(
                'OpenRouter audio transcription did not respond before the request timeout.',
                _requestTimeout,
              );
            },
          );
          final statusCode = response.statusCode ?? 0;
          final responseBody = response.data ?? '';
          if (statusCode != HttpStatus.ok) {
            throw _failureFromHttpResponse(
              statusCode,
              responseBody,
              response.headers,
            );
          }
          final decoded = json.decode(responseBody);
          if (decoded is! Map) {
            throw const FormatException(
              'OpenRouter transcription response was not a JSON object.',
            );
          }
          final transcript = decoded['text']?.toString().trim() ?? '';
          if (transcript.isEmpty) {
            throw const FormatException(
              'OpenRouter transcription response did not include text.',
            );
          }
          GenerationDebugLog.gemma('audio transcription response received', {
            'provider': 'openRouter',
            'model': transcriptionModel,
            'transcriptLength': transcript.length,
            'attempt': attempt,
          });
          return transcript;
        } catch (error) {
          cancellationToken?.throwIfCancelled();
          if (_canRetry(error, attempt: attempt, emittedContent: false)) {
            await _waitBeforeRetry(
              error,
              attempt: attempt,
              responseFormat: null,
              streaming: false,
              cancellationToken: cancellationToken,
            );
            continue;
          }
          throw _asInferenceUnavailable(error, streaming: false);
        } finally {
          if (!cancelToken.isCancelled) {
            cancelToken.cancel('OpenRouter transcription finished.');
          }
        }
      }
      throw const InferenceUnavailableException(
        'OpenRouter audio transcription exhausted its retry attempts.',
      );
    } finally {
      if (ownsDio) dio.close(force: true);
    }
  }

  Future<String> _readBodyWithTimeout(
    Stream<List<int>> stream,
    CancelToken cancelToken,
  ) {
    return utf8.decoder
        .bind(stream)
        .join()
        .timeout(
          _requestTimeout,
          onTimeout: () {
            cancelToken.cancel('OpenRouter error response timed out.');
            throw TimeoutException(
              'OpenRouter error response did not finish before the timeout.',
              _requestTimeout,
            );
          },
        );
  }

  void _logRequestStart({
    required InferenceRequest request,
    required Map<String, Object?>? responseFormat,
    required bool streaming,
    required int attempt,
  }) {
    GenerationDebugLog.gemma(
      streaming ? 'stream request start' : 'complete request start',
      {
        'provider': _providerMetadataName,
        'model': _modelFor(request),
        'streaming': streaming,
        'responseFormat': responseFormat?['type'],
        'promptLength': request.prompt.length,
        'systemPromptLength': request.systemPrompt.length,
        'attachmentCount': request.attachments.length,
        'attempt': attempt,
        'maxAttempts': _maxAttempts,
      },
    );
  }

  bool _canRetry(
    Object error, {
    required int attempt,
    required bool emittedContent,
  }) {
    return !emittedContent &&
        attempt < _maxAttempts &&
        _isRetryableError(error);
  }

  bool _isRetryableError(Object error) {
    if (error is _OpenRouterApiFailure) return error.retryable;
    if (error is _OpenRouterTransportFailure || error is TimeoutException) {
      return true;
    }
    if (error is DioException) {
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.connectionError:
          return true;
        case DioExceptionType.unknown:
          final cause = error.error;
          return cause is IOException || cause is TimeoutException;
        case DioExceptionType.badCertificate:
        case DioExceptionType.badResponse:
        case DioExceptionType.cancel:
          return false;
      }
    }
    return error is IOException;
  }

  Future<void> _waitBeforeRetry(
    Object error, {
    required int attempt,
    required Map<String, Object?>? responseFormat,
    required bool streaming,
    InferenceCancellationToken? cancellationToken,
  }) async {
    cancellationToken?.throwIfCancelled();
    final retryAfter = error is _OpenRouterApiFailure ? error.retryAfter : null;
    final delay = retryAfter == null
        ? _exponentialBackoff(attempt)
        : _capRetryDelay(retryAfter);
    GenerationDebugLog.gemma('OpenRouter retry scheduled', {
      'streaming': streaming,
      'responseFormat': responseFormat?['type'],
      'failedAttempt': attempt,
      'nextAttempt': attempt + 1,
      'maxAttempts': _maxAttempts,
      'delayMs': delay.inMilliseconds,
      'reason': _retryReason(error),
    });
    final override = _delayOverride;
    final delayFuture = override != null
        ? override(delay)
        : Future<void>.delayed(delay);
    if (cancellationToken == null) {
      await delayFuture;
      return;
    }
    await Future.any([delayFuture, cancellationToken.whenCancelled]);
    cancellationToken.throwIfCancelled();
  }

  void _linkCancellation(
    InferenceCancellationToken? source,
    CancelToken destination,
  ) {
    if (source == null) return;
    source.throwIfCancelled();
    unawaited(
      source.whenCancelled.then((_) {
        if (!destination.isCancelled) destination.cancel(source.reason);
      }),
    );
  }

  Duration _exponentialBackoff(int failedAttempt) {
    var microseconds = _baseRetryDelay.inMicroseconds;
    for (var i = 1; i < failedAttempt; i++) {
      microseconds = min(microseconds * 2, _maxRetryDelay.inMicroseconds);
    }
    final random = (_randomDoubleOverride?.call() ?? _retryRandom.nextDouble())
        .clamp(0.0, 1.0);
    final jittered = (microseconds * (0.8 + (random * 0.4))).round();
    return _capRetryDelay(Duration(microseconds: jittered));
  }

  Duration _capRetryDelay(Duration delay) {
    return delay > _maxRetryDelay ? _maxRetryDelay : delay;
  }

  String _retryReason(Object error) {
    if (error is _OpenRouterApiFailure) {
      return 'http_${error.statusCode}';
    }
    if (error is DioException) return error.type.name;
    if (error is TimeoutException) return 'timeout';
    if (error is _OpenRouterTransportFailure) return 'transport';
    return error.runtimeType.toString();
  }

  _OpenRouterApiFailure _failureFromHttpResponse(
    int statusCode,
    String responseBody,
    Headers headers,
  ) {
    Map? errorObject;
    try {
      final decoded = json.decode(responseBody);
      if (decoded is Map && decoded['error'] is Map) {
        errorObject = decoded['error'] as Map;
      }
    } catch (_) {
      // Preserve non-JSON provider error bodies in the surfaced exception.
    }
    return _failureFromErrorObject(
      errorObject,
      fallbackStatus: statusCode,
      rawBody: responseBody,
      retryAfter: _retryAfter(headers),
    );
  }

  _OpenRouterApiFailure? _embeddedFailure(Map<String, dynamic> response) {
    final topLevelError = response['error'];
    if (topLevelError is Map) {
      return _failureFromErrorObject(
        topLevelError,
        fallbackStatus: HttpStatus.ok,
        rawBody: json.encode(topLevelError),
      );
    }
    final choices = response['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) {
      return null;
    }
    final choiceError = (choices.first as Map)['error'];
    if (choiceError is! Map) return null;
    return _failureFromErrorObject(
      choiceError,
      fallbackStatus: HttpStatus.ok,
      rawBody: json.encode(choiceError),
    );
  }

  _OpenRouterApiFailure _failureFromErrorObject(
    Map? error, {
    required int fallbackStatus,
    required String rawBody,
    Duration? retryAfter,
  }) {
    final rawCode = error?['code'];
    final numericCode = rawCode is num
        ? rawCode.toInt()
        : int.tryParse(rawCode?.toString() ?? '');
    final metadata = error?['metadata'];
    final errorType = metadata is Map
        ? metadata['error_type']?.toString()
        : null;
    final stringCode = rawCode?.toString();
    var statusCode = fallbackStatus;
    if (fallbackStatus == HttpStatus.ok) {
      statusCode = numericCode ?? _statusForErrorType(errorType ?? stringCode);
    }
    final retryable =
        _isTransientStatus(statusCode) ||
        _isTransientErrorType(errorType) ||
        _isTransientErrorType(stringCode);
    final message = error?['message']?.toString().trim();
    return _OpenRouterApiFailure(
      statusCode: statusCode,
      body: rawBody,
      message: message == null || message.isEmpty ? null : message,
      retryable: retryable,
      retryAfter: retryAfter,
    );
  }

  int _statusForErrorType(String? errorType) {
    if (errorType == 'rate_limit_exceeded') return HttpStatus.tooManyRequests;
    if (errorType == 'timeout') return HttpStatus.requestTimeout;
    if (_isTransientErrorType(errorType)) {
      return HttpStatus.badGateway;
    }
    return 0;
  }

  bool _isTransientErrorType(String? errorType) {
    return const {
      'rate_limit_exceeded',
      'provider_overloaded',
      'provider_unavailable',
      'server',
      'server_error',
      'timeout',
    }.contains(errorType);
  }

  bool _isTransientStatus(int statusCode) {
    return statusCode == HttpStatus.requestTimeout ||
        statusCode == HttpStatus.tooManyRequests ||
        statusCode >= HttpStatus.internalServerError && statusCode <= 599;
  }

  Duration? _retryAfter(Headers headers) {
    final raw = headers.value('retry-after')?.trim();
    if (raw == null || raw.isEmpty) return null;
    final seconds = double.tryParse(raw);
    if (seconds != null && seconds >= 0) {
      return Duration(milliseconds: (seconds * 1000).round());
    }
    try {
      final retryAt = HttpDate.parse(raw).toUtc();
      final now = (_nowOverride?.call() ?? DateTime.now()).toUtc();
      final delay = retryAt.difference(now);
      return delay.isNegative ? Duration.zero : delay;
    } on FormatException {
      return null;
    }
  }

  InferenceUnavailableException _asInferenceUnavailable(
    Object error, {
    required bool streaming,
  }) {
    if (error is InferenceUnavailableException) return error;
    if (error is _OpenRouterApiFailure) {
      final body = error.body.trim();
      final detail = error.message ?? (body.isEmpty ? 'Unknown error' : body);
      return InferenceUnavailableException(
        '$_providerName returned status ${error.statusCode}: '
        '${_shortError(detail)}',
      );
    }
    if (error is TimeoutException) {
      return InferenceUnavailableException(
        streaming
            ? '$_providerName streaming request timed out: ${error.message}'
            : '$_providerName request timed out: ${error.message}',
      );
    }
    if (error is _OpenRouterTransportFailure) {
      return InferenceUnavailableException(error.message);
    }
    return InferenceUnavailableException(
      streaming
          ? 'Failed to stream from $_providerName: $error'
          : 'Failed to communicate with $_providerName: $error',
    );
  }

  String _shortError(String text) {
    const maxLength = 1200;
    if (text.length <= maxLength) return text;
    return '${text.substring(0, maxLength)}...';
  }

  Object _requestContent(InferenceRequest request) {
    final text = [
      request.prompt,
      if (request.context.isNotEmpty) ...[
        '',
        'Kaiwe structured context:',
        const JsonEncoder.withIndent('  ').convert(request.context),
      ],
    ].join('\n');
    if (request.attachments.isEmpty) return text;
    return [
      {'type': 'text', 'text': text},
      for (final attachment in request.attachments)
        if (attachment.isImage)
          {
            'type': 'image_url',
            'image_url': {
              'url':
                  'data:${attachment.mimeType};base64,${base64Encode(attachment.bytes)}',
            },
          }
        else if (attachment.isAudio)
          {
            'type': 'input_audio',
            'input_audio': {
              'data': base64Encode(attachment.bytes),
              'format': _audioFormat(attachment.mimeType, attachment.name),
            },
          },
    ];
  }

  String _audioFormat(String mimeType, String name) {
    final lowerName = name.toLowerCase();
    if (mimeType.contains('mpeg') || lowerName.endsWith('.mp3')) return 'mp3';
    if (mimeType.contains('wav') || lowerName.endsWith('.wav')) return 'wav';
    if (mimeType.contains('mp4') ||
        lowerName.endsWith('.m4a') ||
        lowerName.endsWith('.aac')) {
      return 'mp4';
    }
    return 'mp3';
  }

  Map<String, Object?> _responseFormat(InferenceRequest request) {
    final schema = request.expectedSchema;
    if (schema != null && schema['name'] is String && schema['schema'] is Map) {
      return {'type': 'json_schema', 'json_schema': schema};
    }
    return {'type': 'json_object'};
  }

  Map<String, Object?>? _responseFormatFor(InferenceRequest request) {
    if (!_sendResponseFormat || !request.expectsJson) return null;
    return _responseFormat(request);
  }

  bool _usesJsonSchema(InferenceRequest request) {
    final schema = request.expectedSchema;
    return schema != null &&
        schema['name'] is String &&
        schema['schema'] is Map;
  }

  bool _shouldRetryWithJsonObject(
    int statusCode,
    InferenceRequest request,
    String errorText,
    Map<String, Object?>? responseFormat,
  ) {
    return statusCode == 404 &&
        _supportsJsonObjectFallback &&
        responseFormat?['type'] == 'json_schema' &&
        _usesJsonSchema(request) &&
        errorText.contains('No endpoints found');
  }

  Map<String, Object?> _tryParseStructured(String text) {
    final cleaned = _cleanStructuredText(text);
    if (!_hasCompleteJsonDocument(cleaned)) return const {};

    try {
      final parsed = json.decode(cleaned);
      if (parsed is Map<String, dynamic>) return parsed;
      if (parsed is List<dynamic>) return {'items': parsed};
    } on FormatException catch (error) {
      GenerationDebugLog.error(
        '[Parser]',
        'OpenRouter JSON parse failed',
        error,
        null,
        {
          'rawLength': text.length,
          'offset': error.offset,
          'snippet': GenerationDebugLog.snippet(text, offset: error.offset),
        },
      );
    } catch (error, stackTrace) {
      GenerationDebugLog.error(
        '[Parser]',
        'OpenRouter structured parse failed',
        error,
        stackTrace,
        {'rawLength': text.length},
      );
      // Streaming JSON is expected to be invalid until the object is complete.
    }
    return const {};
  }

  String _modelFor(InferenceRequest request) {
    final configured = _modelLookup?.call(request).trim() ?? '';
    if (configured.isNotEmpty) return configured;
    return request.purpose == 'tutor_assessment' ||
            request.purpose == 'student_tutor'
        ? playgroundModel
        : studioModel;
  }

  String _cleanStructuredText(String text) {
    var cleaned = text.trim();
    const jsonFence = '```json';
    const genericFence = '```';

    final jsonFenceStart = cleaned.indexOf(jsonFence);
    if (jsonFenceStart != -1) {
      cleaned = cleaned.substring(jsonFenceStart + jsonFence.length);
    } else {
      final fenceStart = cleaned.indexOf(genericFence);
      if (fenceStart != -1) {
        cleaned = cleaned.substring(fenceStart + genericFence.length);
      }
    }

    final fenceEnd = cleaned.indexOf(genericFence);
    if (fenceEnd != -1) cleaned = cleaned.substring(0, fenceEnd);

    cleaned = cleaned.trim();
    if (cleaned.startsWith('{') || cleaned.startsWith('[')) return cleaned;

    final objectStart = cleaned.indexOf('{');
    final arrayStart = cleaned.indexOf('[');
    if (objectStart == -1 && arrayStart == -1) return '';
    if (objectStart == -1) return cleaned.substring(arrayStart).trim();
    if (arrayStart == -1) return cleaned.substring(objectStart).trim();
    final start = objectStart < arrayStart ? objectStart : arrayStart;
    return cleaned.substring(start).trim();
  }

  bool _hasCompleteJsonDocument(String text) {
    if (text.isEmpty) return false;

    final first = text.codeUnitAt(0);
    if (first != _openBrace && first != _openBracket) return false;

    final expectedClosers = <int>[];
    var inString = false;
    var escaped = false;

    for (final character in text.codeUnits) {
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (character == _backslash) {
          escaped = true;
        } else if (character == _quote) {
          inString = false;
        }
        continue;
      }

      if (character == _quote) {
        inString = true;
      } else if (character == _openBrace) {
        expectedClosers.add(_closeBrace);
      } else if (character == _openBracket) {
        expectedClosers.add(_closeBracket);
      } else if (character == _closeBrace || character == _closeBracket) {
        if (expectedClosers.isEmpty || expectedClosers.last != character) {
          return true;
        }
        expectedClosers.removeLast();
        if (expectedClosers.isEmpty) return true;
      }
    }

    return false;
  }

  static const _quote = 0x22;
  static const _backslash = 0x5c;
  static const _openBrace = 0x7b;
  static const _closeBrace = 0x7d;
  static const _openBracket = 0x5b;
  static const _closeBracket = 0x5d;

  List<InferenceToolCall> _toolCallsFromMessage(Map<String, dynamic> message) {
    final rawCalls = message['tool_calls'];
    if (rawCalls is! List) return const [];
    final calls = <InferenceToolCall>[];
    for (final rawCall in rawCalls) {
      if (rawCall is! Map) continue;
      final function = rawCall['function'];
      if (function is! Map) continue;
      final name = function['name'] as String?;
      if (name == null || name.trim().isEmpty) continue;
      calls.add(
        InferenceToolCall(
          id: rawCall['id'] as String?,
          name: name.trim(),
          arguments: _toolArguments(function['arguments']),
        ),
      );
    }
    return calls;
  }

  Map<String, Object?> _toolArguments(Object? rawArguments) {
    if (rawArguments is Map<String, dynamic>) return rawArguments;
    if (rawArguments is Map) return Map<String, Object?>.from(rawArguments);
    if (rawArguments is String && rawArguments.trim().isNotEmpty) {
      try {
        final decoded = json.decode(rawArguments);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, Object?>.from(decoded);
      } catch (_) {
        return const {};
      }
    }
    return const {};
  }
}

class _RetryOpenRouterJsonObject implements Exception {
  const _RetryOpenRouterJsonObject();
}

class _OpenRouterApiFailure implements Exception {
  const _OpenRouterApiFailure({
    required this.statusCode,
    required this.body,
    required this.retryable,
    this.message,
    this.retryAfter,
  });

  final int statusCode;
  final String body;
  final String? message;
  final bool retryable;
  final Duration? retryAfter;
}

class _OpenRouterTransportFailure implements Exception {
  const _OpenRouterTransportFailure(this.message);

  final String message;
}
