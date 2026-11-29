import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/cerebras_inference_client.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/openrouter_gemma_client.dart';

void main() {
  test('OpenRouter exposes the role-specific GPT models', () {
    expect(OpenRouterGemmaClient.studioModel, 'openai/gpt-5.6-sol');
    expect(OpenRouterGemmaClient.playgroundModel, 'openai/gpt-5.6-luna');
  });

  test('OpenRouter selects models from the request purpose', () async {
    final adapter = _ScriptedAdapter([
      (_) => _completionResponse('Studio'),
      (_) => _completionResponse('Playground'),
    ]);
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: _testDio(adapter),
    );

    await client.complete(
      const InferenceRequest(
        systemPrompt: 'Plan.',
        prompt: 'Create a lesson.',
        purpose: 'generate_lesson_plan',
      ),
    );
    await client.complete(
      const InferenceRequest(
        systemPrompt: 'Tutor.',
        prompt: 'Help the learner.',
        purpose: 'student_tutor',
      ),
    );

    expect((adapter.requests[0].data as Map)['model'], 'openai/gpt-5.6-sol');
    expect((adapter.requests[0].data as Map)['reasoning_effort'], 'medium');
    expect((adapter.requests[1].data as Map)['model'], 'openai/gpt-5.6-luna');
    expect(
      (adapter.requests[1].data as Map).containsKey('reasoning_effort'),
      isFalse,
    );
  });

  test('Cerebras uses the minimal Gemma 4 31B chat contract', () async {
    final adapter = _ScriptedAdapter([(_) => _completionResponse('Ready')]);
    final client = CerebrasInferenceClient(
      apiKeyOverride: 'cerebras-test-key',
      modelLookup: (_) => CerebrasInferenceClient.model,
      dio: _testDio(adapter),
    );

    final response = await client.complete(
      const InferenceRequest(
        systemPrompt: 'Plan.',
        prompt: 'Create a lesson.',
        purpose: 'generate_lesson_plan',
        maxOutputTokens: 1200,
      ),
    );

    expect(response.route, InferenceRoute.cerebras);
    expect(
      adapter.requests.single.uri.toString(),
      CerebrasInferenceClient.endpoint,
    );
    expect((adapter.requests.single.data as Map)['model'], 'gemma-4-31b');
    expect(
      (adapter.requests.single.data as Map)['max_completion_tokens'],
      1200,
    );
    expect(
      (adapter.requests.single.data as Map).containsKey('provider'),
      isFalse,
    );
    expect(
      adapter.requests.single.headers.containsKey('HTTP-Referer'),
      isFalse,
    );
    expect(adapter.requests.single.headers.containsKey('X-Title'), isFalse);
    expect(
      adapter.requests.single.headers.containsKey('X-Cerebras-Version-Patch'),
      isFalse,
    );
  });

  test('Cerebras JSON requests rely on the prompt and local parser', () async {
    final adapter = _ScriptedAdapter([
      (_) => _completionResponse('{"ok":true}'),
    ]);
    final client = CerebrasInferenceClient(
      apiKeyOverride: 'cerebras-test-key',
      modelLookup: (_) => CerebrasInferenceClient.model,
      dio: _testDio(adapter),
    );

    final response = await client.complete(
      const InferenceRequest(
        systemPrompt: '',
        prompt: 'Return JSON.',
        expectedSchema: {
          'name': 'result',
          'strict': true,
          'schema': {
            'type': 'object',
            'additionalProperties': false,
            'properties': {
              'ok': {'type': 'boolean'},
            },
            'required': ['ok'],
          },
        },
      ),
    );

    final body = adapter.requests.single.data as Map;
    expect(body.containsKey('response_format'), isFalse);
    expect(body.containsKey('provider'), isFalse);
    expect(response.structured, {'ok': true});
  });

  test(
    'Cerebras streams JSON without sending unsupported schema fields',
    () async {
      final adapter = _ScriptedAdapter([
        (_) => _sseResponse([
          {
            'choices': [
              {
                'delta': {'content': '{"items":["one"]}'},
              },
            ],
          },
        ]),
      ]);
      final client = CerebrasInferenceClient(
        apiKeyOverride: 'cerebras-test-key',
        modelLookup: (_) => CerebrasInferenceClient.model,
        dio: _testDio(adapter),
      );

      final chunks = await client
          .completeStream(
            const InferenceRequest(
              systemPrompt: '',
              prompt: 'Return JSON.',
              expectedSchema: {
                'name': 'result',
                'strict': true,
                'schema': {
                  'type': 'object',
                  'properties': {
                    'items': {
                      'type': 'array',
                      'minItems': 1,
                      'items': {'type': 'string'},
                    },
                  },
                  'required': ['items'],
                },
              },
            ),
          )
          .toList();

      final body = adapter.requests.single.data as Map;
      expect(body['stream'], isTrue);
      expect(body.containsKey('response_format'), isFalse);
      expect(body.containsKey('provider'), isFalse);
      expect(chunks.last.structured, {
        'items': ['one'],
      });
    },
  );

  test(
    'Cerebras failures identify Cerebras and preserve the API detail',
    () async {
      final adapter = _ScriptedAdapter([
        (_) => _jsonResponse(400, {
          'error': {
            'message': 'Extra inputs are not permitted: provider',
            'type': 'extra_forbidden',
          },
        }),
      ]);
      final client = CerebrasInferenceClient(
        apiKeyOverride: 'cerebras-test-key',
        modelLookup: (_) => CerebrasInferenceClient.model,
        dio: _testDio(adapter),
      );

      await expectLater(
        client.complete(
          const InferenceRequest(systemPrompt: '', prompt: 'Create a lesson.'),
        ),
        throwsA(
          isA<InferenceUnavailableException>()
              .having(
                (error) => error.message,
                'provider',
                contains('Cerebras returned status 400'),
              )
              .having(
                (error) => error.message,
                'detail',
                contains('Extra inputs are not permitted: provider'),
              )
              .having(
                (error) => error.message,
                'wrong provider',
                isNot(contains('OpenRouter')),
              ),
        ),
      );
    },
  );

  test('OpenRouter is available when an API key is injected', () async {
    const client = OpenRouterGemmaClient(apiKeyOverride: 'test-key');

    expect(await client.isAvailable, isTrue);
  });

  test('OpenRouter is available when a saved API key is provided', () async {
    final client = OpenRouterGemmaClient(apiKeyLookup: () => 'saved-key');

    expect(await client.isAvailable, isTrue);
  });

  test(
    'complete transcribes WAV attachments before sending them to Gemma',
    () async {
      final adapter = _ScriptedAdapter([
        (_) => _jsonResponse(200, {'text': 'The spoken answer is one half.'}),
        (_) => _completionResponse('Checked'),
      ]);
      final client = OpenRouterGemmaClient(
        apiKeyOverride: 'test-key',
        dio: _testDio(adapter),
      );
      const request = InferenceRequest(
        systemPrompt: 'Evaluate the student answer.',
        prompt: 'Check the attached work.',
        attachments: [
          InferenceAttachment(
            name: 'diagram.png',
            mimeType: 'image/png',
            bytes: [1, 2, 3],
          ),
          InferenceAttachment(
            name: 'answer.wav',
            mimeType: 'audio/wav',
            bytes: [4, 5, 6],
          ),
        ],
      );

      expect((await client.complete(request)).text, 'Checked');

      expect(adapter.requests, hasLength(2));
      expect(adapter.requests.first.path, contains('/audio/transcriptions'));
      final transcriptionBody = adapter.requests.first.data as Map;
      expect(transcriptionBody['model'], 'openai/gpt-4o-mini-transcribe');
      expect(transcriptionBody['language'], 'en');
      expect(transcriptionBody['input_audio'], {
        'data': 'BAUG',
        'format': 'wav',
      });

      final completionBody = adapter.requests.last.data as Map;
      final messages = completionBody['messages'] as List;
      final user = messages.last as Map;
      final parts = user['content'] as List;
      expect(
        (parts.first as Map)['text'],
        contains('Check the attached work.'),
      );
      expect(
        (parts.first as Map)['text'],
        contains('answer.wav: The spoken answer is one half.'),
      );
      expect(parts[1], {
        'type': 'image_url',
        'image_url': {'url': 'data:image/png;base64,AQID'},
      });
      expect(parts, hasLength(2));
    },
  );

  test('complete honors Retry-After on 429 before succeeding', () async {
    final adapter = _ScriptedAdapter([
      (_) => _jsonResponse(
        429,
        {
          'error': {'code': 429, 'message': 'Rate limited'},
        },
        headers: {
          'retry-after': ['2'],
        },
      ),
      (_) => _completionResponse('Ready'),
    ]);
    final dio = _testDio(adapter);
    final delays = <Duration>[];
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: dio,
      delay: (delay) async => delays.add(delay),
      randomDouble: () => 0.5,
      connectTimeout: const Duration(seconds: 3),
      sendTimeout: const Duration(seconds: 4),
      requestTimeout: const Duration(seconds: 5),
    );

    final response = await client.complete(_request);

    expect(response.text, 'Ready');
    expect(adapter.requests, hasLength(2));
    expect(delays, [const Duration(seconds: 2)]);
    expect(adapter.requests.first.connectTimeout, const Duration(seconds: 3));
    expect(adapter.requests.first.sendTimeout, const Duration(seconds: 4));
    expect(adapter.requests.first.receiveTimeout, const Duration(seconds: 5));
  });

  test('complete retries 5xx with exponential backoff', () async {
    final adapter = _ScriptedAdapter([
      (_) => _jsonResponse(500, {
        'error': {'code': 500, 'message': 'Provider failed'},
      }),
      (_) => _jsonResponse(502, {
        'error': {'code': 502, 'message': 'Provider unavailable'},
      }),
      (_) => _completionResponse('Recovered'),
    ]);
    final dio = _testDio(adapter);
    final delays = <Duration>[];
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: dio,
      delay: (delay) async => delays.add(delay),
      randomDouble: () => 0.5,
      baseRetryDelay: const Duration(milliseconds: 100),
    );

    final response = await client.complete(_request);

    expect(response.text, 'Recovered');
    expect(adapter.requests, hasLength(3));
    expect(delays, [
      const Duration(milliseconds: 100),
      const Duration(milliseconds: 200),
    ]);
  });

  test('cancellation during backoff prevents another paid attempt', () async {
    final adapter = _ScriptedAdapter([
      (_) => _jsonResponse(503, {
        'error': {'code': 503, 'message': 'Provider unavailable'},
      }),
      (_) => _completionResponse('Must not be requested'),
    ]);
    final delayStarted = Completer<void>();
    final releaseDelay = Completer<void>();
    final cancellationToken = InferenceCancellationToken();
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: _testDio(adapter),
      delay: (_) {
        if (!delayStarted.isCompleted) delayStarted.complete();
        return releaseDelay.future;
      },
    );

    final completion = client.complete(
      _request.withCancellationToken(cancellationToken),
    );
    await delayStarted.future;
    cancellationToken.cancel('The caller timed out.');

    await expectLater(completion, throwsA(isA<InferenceCancelledException>()));
    expect(adapter.requests, hasLength(1));
    releaseDelay.complete();
  });

  test('cancellation aborts an active completion transport', () async {
    final requestStarted = Completer<void>();
    final never = Completer<ResponseBody>();
    final adapter = _ScriptedAdapter([
      (_) {
        requestStarted.complete();
        return never.future;
      },
    ]);
    final cancellationToken = InferenceCancellationToken();
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: _testDio(adapter),
    );

    final completion = client.complete(
      _request.withCancellationToken(cancellationToken),
    );
    await requestStarted.future;
    cancellationToken.cancel('The caller left the generation screen.');

    await expectLater(completion, throwsA(isA<InferenceCancelledException>()));
    await adapter.cancelFutures.single;
    expect(adapter.requests, hasLength(1));
  });

  test('cancellation aborts audio before chat completion starts', () async {
    final transcriptionStarted = Completer<void>();
    final never = Completer<ResponseBody>();
    final adapter = _ScriptedAdapter([
      (_) {
        transcriptionStarted.complete();
        return never.future;
      },
      (_) => _completionResponse('Must not be requested'),
    ]);
    final cancellationToken = InferenceCancellationToken();
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: _testDio(adapter),
    );
    final request = InferenceRequest(
      systemPrompt: _request.systemPrompt,
      prompt: _request.prompt,
      attachments: const [
        InferenceAttachment(
          name: 'answer.wav',
          mimeType: 'audio/wav',
          bytes: [1, 2, 3],
        ),
      ],
      cancellationToken: cancellationToken,
    );

    final completion = client.complete(request);
    await transcriptionStarted.future;
    cancellationToken.cancel('The caller left the answer screen.');

    await expectLater(completion, throwsA(isA<InferenceCancelledException>()));
    await adapter.cancelFutures.single;
    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.single.path, contains('/audio/transcriptions'));
  });

  test('cancelling a stream consumer closes the active transport', () async {
    final sourceCancelled = Completer<void>();
    final body = StreamController<Uint8List>(
      onCancel: () {
        if (!sourceCancelled.isCompleted) sourceCancelled.complete();
      },
    );
    addTearDown(body.close);
    final adapter = _ScriptedAdapter([
      (_) {
        scheduleMicrotask(() {
          body.add(
            Uint8List.fromList(
              utf8.encode(
                'data: {"choices":[{"delta":{"content":"Draft"},"finish_reason":null}]}\n\n',
              ),
            ),
          );
        });
        return ResponseBody(
          body.stream,
          200,
          headers: {
            Headers.contentTypeHeader: ['text/event-stream'],
          },
        );
      },
    ]);
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: _testDio(adapter),
    );
    final firstChunk = Completer<void>();

    final subscription = client.completeStream(_request).listen((chunk) {
      if (chunk.textDelta == 'Draft' && !firstChunk.isCompleted) {
        firstChunk.complete();
      }
    });
    await firstChunk.future;
    await subscription.cancel();

    await sourceCancelled.future;
    await adapter.cancelFutures.single;
    expect(adapter.requests, hasLength(1));
  });

  test('complete retries a transport error but not a 400 response', () async {
    final transportAdapter = _ScriptedAdapter([
      (options) => throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      ),
      (_) => _completionResponse('Connected'),
    ]);
    final transportDio = _testDio(transportAdapter);
    final transportDelays = <Duration>[];
    final transportClient = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: transportDio,
      delay: (delay) async => transportDelays.add(delay),
      randomDouble: () => 0.5,
    );

    expect((await transportClient.complete(_request)).text, 'Connected');
    expect(transportAdapter.requests, hasLength(2));
    expect(transportDelays, [const Duration(milliseconds: 500)]);

    final badRequestAdapter = _ScriptedAdapter([
      (_) => _jsonResponse(400, {
        'error': {'code': 400, 'message': 'Invalid prompt'},
      }),
      (_) => _completionResponse('Must not be requested'),
    ]);
    final badRequestDio = _testDio(badRequestAdapter);
    final badRequestClient = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: badRequestDio,
      delay: (_) async => fail('A non-transient response must not back off.'),
    );

    await expectLater(
      badRequestClient.complete(_request),
      throwsA(
        isA<InferenceUnavailableException>().having(
          (error) => error.message,
          'message',
          contains('status 400'),
        ),
      ),
    );
    expect(badRequestAdapter.requests, hasLength(1));
  });

  test('complete applies an overall request timeout', () async {
    final never = Completer<ResponseBody>();
    final adapter = _ScriptedAdapter([(_) => never.future]);
    final dio = _testDio(adapter);
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: dio,
      requestTimeout: const Duration(milliseconds: 15),
      maxAttempts: 1,
    );

    await expectLater(
      client.complete(_request),
      throwsA(
        isA<InferenceUnavailableException>().having(
          (error) => error.message,
          'message',
          contains('timed out'),
        ),
      ),
    );
    expect(adapter.requests, hasLength(1));
  });

  test('complete preserves the JSON-schema fallback', () async {
    final adapter = _ScriptedAdapter([
      (_) => _jsonResponse(404, {
        'error': {
          'code': 404,
          'message': 'No endpoints found that support response_format',
        },
      }),
      (_) => _completionResponse('{"title":"Fractions"}'),
    ]);
    final dio = _testDio(adapter);
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: dio,
      maxAttempts: 1,
    );

    final response = await client.complete(_structuredRequest);

    expect(response.structured, {'title': 'Fractions'});
    expect(_responseFormatTypes(adapter), ['json_schema', 'json_object']);
    expect(
      adapter.requests.first.data,
      containsPair('provider', {'require_parameters': true}),
    );
  });

  test('complete retries a transient embedded provider error', () async {
    final adapter = _ScriptedAdapter([
      (_) => _jsonResponse(200, {
        'choices': [
          {
            'message': {'role': 'assistant', 'content': 'Partial'},
            'finish_reason': 'error',
            'error': {
              'code': 502,
              'message': 'Provider disconnected',
              'metadata': {'error_type': 'provider_unavailable'},
            },
          },
        ],
      }),
      (_) => _completionResponse('Complete'),
    ]);
    final dio = _testDio(adapter);
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: dio,
      delay: (_) async {},
      randomDouble: () => 0.5,
    );

    expect((await client.complete(_request)).text, 'Complete');
    expect(adapter.requests, hasLength(2));
  });

  test('stream retries a transient pre-stream response', () async {
    final adapter = _ScriptedAdapter([
      (_) => _jsonResponse(
        503,
        {
          'error': {'code': 503, 'message': 'No provider available'},
        },
        headers: {
          'retry-after': ['1'],
        },
      ),
      (_) => _sseResponse([
        {
          'choices': [
            {
              'delta': {'content': 'Hello'},
            },
          ],
        },
      ]),
    ]);
    final dio = _testDio(adapter);
    final delays = <Duration>[];
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: dio,
      delay: (delay) async => delays.add(delay),
      randomDouble: () => 0.5,
    );

    final chunks = await client.completeStream(_request).toList();

    expect(chunks.map((chunk) => chunk.textDelta), ['Hello', '']);
    expect(chunks.last.done, isTrue);
    expect(adapter.requests, hasLength(2));
    expect(delays, [const Duration(seconds: 1)]);
  });

  test('stream retries an in-band error before the first token', () async {
    final adapter = _ScriptedAdapter([
      (_) => _sseResponse(
        const [],
        error: {
          'code': 502,
          'message': 'Provider disconnected',
          'metadata': {'error_type': 'provider_unavailable'},
        },
      ),
      (_) => _sseResponse([
        {
          'choices': [
            {
              'delta': {'content': 'Recovered'},
            },
          ],
        },
      ]),
    ]);
    final dio = _testDio(adapter);
    final delays = <Duration>[];
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: dio,
      delay: (delay) async => delays.add(delay),
      randomDouble: () => 0.5,
      baseRetryDelay: const Duration(milliseconds: 25),
    );

    final chunks = await client.completeStream(_request).toList();

    expect(chunks.first.textDelta, 'Recovered');
    expect(adapter.requests, hasLength(2));
    expect(delays, [const Duration(milliseconds: 25)]);
  });

  test('stream does not retry after emitting content', () async {
    final adapter = _ScriptedAdapter([
      (_) => _sseResponse(
        [
          {
            'choices': [
              {
                'delta': {'content': 'Partial'},
              },
            ],
          },
        ],
        error: {
          'code': 429,
          'message': 'Rate limited mid-stream',
          'metadata': {'error_type': 'rate_limit_exceeded'},
        },
      ),
      (_) => _sseResponse([
        {
          'choices': [
            {
              'delta': {'content': 'Duplicate'},
            },
          ],
        },
      ]),
    ]);
    final dio = _testDio(adapter);
    final delays = <Duration>[];
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: dio,
      delay: (delay) async => delays.add(delay),
    );
    final chunks = <InferenceStreamChunk>[];
    Object? streamError;

    try {
      await for (final chunk in client.completeStream(_request)) {
        chunks.add(chunk);
      }
    } catch (error) {
      streamError = error;
    }

    expect(chunks.map((chunk) => chunk.textDelta), ['Partial']);
    expect(streamError, isA<InferenceUnavailableException>());
    expect(streamError.toString(), contains('status 429'));
    expect(adapter.requests, hasLength(1));
    expect(delays, isEmpty);
  });

  test('stream applies an idle timeout', () async {
    final idleStream = StreamController<Uint8List>();
    addTearDown(idleStream.close);
    final adapter = _ScriptedAdapter([
      (_) => ResponseBody(
        idleStream.stream,
        200,
        headers: {
          Headers.contentTypeHeader: ['text/event-stream'],
        },
      ),
    ]);
    final dio = _testDio(adapter);
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: dio,
      requestTimeout: const Duration(seconds: 1),
      streamIdleTimeout: const Duration(milliseconds: 15),
      maxAttempts: 1,
    );

    await expectLater(
      client.completeStream(_request).toList(),
      throwsA(
        isA<InferenceUnavailableException>().having(
          (error) => error.message,
          'message',
          allOf(contains('timed out'), contains('idle timeout')),
        ),
      ),
    );
    expect(adapter.requests, hasLength(1));
  });

  test('stream preserves the JSON-schema fallback', () async {
    final adapter = _ScriptedAdapter([
      (_) => _jsonResponse(404, {
        'error': {
          'code': 404,
          'message': 'No endpoints found that support response_format',
        },
      }),
      (_) => _sseResponse([
        {
          'choices': [
            {
              'delta': {'content': '{"title":"Fractions"}'},
            },
          ],
        },
      ]),
    ]);
    final dio = _testDio(adapter);
    final client = OpenRouterGemmaClient(
      apiKeyOverride: 'test-key',
      dio: dio,
      maxAttempts: 1,
    );

    final chunks = await client.completeStream(_structuredRequest).toList();

    expect(chunks.last.structured, {'title': 'Fractions'});
    expect(_responseFormatTypes(adapter), ['json_schema', 'json_object']);
  });

  test('partial streamed JSON is ignored until the root object closes', () {
    const client = OpenRouterGemmaClient();

    expect(
      client.tryParseStructuredForTesting(
        '{"title":"Fractions","content":"An unfinished lesson',
      ),
      isEmpty,
    );
    expect(
      client.tryParseStructuredForTesting(
        '```json\n{"title":"Fractions","objectives":["Count',
      ),
      isEmpty,
    );
  });

  test('complete JSON parses before a streaming code fence closes', () {
    const client = OpenRouterGemmaClient();

    expect(
      client.tryParseStructuredForTesting(
        '```json\n{"title":"Fractions","subModules":["Halves"]}',
      ),
      {
        'title': 'Fractions',
        'subModules': ['Halves'],
      },
    );
  });
}

const _request = InferenceRequest(
  systemPrompt: 'You are a teacher.',
  prompt: 'Create a lesson.',
);

const _structuredRequest = InferenceRequest(
  systemPrompt: 'You are a teacher.',
  prompt: 'Create a lesson.',
  expectedSchema: {
    'name': 'lesson',
    'schema': {'type': 'object'},
  },
);

typedef _ResponseScript =
    FutureOr<ResponseBody> Function(RequestOptions options);

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this._scripts);

  final List<_ResponseScript> _scripts;
  final List<RequestOptions> requests = [];
  final List<Future<void>> cancelFutures = [];
  var _nextScript = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (cancelFuture != null) cancelFutures.add(cancelFuture);
    if (_nextScript >= _scripts.length) {
      throw StateError('No scripted OpenRouter response remains.');
    }
    final response = Future<ResponseBody>.value(
      _scripts[_nextScript++](options),
    );
    if (cancelFuture == null) return response;
    return Future.any([
      response,
      cancelFuture.then<ResponseBody>(
        (_) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
          error: 'The scripted request was cancelled.',
        ),
      ),
    ]);
  }

  @override
  void close({bool force = false}) {}
}

Dio _testDio(_ScriptedAdapter adapter) {
  final dio = Dio()..httpClientAdapter = adapter;
  addTearDown(() => dio.close(force: true));
  return dio;
}

ResponseBody _completionResponse(String content) {
  return _jsonResponse(200, {
    'choices': [
      {
        'message': {'role': 'assistant', 'content': content},
        'finish_reason': 'stop',
      },
    ],
  });
}

ResponseBody _jsonResponse(
  int statusCode,
  Map<String, Object?> body, {
  Map<String, List<String>> headers = const {},
}) {
  return ResponseBody.fromString(
    json.encode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...headers,
    },
  );
}

ResponseBody _sseResponse(
  List<Map<String, Object?>> events, {
  Map<String, Object?>? error,
}) {
  final buffer = StringBuffer();
  for (final event in events) {
    buffer.writeln('data: ${json.encode(event)}');
    buffer.writeln();
  }
  if (error != null) {
    buffer.writeln(
      'data: ${json.encode({
        'error': error,
        'choices': [
          {
            'delta': {'content': ''},
            'finish_reason': 'error',
          },
        ],
      })}',
    );
    buffer.writeln();
  } else {
    buffer.writeln('data: [DONE]');
    buffer.writeln();
  }
  return ResponseBody.fromString(
    buffer.toString(),
    200,
    headers: {
      Headers.contentTypeHeader: ['text/event-stream'],
    },
  );
}

List<Object?> _responseFormatTypes(_ScriptedAdapter adapter) {
  return adapter.requests.map((request) {
    final body = request.data as Map;
    final responseFormat = body['response_format'] as Map;
    return responseFormat['type'];
  }).toList();
}
