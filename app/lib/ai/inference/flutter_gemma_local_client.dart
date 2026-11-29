import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_gemma/flutter_gemma.dart' as gemma;
import 'package:flutter_gemma_litertlm/flutter_gemma_litertlm.dart';
import 'package:flutter_gemma_mediapipe/flutter_gemma_mediapipe.dart';

import '../../app/model_runtime/model_runtime_settings.dart';
import '../../data/services/model_artifact_integrity_service.dart';
import 'flutter_gemma_active_model_loader.dart';
import 'inference_client.dart';

class FlutterGemmaLocalStatus {
  const FlutterGemmaLocalStatus({
    required this.ready,
    required this.status,
    this.message = '',
  });

  final bool ready;
  final String status;
  final String message;
}

class FlutterGemmaLocalCompletion {
  const FlutterGemmaLocalCompletion({
    required this.text,
    this.toolCalls = const [],
  });

  final String text;
  final List<InferenceToolCall> toolCalls;
}

class FlutterGemmaLocalStreamChunk {
  const FlutterGemmaLocalStreamChunk({
    required this.textDelta,
    required this.done,
  });

  final String textDelta;
  final bool done;
}

abstract interface class FlutterGemmaLocalRuntime {
  Future<FlutterGemmaLocalStatus> prepareModel({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
  });

  Future<FlutterGemmaLocalCompletion> complete({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required String systemPrompt,
    required String prompt,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
    required List<InferenceTool> tools,
    required String? toolChoice,
    required List<InferenceAttachment> attachments,
  });

  Stream<FlutterGemmaLocalStreamChunk> stream({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required String systemPrompt,
    required String prompt,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
    required List<InferenceTool> tools,
    required String? toolChoice,
    required List<InferenceAttachment> attachments,
  });

  Future<void> cancel();
}

abstract interface class FlutterGemmaNetworkModelInstaller {
  Future<void> installNetworkModel({
    required String url,
    required String modelId,
    required String fileName,
    required void Function(int progress) onProgress,
  });
}

abstract interface class FlutterGemmaLocalRecoveryRuntime {
  Future<FlutterGemmaLocalStatus> recoverWithCpu({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
  });
}

typedef LocalGemmaPlatformSupportCheck =
    Future<FlutterGemmaLocalStatus?> Function();

class PluginFlutterGemmaLocalRuntime
    implements
        FlutterGemmaLocalRuntime,
        FlutterGemmaNetworkModelInstaller,
        FlutterGemmaLocalRecoveryRuntime {
  PluginFlutterGemmaLocalRuntime({
    Future<void> Function()? initializePlugin,
    LocalGemmaPlatformSupportCheck? platformSupportCheck,
    ModelArtifactIntegrityService integrityService =
        const ModelArtifactIntegrityService(),
  }) : _initializePlugin = initializePlugin ?? _initializeFlutterGemma,
       _platformSupportCheck =
           platformSupportCheck ?? _checkDefaultPlatformSupport,
       _integrityService = integrityService;

  final Future<void> Function() _initializePlugin;
  final LocalGemmaPlatformSupportCheck _platformSupportCheck;
  final ModelArtifactIntegrityService _integrityService;
  Future<FlutterGemmaLocalStatus?>? _platformSupport;
  Future<void>? _initialization;
  gemma.InferenceModel? _model;
  String? _modelPath;
  gemma.ModelType? _modelType;
  gemma.ModelFileType? _fileType;
  int _maxTokens = 0;
  bool _supportImage = false;
  bool _supportAudio = false;
  gemma.PreferredBackend _preferredBackend = gemma.PreferredBackend.gpu;
  gemma.PreferredBackend? _loadedBackend;
  _ValidatedArtifact? _validatedArtifact;

  @override
  Future<FlutterGemmaLocalStatus> prepareModel({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
  }) async {
    final path = modelPath.trim();
    if (path.isEmpty) {
      return const FlutterGemmaLocalStatus(
        ready: false,
        status: 'not_configured',
        message: 'Download and select a local Gemma model in Settings.',
      );
    }

    final unsupported = await (_platformSupport ??= _platformSupportCheck());
    if (unsupported != null) return unsupported;
    if (kIsWeb && fileType == gemma.ModelFileType.litertlm) {
      return const FlutterGemmaLocalStatus(
        ready: false,
        status: 'unsupported',
        message:
            'This LiteRT-LM file is for the native app. Download the web '
            'Gemma model from Settings to use local chat in the browser.',
      );
    }

    try {
      await _validateModelArtifact(path);
      await _ensurePluginInitialized();
      await _installModelSource(
        source: path,
        modelType: modelType,
        fileType: fileType,
      );

      final loaded =
          _model != null &&
          _modelPath == path &&
          _modelType == modelType &&
          _fileType == fileType &&
          _maxTokens >= maxTokens &&
          (_supportImage || !supportImage) &&
          (_supportAudio || !supportAudio) &&
          _loadedBackend == _preferredBackend;
      if (!loaded) {
        await _model?.close();
        _model = null;
        try {
          _model = await _loadActiveModel(
            modelType: modelType,
            fileType: fileType,
            maxTokens: maxTokens,
            supportImage: supportImage,
            supportAudio: supportAudio,
          );
        } catch (_) {
          if (_preferredBackend != gemma.PreferredBackend.gpu) rethrow;
          _preferredBackend = gemma.PreferredBackend.cpu;
          _model = await _loadActiveModel(
            modelType: modelType,
            fileType: fileType,
            maxTokens: maxTokens,
            supportImage: supportImage,
            supportAudio: supportAudio,
          );
        }
        _modelPath = path;
        _modelType = modelType;
        _fileType = fileType;
        _maxTokens = maxTokens;
        _supportImage = supportImage;
        _supportAudio = supportAudio;
        _loadedBackend = _preferredBackend;
      }

      return FlutterGemmaLocalStatus(
        ready: true,
        status: 'ready',
        message: _preferredBackend == gemma.PreferredBackend.cpu
            ? 'Flutter Gemma local engine is ready using the CPU fallback.'
            : 'Flutter Gemma local engine is ready.',
      );
    } catch (error) {
      await _model?.close();
      _model = null;
      _loadedBackend = null;
      return FlutterGemmaLocalStatus(
        ready: false,
        status: 'failed',
        message: 'Flutter Gemma could not load this model: $error',
      );
    }
  }

  Future<void> _ensurePluginInitialized() {
    return _initialization ??= _initializePluginOnce();
  }

  Future<void> _initializePluginOnce() async {
    try {
      await _initializePlugin();
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  static Future<void> _initializeFlutterGemma() {
    return gemma.FlutterGemma.initialize(
      inferenceEngines: [LiteRtLmEngine(), MediaPipeEngine()],
      webStorageMode: gemma.WebStorageMode.streaming,
    );
  }

  static Future<FlutterGemmaLocalStatus?> _checkDefaultPlatformSupport() async {
    if (kIsWeb) return null;
    if (!Platform.isMacOS) return null;

    try {
      final info = await DeviceInfoPlugin().macOsInfo;
      if (info.arch == 'arm64' && info.majorVersion >= 15) return null;
    } catch (_) {
      return const FlutterGemmaLocalStatus(
        ready: false,
        status: 'unsupported',
        message:
            'Kaiwe could not verify local Gemma support on this Mac. OpenRouter remains available.',
      );
    }

    return const FlutterGemmaLocalStatus(
      ready: false,
      status: 'unsupported',
      message:
          'Local Gemma requires Apple silicon and macOS 15 or later. OpenRouter remains available.',
    );
  }

  Future<void> _validateModelArtifact(String path) async {
    if (_isNetworkSource(path)) return;
    final modelId = _trustedModelIdFor(path);
    if (modelId == null) return;

    final file = File(path);
    if (!await file.exists()) {
      throw ModelArtifactIntegrityException(
        'The selected local model file does not exist: $path',
      );
    }
    final stat = await file.stat();
    final cached = _validatedArtifact;
    if (cached != null &&
        cached.path == path &&
        cached.byteLength == stat.size &&
        cached.modified == stat.modified) {
      return;
    }

    await _integrityService.validateFile(modelId: modelId, file: file);
    _validatedArtifact = _ValidatedArtifact(
      path: path,
      byteLength: stat.size,
      modified: stat.modified,
    );
  }

  String? _trustedModelIdFor(String path) {
    final fileName =
        Uri.tryParse(path)?.pathSegments.lastOrNull?.toLowerCase() ??
        path.toLowerCase().split(RegExp(r'[/\\]')).last;
    if (fileName.contains('gemma-4-e2b')) return 'gemma-4-e2b';
    if (fileName.contains('gemma-4-e4b')) return 'gemma-4-e4b';
    return null;
  }

  @override
  Future<void> installNetworkModel({
    required String url,
    required String modelId,
    required String fileName,
    required void Function(int progress) onProgress,
  }) async {
    final unsupported = await (_platformSupport ??= _platformSupportCheck());
    if (unsupported != null) {
      throw UnsupportedError(unsupported.message);
    }
    await _ensurePluginInitialized();
    await gemma.FlutterGemma.installModel(
      modelType: _modelTypeForSource(modelId),
      fileType: _fileTypeForSource(fileName),
    ).fromNetwork(url).withProgress(onProgress).install();
  }

  @override
  Future<FlutterGemmaLocalStatus> recoverWithCpu({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
  }) async {
    if (_preferredBackend == gemma.PreferredBackend.cpu) {
      return const FlutterGemmaLocalStatus(
        ready: false,
        status: 'failed',
        message: 'The CPU fallback is already active.',
      );
    }
    await _model?.close();
    _model = null;
    _loadedBackend = null;
    _preferredBackend = gemma.PreferredBackend.cpu;
    return prepareModel(
      modelPath: modelPath,
      modelType: modelType,
      fileType: fileType,
      maxTokens: maxTokens,
      supportImage: supportImage,
      supportAudio: supportAudio,
    );
  }

  Future<void> _installModelSource({
    required String source,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
  }) {
    final installer = gemma.FlutterGemma.installModel(
      modelType: modelType,
      fileType: fileType,
    );
    if (_isNetworkSource(source)) {
      return installer.fromNetwork(source).install();
    }
    return installer.fromFile(source).install();
  }

  Future<gemma.InferenceModel> _loadActiveModel({
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
  }) {
    return loadFlutterGemmaActiveModel(
      modelType: modelType,
      fileType: fileType,
      maxTokens: maxTokens,
      preferredBackend: _preferredBackend,
      supportImage: supportImage,
      supportAudio: supportAudio,
    );
  }

  bool _isNetworkSource(String value) {
    final uri = Uri.tryParse(value);
    return uri?.scheme == 'http' || uri?.scheme == 'https';
  }

  gemma.ModelType _modelTypeForSource(String modelId) {
    return modelId.toLowerCase().contains('gemma-4')
        ? gemma.ModelType.gemma4
        : gemma.ModelType.gemmaIt;
  }

  gemma.ModelFileType _fileTypeForSource(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.litertlm')) return gemma.ModelFileType.litertlm;
    if (lower.endsWith('.bin') || lower.endsWith('.tflite')) {
      return gemma.ModelFileType.binary;
    }
    return gemma.ModelFileType.task;
  }

  @override
  Future<FlutterGemmaLocalCompletion> complete({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required String systemPrompt,
    required String prompt,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
    required List<InferenceTool> tools,
    required String? toolChoice,
    required List<InferenceAttachment> attachments,
  }) async {
    final status = await prepareModel(
      modelPath: modelPath,
      modelType: modelType,
      fileType: fileType,
      maxTokens: maxTokens,
      supportImage: supportImage,
      supportAudio: supportAudio,
    );
    if (!status.ready) {
      throw InferenceUnavailableException(status.message);
    }

    final chat = await _model!.openChat(
      systemInstruction: systemPrompt,
      supportImage: supportImage,
      supportAudio: supportAudio,
      tools: _toolsFor(tools),
      supportsFunctionCalls: tools.isNotEmpty,
      modelType: modelType,
      toolChoice: _toolChoiceFor(toolChoice),
    );
    try {
      await chat.addQueryChunk(_messageFor(prompt, attachments));
      return _completionFrom(await chat.generateChatResponse());
    } finally {
      await chat.close();
    }
  }

  @override
  Stream<FlutterGemmaLocalStreamChunk> stream({
    required String modelPath,
    required gemma.ModelType modelType,
    required gemma.ModelFileType fileType,
    required String systemPrompt,
    required String prompt,
    required int maxTokens,
    required bool supportImage,
    required bool supportAudio,
    required List<InferenceTool> tools,
    required String? toolChoice,
    required List<InferenceAttachment> attachments,
  }) async* {
    final status = await prepareModel(
      modelPath: modelPath,
      modelType: modelType,
      fileType: fileType,
      maxTokens: maxTokens,
      supportImage: supportImage,
      supportAudio: supportAudio,
    );
    if (!status.ready) {
      throw InferenceUnavailableException(status.message);
    }

    final chat = await _model!.openChat(
      systemInstruction: systemPrompt,
      supportImage: supportImage,
      supportAudio: supportAudio,
      tools: _toolsFor(tools),
      supportsFunctionCalls: tools.isNotEmpty,
      modelType: modelType,
      toolChoice: _toolChoiceFor(toolChoice),
    );
    try {
      await chat.addQueryChunk(_messageFor(prompt, attachments));
      await for (final response in chat.generateChatResponseAsync()) {
        if (response is gemma.TextResponse) {
          yield FlutterGemmaLocalStreamChunk(
            textDelta: response.token,
            done: false,
          );
        }
      }
      yield const FlutterGemmaLocalStreamChunk(textDelta: '', done: true);
    } finally {
      await chat.close();
    }
  }

  @override
  Future<void> cancel() async {
    for (final session
        in _model?.sessions ?? const <gemma.InferenceModelSession>[]) {
      await session.stopGeneration();
    }
  }

  List<gemma.Tool> _toolsFor(List<InferenceTool> tools) {
    return [
      for (final tool in tools)
        gemma.Tool(
          name: tool.name,
          description: tool.description,
          parameters: _jsonMap(tool.parameters),
        ),
    ];
  }

  gemma.ToolChoice _toolChoiceFor(String? value) {
    return switch (value) {
      'required' => gemma.ToolChoice.required,
      'none' => gemma.ToolChoice.none,
      _ => gemma.ToolChoice.auto,
    };
  }

  gemma.Message _messageFor(
    String prompt,
    List<InferenceAttachment> attachments,
  ) {
    final images = [
      for (final attachment in attachments)
        if (attachment.isImage) Uint8List.fromList(attachment.bytes),
    ];
    final audio = attachments
        .where((attachment) => attachment.isAudio)
        .map((attachment) => Uint8List.fromList(attachment.bytes))
        .firstOrNull;
    return gemma.Message(
      text: prompt,
      isUser: true,
      imageBytes: images.isEmpty ? null : images.first,
      images: images,
      audioBytes: audio,
    );
  }

  FlutterGemmaLocalCompletion _completionFrom(gemma.ModelResponse response) {
    if (response is gemma.TextResponse) {
      return FlutterGemmaLocalCompletion(text: response.token);
    }
    if (response is gemma.FunctionCallResponse) {
      return FlutterGemmaLocalCompletion(
        text: '',
        toolCalls: [_toolCallFrom(response)],
      );
    }
    if (response is gemma.ParallelFunctionCallResponse) {
      return FlutterGemmaLocalCompletion(
        text: '',
        toolCalls: [for (final call in response.calls) _toolCallFrom(call)],
      );
    }
    if (response is gemma.ThinkingResponse) {
      return FlutterGemmaLocalCompletion(text: response.content);
    }
    return const FlutterGemmaLocalCompletion(text: '');
  }

  InferenceToolCall _toolCallFrom(gemma.FunctionCallResponse response) {
    return InferenceToolCall(
      name: response.name,
      arguments: Map<String, Object?>.from(response.args),
    );
  }

  Map<String, dynamic> _jsonMap(Map<String, Object?> value) {
    return Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);
  }
}

class FlutterGemmaLocalClient implements InferenceClient {
  FlutterGemmaLocalClient({
    required ModelRuntimeSettingsRepository settingsRepository,
    FlutterGemmaLocalRuntime? runtime,
  }) : _settingsRepository = settingsRepository,
       _runtime = runtime ?? PluginFlutterGemmaLocalRuntime();

  final ModelRuntimeSettingsRepository _settingsRepository;
  final FlutterGemmaLocalRuntime _runtime;

  @override
  InferenceRoute get route => InferenceRoute.liteRtLmLocal;

  @override
  Future<bool> get isAvailable async {
    final settings = _settingsRepository.settings;
    final modelPath = settings.liteRtModelPath.trim();
    if (modelPath.isEmpty) return false;
    final status = await _runtime.prepareModel(
      modelPath: modelPath,
      modelType: _modelTypeFor(settings),
      fileType: _fileTypeFor(modelPath),
      maxTokens: _contextWindowFor(null),
      supportImage: false,
      supportAudio: false,
    );
    if (!status.ready && settings.provider == ModelProvider.liteRtLm) {
      throw InferenceUnavailableException(
        status.message.trim().isEmpty
            ? 'The selected local Gemma model could not be loaded.'
            : status.message,
      );
    }
    return status.ready;
  }

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    request.cancellationToken?.throwIfCancelled();
    _linkCancellation(request.cancellationToken);
    final settings = _settingsRepository.settings;
    final modelPath = settings.liteRtModelPath.trim();
    if (modelPath.isEmpty) {
      throw const InferenceUnavailableException(
        'Local Gemma is not configured. Download and select a local model in Settings.',
      );
    }

    try {
      final completion = await _completeWithRecovery(
        request: request,
        settings: settings,
        modelPath: modelPath,
      );
      request.cancellationToken?.throwIfCancelled();
      return InferenceResponse(
        route: route,
        text: completion.text,
        structured: _tryParseStructured(completion.text),
        toolCalls: completion.toolCalls,
      );
    } on InferenceUnavailableException {
      rethrow;
    } catch (error) {
      request.cancellationToken?.throwIfCancelled();
      throw InferenceUnavailableException(
        'Flutter Gemma request failed: $error',
      );
    }
  }

  Future<FlutterGemmaLocalCompletion> _completeWithRecovery({
    required InferenceRequest request,
    required ModelRuntimeSettings settings,
    required String modelPath,
  }) async {
    final modelType = _modelTypeFor(settings);
    final fileType = _fileTypeFor(modelPath);
    final maxTokens = _contextWindowFor(request.maxOutputTokens);
    final supportImage = request.attachments.any(
      (attachment) => attachment.isImage,
    );
    final supportAudio = request.attachments.any(
      (attachment) => attachment.isAudio,
    );

    Future<FlutterGemmaLocalCompletion> invoke() {
      return _runtime.complete(
        modelPath: modelPath,
        modelType: modelType,
        fileType: fileType,
        systemPrompt: request.systemPrompt,
        prompt: _promptFor(request),
        maxTokens: maxTokens,
        supportImage: supportImage,
        supportAudio: supportAudio,
        tools: request.tools,
        toolChoice: request.toolChoice,
        attachments: request.attachments,
      );
    }

    try {
      return await invoke();
    } catch (_) {
      request.cancellationToken?.throwIfCancelled();
      final runtime = _runtime;
      if (runtime is! FlutterGemmaLocalRecoveryRuntime) rethrow;
      final recoveryRuntime = runtime as FlutterGemmaLocalRecoveryRuntime;
      final status = await recoveryRuntime.recoverWithCpu(
        modelPath: modelPath,
        modelType: modelType,
        fileType: fileType,
        maxTokens: maxTokens,
        supportImage: supportImage,
        supportAudio: supportAudio,
      );
      if (!status.ready) rethrow;
      request.cancellationToken?.throwIfCancelled();
      return invoke();
    }
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    request.cancellationToken?.throwIfCancelled();
    _linkCancellation(request.cancellationToken);
    final settings = _settingsRepository.settings;
    final modelPath = settings.liteRtModelPath.trim();
    if (modelPath.isEmpty) {
      throw const InferenceUnavailableException(
        'Local Gemma is not configured. Download and select a local model in Settings.',
      );
    }

    final accumulated = StringBuffer();
    await for (final chunk in _runtime.stream(
      modelPath: modelPath,
      modelType: _modelTypeFor(settings),
      fileType: _fileTypeFor(modelPath),
      systemPrompt: request.systemPrompt,
      prompt: _promptFor(request),
      maxTokens: _contextWindowFor(request.maxOutputTokens),
      supportImage: request.attachments.any((attachment) => attachment.isImage),
      supportAudio: request.attachments.any((attachment) => attachment.isAudio),
      tools: request.tools,
      toolChoice: request.toolChoice,
      attachments: request.attachments,
    )) {
      request.cancellationToken?.throwIfCancelled();
      accumulated.write(chunk.textDelta);
      if (request.maxOutputTokens != null &&
          accumulated.length > request.maxOutputTokens! * 5) {
        await _runtime.cancel();
        throw InferenceUnavailableException(
          'Local Gemma exceeded the ${request.purpose ?? 'request'} output limit before returning valid JSON.',
        );
      }
      yield InferenceStreamChunk(
        route: route,
        textDelta: chunk.textDelta,
        accumulatedText: accumulated.toString(),
        structured: chunk.done
            ? _tryParseStructured(accumulated.toString())
            : const {},
        done: chunk.done,
      );
    }
    request.cancellationToken?.throwIfCancelled();
  }

  void _linkCancellation(InferenceCancellationToken? cancellationToken) {
    if (cancellationToken == null) return;
    cancellationToken.throwIfCancelled();
    unawaited(cancellationToken.whenCancelled.then((_) => _runtime.cancel()));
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
          '- ${attachment.name} (${attachment.mimeType}, ${attachment.bytes.length} bytes). Flutter Gemma receives supported image and audio bytes directly.',
      ],
      if (request.expectedSchema != null &&
          !_promptDescribesStructuredOutput(request.purpose)) ...[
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
        'If direct tool calls are unavailable, return JSON that matches the return format hint.',
      ],
    ];
    return parts.join('\n');
  }

  bool _promptDescribesStructuredOutput(String? purpose) {
    return purpose == 'generate_lesson_plan' ||
        purpose == 'repair_lesson_plan' ||
        purpose == 'generate_submodule' ||
        purpose == 'repair_submodule';
  }

  gemma.ModelType _modelTypeFor(ModelRuntimeSettings settings) {
    final id = settings.selectedModelId.toLowerCase();
    final path = settings.liteRtModelPath.toLowerCase();
    if (id.contains('gemma-4') || path.contains('gemma-4')) {
      return gemma.ModelType.gemma4;
    }
    return gemma.ModelType.gemmaIt;
  }

  gemma.ModelFileType _fileTypeFor(String modelPath) {
    final lower =
        Uri.tryParse(modelPath)?.path.toLowerCase() ?? modelPath.toLowerCase();
    if (lower.endsWith('.bin') || lower.endsWith('.tflite')) {
      return gemma.ModelFileType.binary;
    }
    if (lower.endsWith('.litertlm')) {
      return gemma.ModelFileType.litertlm;
    }
    return gemma.ModelFileType.task;
  }

  int _contextWindowFor(int? maxOutputTokens) {
    if (maxOutputTokens == null) return 8192;
    return math.max(4096, math.min(12288, maxOutputTokens * 4));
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
      // Natural-language tutor and edit replies do not have to be JSON.
    }
    return const {};
  }
}

class _ValidatedArtifact {
  const _ValidatedArtifact({
    required this.path,
    required this.byteLength,
    required this.modified,
  });

  final String path;
  final int byteLength;
  final DateTime modified;
}
