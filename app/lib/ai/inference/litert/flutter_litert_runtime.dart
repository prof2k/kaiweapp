import 'dart:io';

import 'package:flutter_gemma/flutter_gemma.dart' as gemma;
import 'package:flutter_litert/flutter_litert.dart';

import '../flutter_gemma_local_client.dart';
import '../inference_client.dart';

class FlutterLiteRtStatus {
  const FlutterLiteRtStatus({
    required this.supported,
    required this.ready,
    required this.status,
    this.message = '',
  });

  final bool supported;
  final bool ready;
  final String status;
  final String message;
}

abstract interface class FlutterLiteRtRuntime {
  Future<FlutterLiteRtStatus> status({required String modelPath});

  Future<FlutterLiteRtStatus> initialize({required String modelPath});

  Future<String> complete({
    required String modelPath,
    required String prompt,
    String systemPrompt = '',
    List<InferenceAttachment> attachments = const [],
  });

  Stream<String> stream({
    required String modelPath,
    required String prompt,
    String systemPrompt = '',
    List<InferenceAttachment> attachments = const [],
  });

  Future<void> cancel();
}

class FlutterLiteRtLocalRuntime implements FlutterLiteRtRuntime {
  FlutterLiteRtLocalRuntime({
    FlutterLiteRtRuntime? liteRtLmRuntime,
    FlutterLiteRtRuntime? interpreterRuntime,
  }) : _liteRtLmRuntime = liteRtLmRuntime ?? FlutterLiteRtLmRuntime(),
       _interpreterRuntime =
           interpreterRuntime ?? FlutterLiteRtInterpreterRuntime();

  final FlutterLiteRtRuntime _liteRtLmRuntime;
  final FlutterLiteRtRuntime _interpreterRuntime;

  FlutterLiteRtRuntime _runtimeFor(String modelPath) {
    return modelPath.trim().toLowerCase().endsWith('.litertlm')
        ? _liteRtLmRuntime
        : _interpreterRuntime;
  }

  @override
  Future<void> cancel() async {
    await _liteRtLmRuntime.cancel();
    await _interpreterRuntime.cancel();
  }

  @override
  Future<String> complete({
    required String modelPath,
    required String prompt,
    String systemPrompt = '',
    List<InferenceAttachment> attachments = const [],
  }) {
    return _runtimeFor(modelPath).complete(
      modelPath: modelPath,
      prompt: prompt,
      systemPrompt: systemPrompt,
      attachments: attachments,
    );
  }

  @override
  Future<FlutterLiteRtStatus> initialize({required String modelPath}) {
    return _runtimeFor(modelPath).initialize(modelPath: modelPath);
  }

  @override
  Future<FlutterLiteRtStatus> status({required String modelPath}) {
    return _runtimeFor(modelPath).status(modelPath: modelPath);
  }

  @override
  Stream<String> stream({
    required String modelPath,
    required String prompt,
    String systemPrompt = '',
    List<InferenceAttachment> attachments = const [],
  }) {
    return _runtimeFor(modelPath).stream(
      modelPath: modelPath,
      prompt: prompt,
      systemPrompt: systemPrompt,
      attachments: attachments,
    );
  }
}

class FlutterLiteRtLmRuntime implements FlutterLiteRtRuntime {
  FlutterLiteRtLmRuntime({FlutterGemmaLocalRuntime? runtime})
    : _runtime = runtime ?? PluginFlutterGemmaLocalRuntime();

  static const _maxTokens = 4096;
  final FlutterGemmaLocalRuntime _runtime;

  @override
  Future<FlutterLiteRtStatus> status({required String modelPath}) =>
      initialize(modelPath: modelPath);

  @override
  Future<FlutterLiteRtStatus> initialize({required String modelPath}) async {
    final status = await _runtime.prepareModel(
      modelPath: modelPath,
      modelType: _modelType(modelPath),
      fileType: gemma.ModelFileType.litertlm,
      maxTokens: _maxTokens,
      supportImage: false,
      supportAudio: false,
    );
    return FlutterLiteRtStatus(
      supported: status.status != 'platform_unavailable',
      ready: status.ready,
      status: status.status,
      message: status.message,
    );
  }

  @override
  Future<String> complete({
    required String modelPath,
    required String prompt,
    String systemPrompt = '',
    List<InferenceAttachment> attachments = const [],
  }) async {
    final response = await _runtime.complete(
      modelPath: modelPath,
      modelType: _modelType(modelPath),
      fileType: gemma.ModelFileType.litertlm,
      systemPrompt: systemPrompt,
      prompt: prompt,
      maxTokens: _maxTokens,
      supportImage: attachments.any((attachment) => attachment.isImage),
      supportAudio: attachments.any((attachment) => attachment.isAudio),
      tools: const [],
      toolChoice: null,
      attachments: attachments,
    );
    return response.text;
  }

  @override
  Stream<String> stream({
    required String modelPath,
    required String prompt,
    String systemPrompt = '',
    List<InferenceAttachment> attachments = const [],
  }) => _runtime
      .stream(
        modelPath: modelPath,
        modelType: _modelType(modelPath),
        fileType: gemma.ModelFileType.litertlm,
        systemPrompt: systemPrompt,
        prompt: prompt,
        maxTokens: _maxTokens,
        supportImage: attachments.any((attachment) => attachment.isImage),
        supportAudio: attachments.any((attachment) => attachment.isAudio),
        tools: const [],
        toolChoice: null,
        attachments: attachments,
      )
      .map((chunk) => chunk.textDelta)
      .where((text) => text.isNotEmpty);

  @override
  Future<void> cancel() => _runtime.cancel();

  gemma.ModelType _modelType(String modelPath) =>
      modelPath.toLowerCase().contains('gemma-4')
      ? gemma.ModelType.gemma4
      : gemma.ModelType.gemmaIt;
}

class FlutterLiteRtInterpreterRuntime implements FlutterLiteRtRuntime {
  FlutterLiteRtInterpreterRuntime();

  Interpreter? _interpreter;
  String _loadedModelPath = '';

  @override
  Future<FlutterLiteRtStatus> status({required String modelPath}) async {
    final path = modelPath.trim();
    if (path.isEmpty) {
      return const FlutterLiteRtStatus(
        supported: true,
        ready: false,
        status: 'not_configured',
        message: 'Add an absolute LiteRT model path in Settings.',
      );
    }
    if (!File(path).existsSync()) {
      return FlutterLiteRtStatus(
        supported: true,
        ready: false,
        status: 'model_missing',
        message: 'No model file exists at $path.',
      );
    }
    if (_interpreter != null && _loadedModelPath == path) {
      return const FlutterLiteRtStatus(
        supported: true,
        ready: true,
        status: 'ready',
        message: 'flutter_litert interpreter is ready.',
      );
    }
    return const FlutterLiteRtStatus(
      supported: true,
      ready: false,
      status: 'not_loaded',
      message: 'Model file found. Check runtime to load it.',
    );
  }

  @override
  Future<FlutterLiteRtStatus> initialize({required String modelPath}) async {
    final current = await status(modelPath: modelPath);
    if (current.status == 'not_configured' ||
        current.status == 'model_missing' ||
        current.ready) {
      return current;
    }

    try {
      await cancel();
      final interpreter = Interpreter.fromFile(File(modelPath.trim()));
      interpreter.allocateTensors();
      _interpreter = interpreter;
      _loadedModelPath = modelPath.trim();
      final inputCount = interpreter.getInputTensors().length;
      final outputCount = interpreter.getOutputTensors().length;
      final signatures = interpreter.signatureKeys;
      final details = [
        '$inputCount input${inputCount == 1 ? '' : 's'}',
        '$outputCount output${outputCount == 1 ? '' : 's'}',
        if (signatures.isNotEmpty) 'signatures: ${signatures.join(', ')}',
      ].join('; ');
      return FlutterLiteRtStatus(
        supported: true,
        ready: true,
        status: 'ready',
        message:
            'flutter_litert loaded ${File(modelPath).uri.pathSegments.last} ($details).',
      );
    } catch (error) {
      await cancel();
      return FlutterLiteRtStatus(
        supported: true,
        ready: false,
        status: 'failed',
        message: 'flutter_litert failed to load this model: $error',
      );
    }
  }

  @override
  Future<String> complete({
    required String modelPath,
    required String prompt,
    String systemPrompt = '',
    List<InferenceAttachment> attachments = const [],
  }) async {
    final current = await initialize(modelPath: modelPath);
    if (!current.ready) {
      throw StateError(current.message);
    }
    throw UnsupportedError(
      'flutter_litert loaded the LiteRT interpreter, but free-form student text generation needs a model-specific tokenizer and text-generation signature wrapper.',
    );
  }

  @override
  Stream<String> stream({
    required String modelPath,
    required String prompt,
    String systemPrompt = '',
    List<InferenceAttachment> attachments = const [],
  }) async* {
    yield await complete(
      modelPath: modelPath,
      prompt: prompt,
      systemPrompt: systemPrompt,
      attachments: attachments,
    );
  }

  @override
  Future<void> cancel() async {
    _interpreter?.close();
    _interpreter = null;
    _loadedModelPath = '';
  }
}
