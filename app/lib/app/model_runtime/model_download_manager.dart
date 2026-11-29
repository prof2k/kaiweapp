import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/model_artifact_integrity_service.dart';

enum ModelDownloadStatus {
  notDownloaded,
  downloading,
  downloaded,
  failed;

  String get label {
    return switch (this) {
      ModelDownloadStatus.notDownloaded => 'Not downloaded',
      ModelDownloadStatus.downloading => 'Downloading',
      ModelDownloadStatus.downloaded => 'Downloaded',
      ModelDownloadStatus.failed => 'Failed',
    };
  }
}

enum DownloadableModelRuntime { liteRtLmPackage, tfliteInterpreter, cloudOnly }

class DownloadableModel {
  const DownloadableModel({
    required this.id,
    required this.name,
    required this.fileName,
    required this.sizeBytes,
    required this.minimumRamGb,
    required this.description,
    required this.capabilityLabel,
    required this.runtime,
    this.downloadUrl,
    this.cloudAvailable = false,
  });

  final String id;
  final String name;
  final String fileName;
  final int sizeBytes;
  final double minimumRamGb;
  final String description;
  final String capabilityLabel;
  final DownloadableModelRuntime runtime;
  final String? downloadUrl;
  final bool cloudAvailable;

  String get sizeLabel => _formatBytes(sizeBytes);
  bool get canDownload => downloadUrl != null;

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return 'Cloud';
    final gb = bytes / (1024 * 1024 * 1024);
    return '${gb.toStringAsFixed(gb >= 10 ? 0 : 1)} GB';
  }
}

class ModelDownloadSnapshot {
  const ModelDownloadSnapshot({
    required this.status,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.bytesPerSecond = 0,
    this.eta,
    this.localPath = '',
    this.errorMessage = '',
  });

  final ModelDownloadStatus status;
  final int receivedBytes;
  final int totalBytes;
  final double bytesPerSecond;
  final Duration? eta;
  final String localPath;
  final String errorMessage;

  double get progress {
    if (totalBytes <= 0) return 0;
    return (receivedBytes / totalBytes).clamp(0.0, 1.0);
  }

  String get progressLabel {
    if (status == ModelDownloadStatus.downloading) {
      final percent = totalBytes <= 0 ? 0 : (progress * 100).floor();
      return '$percent% · ${_formatBytes(receivedBytes)} of ${totalBytes <= 0 ? 'unknown' : _formatBytes(totalBytes)}';
    }
    if (status == ModelDownloadStatus.failed && errorMessage.isNotEmpty) {
      return errorMessage;
    }
    return status.label;
  }

  String get speedLabel {
    if (status != ModelDownloadStatus.downloading || bytesPerSecond <= 0) {
      return '';
    }
    return '${_formatBytes(bytesPerSecond.round())}/s';
  }

  String get etaLabel {
    final value = eta;
    if (status != ModelDownloadStatus.downloading || value == null) return '';
    if (value.inHours > 0) {
      return '${value.inHours}h ${value.inMinutes.remainder(60)}m left';
    }
    if (value.inMinutes > 0) return '${value.inMinutes}m left';
    return '${value.inSeconds.clamp(1, 59)}s left';
  }

  ModelDownloadSnapshot copyWith({
    ModelDownloadStatus? status,
    int? receivedBytes,
    int? totalBytes,
    double? bytesPerSecond,
    Duration? eta,
    String? localPath,
    String? errorMessage,
  }) {
    return ModelDownloadSnapshot(
      status: status ?? this.status,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      bytesPerSecond: bytesPerSecond ?? this.bytesPerSecond,
      eta: eta ?? this.eta,
      localPath: localPath ?? this.localPath,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'status': status.name,
      'receivedBytes': receivedBytes,
      'totalBytes': totalBytes,
      'localPath': localPath,
      'errorMessage': errorMessage,
    };
  }

  factory ModelDownloadSnapshot.fromJson(Map<String, dynamic> json) {
    final status = ModelDownloadStatus.values.firstWhere(
      (value) => value.name == json['status'],
      orElse: () => ModelDownloadStatus.notDownloaded,
    );
    return ModelDownloadSnapshot(
      status: status == ModelDownloadStatus.downloading
          ? ModelDownloadStatus.failed
          : status,
      receivedBytes: json['receivedBytes'] as int? ?? 0,
      totalBytes: json['totalBytes'] as int? ?? 0,
      localPath: json['localPath'] as String? ?? '',
      errorMessage: status == ModelDownloadStatus.downloading
          ? 'Download was interrupted. Tap retry to start again.'
          : json['errorMessage'] as String? ?? '',
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(2)} GB';
  }
}

abstract interface class ModelDownloadStore {
  Map<String, ModelDownloadSnapshot> loadSnapshots();

  Future<void> saveSnapshots(Map<String, ModelDownloadSnapshot> snapshots);
}

class SharedPreferencesModelDownloadStore implements ModelDownloadStore {
  const SharedPreferencesModelDownloadStore(this._preferences);

  static const _downloadsKey = 'kaiwe.model_downloads';

  final SharedPreferences _preferences;

  @override
  Map<String, ModelDownloadSnapshot> loadSnapshots() {
    final encoded = _preferences.getString(_downloadsKey);
    if (encoded == null || encoded.isEmpty) return {};
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map<String, dynamic>) return {};
      return {
        for (final entry in decoded.entries)
          if (entry.value is Map)
            entry.key: ModelDownloadSnapshot.fromJson(
              Map<String, dynamic>.from(entry.value as Map),
            ),
      };
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> saveSnapshots(
    Map<String, ModelDownloadSnapshot> snapshots,
  ) async {
    await _preferences.setString(
      _downloadsKey,
      jsonEncode({
        for (final entry in snapshots.entries) entry.key: entry.value.toJson(),
      }),
    );
  }
}

class MemoryModelDownloadStore implements ModelDownloadStore {
  MemoryModelDownloadStore([Map<String, ModelDownloadSnapshot>? snapshots])
    : _snapshots = Map.of(snapshots ?? const {});

  final Map<String, ModelDownloadSnapshot> _snapshots;

  @override
  Map<String, ModelDownloadSnapshot> loadSnapshots() => Map.of(_snapshots);

  @override
  Future<void> saveSnapshots(
    Map<String, ModelDownloadSnapshot> snapshots,
  ) async {
    _snapshots
      ..clear()
      ..addAll(snapshots);
  }
}

typedef ModelDirectoryProvider = Future<Directory> Function();
typedef ModelHttpClientFactory = HttpClient Function();
typedef WebModelInstaller =
    Future<void> Function({
      required DownloadableModel model,
      required void Function(int progress) onProgress,
    });

class ModelDownloadManager extends ChangeNotifier {
  ModelDownloadManager({
    ModelDownloadStore? store,
    ModelArtifactIntegrityService integrityService =
        const ModelArtifactIntegrityService(),
    ModelDirectoryProvider? modelDirectoryProvider,
    ModelHttpClientFactory? httpClientFactory,
    WebModelInstaller? webModelInstaller,
    bool? useWebModelStorage,
  }) : _store = store ?? MemoryModelDownloadStore(),
       _integrityService = integrityService,
       _modelDirectoryProvider = modelDirectoryProvider,
       _httpClientFactory = httpClientFactory ?? HttpClient.new,
       _webModelInstaller = webModelInstaller,
       _useWebModelStorage = useWebModelStorage ?? kIsWeb {
    _snapshots = _store.loadSnapshots();
    _initialization = _useWebModelStorage
        ? Future<void>.value()
        : _reconcileDownloadedFiles();
    unawaited(_initialization);
  }

  final ModelDownloadStore _store;
  final ModelArtifactIntegrityService _integrityService;
  final ModelDirectoryProvider? _modelDirectoryProvider;
  final ModelHttpClientFactory _httpClientFactory;
  final WebModelInstaller? _webModelInstaller;
  final bool _useWebModelStorage;
  late final Future<void> _initialization;
  late Map<String, ModelDownloadSnapshot> _snapshots;
  final Map<String, Future<void>> _activeDownloads = {};

  Future<void> get initialized => _initialization;

  ModelDownloadSnapshot snapshotFor(DownloadableModel model) {
    final snapshot = _snapshots[model.id];
    if (_useWebModelStorage &&
        snapshot?.status == ModelDownloadStatus.downloaded &&
        model.downloadUrl != null &&
        snapshot!.localPath != model.downloadUrl) {
      return const ModelDownloadSnapshot(
        status: ModelDownloadStatus.notDownloaded,
      );
    }
    return snapshot ??
        const ModelDownloadSnapshot(status: ModelDownloadStatus.notDownloaded);
  }

  Future<void> download(DownloadableModel model) {
    final activeDownload = _activeDownloads[model.id];
    if (activeDownload != null) return activeDownload;

    late final Future<void> trackedDownload;
    trackedDownload = _performDownload(model).whenComplete(() {
      if (identical(_activeDownloads[model.id], trackedDownload)) {
        _activeDownloads.remove(model.id);
      }
    });
    _activeDownloads[model.id] = trackedDownload;
    return trackedDownload;
  }

  Future<void> _performDownload(DownloadableModel model) async {
    final url = model.downloadUrl;
    if (url == null || url.isEmpty) {
      _setSnapshot(
        model.id,
        const ModelDownloadSnapshot(
          status: ModelDownloadStatus.failed,
          errorMessage: 'This model does not have a local download file.',
        ),
      );
      return;
    }
    if (_useWebModelStorage) {
      await _downloadForWeb(model, url);
      return;
    }

    final directory = await modelDirectory();
    final target = File('${directory.path}/${model.fileName}');
    final partial = File('${target.path}.download');
    final client = _httpClientFactory()..autoUncompress = false;
    final manifest = _integrityService.manifestFor(model.id);
    final expectedTotal = manifest?.byteLength ?? model.sizeBytes;
    final startedAt = DateTime.now();
    var received = 0;
    var lastNotification = DateTime.now();

    try {
      await directory.create(recursive: true);
      if (target.existsSync() && target.lengthSync() > 0) {
        try {
          final validation = await _integrityService.validateFile(
            modelId: model.id,
            file: target,
            fallbackExpectedLength: model.sizeBytes,
          );
          _setSnapshot(
            model.id,
            ModelDownloadSnapshot(
              status: ModelDownloadStatus.downloaded,
              receivedBytes: validation.byteLength,
              totalBytes: validation.byteLength,
              localPath: target.path,
            ),
          );
          return;
        } on ModelArtifactIntegrityException {
          await target.delete();
        }
      }
      if (partial.existsSync()) await partial.delete();
      _setSnapshot(
        model.id,
        ModelDownloadSnapshot(
          status: ModelDownloadStatus.downloading,
          totalBytes: expectedTotal,
          localPath: target.path,
        ),
      );
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Download failed with status ${response.statusCode}',
          uri: Uri.parse(url),
        );
      }
      final verifier = _integrityService.createVerifier(
        modelId: model.id,
        sourceContentLength: response.contentLength,
        fallbackExpectedLength: model.sizeBytes,
      );
      final total = verifier.expectedLength ?? expectedTotal;
      _setSnapshot(
        model.id,
        ModelDownloadSnapshot(
          status: ModelDownloadStatus.downloading,
          totalBytes: total,
          localPath: target.path,
        ),
      );
      final sink = partial.openWrite();
      try {
        await for (final chunk in response) {
          received += chunk.length;
          verifier.add(chunk);
          sink.add(chunk);
          final now = DateTime.now();
          if (now.difference(lastNotification).inMilliseconds >= 300 ||
              received == total) {
            lastNotification = now;
            final seconds = now.difference(startedAt).inMilliseconds / 1000;
            final speed = seconds <= 0 ? 0.0 : received / seconds;
            final remaining = total > received && speed > 0
                ? Duration(seconds: ((total - received) / speed).ceil())
                : null;
            _setSnapshot(
              model.id,
              ModelDownloadSnapshot(
                status: ModelDownloadStatus.downloading,
                receivedBytes: received,
                totalBytes: total,
                bytesPerSecond: speed,
                eta: remaining,
                localPath: target.path,
              ),
              persist: false,
            );
          }
        }
      } finally {
        await sink.close();
      }
      final validation = verifier.complete();
      if (target.existsSync()) await target.delete();
      await partial.rename(target.path);
      _setSnapshot(
        model.id,
        ModelDownloadSnapshot(
          status: ModelDownloadStatus.downloaded,
          receivedBytes: validation.byteLength,
          totalBytes: validation.byteLength,
          localPath: target.path,
        ),
      );
    } catch (error) {
      if (partial.existsSync()) await partial.delete();
      _setSnapshot(
        model.id,
        ModelDownloadSnapshot(
          status: ModelDownloadStatus.failed,
          receivedBytes: received,
          totalBytes: expectedTotal,
          localPath: target.path,
          errorMessage: error.toString(),
        ),
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<Directory> modelDirectory() async {
    if (_useWebModelStorage) {
      throw UnsupportedError(
        'Browser models are stored by Flutter Gemma, not in a local folder.',
      );
    }
    final provider = _modelDirectoryProvider;
    if (provider != null) return provider();
    final root = await getApplicationSupportDirectory();
    return Directory('${root.path}/models');
  }

  Future<void> openLocation(DownloadableModel model) async {
    if (_useWebModelStorage) {
      throw UnsupportedError(
        'Browser models are stored in private browser storage.',
      );
    }
    final snapshot = snapshotFor(model);
    final path = snapshot.localPath.isEmpty
        ? (await modelDirectory()).path
        : File(snapshot.localPath).parent.path;
    final uri = Uri.directory(path);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
      return;
    }
    if (!kIsWeb && Platform.isMacOS) {
      await Process.run('open', [path]);
      return;
    }
    if (!kIsWeb && Platform.isLinux) {
      await Process.run('xdg-open', [path]);
      return;
    }
    if (!kIsWeb && Platform.isWindows) {
      await Process.run('explorer', [path]);
      return;
    }
    throw UnsupportedError('Could not open model folder: $path');
  }

  void _setSnapshot(
    String modelId,
    ModelDownloadSnapshot snapshot, {
    bool persist = true,
  }) {
    _snapshots = {..._snapshots, modelId: snapshot};
    if (persist) unawaited(_store.saveSnapshots(_snapshots));
    notifyListeners();
  }

  Future<void> _downloadForWeb(DownloadableModel model, String url) async {
    final installer = _webModelInstaller;
    if (installer == null) {
      _setSnapshot(
        model.id,
        const ModelDownloadSnapshot(
          status: ModelDownloadStatus.failed,
          errorMessage: 'Flutter Gemma browser storage is not configured.',
        ),
      );
      return;
    }

    // Browser installation is delegated to Flutter Gemma and can use a
    // different artifact than the native model with the same logical id.
    final total = model.sizeBytes;
    final startedAt = DateTime.now();
    _setSnapshot(
      model.id,
      ModelDownloadSnapshot(
        status: ModelDownloadStatus.downloading,
        totalBytes: total,
        localPath: url,
      ),
    );
    try {
      await installer(
        model: model,
        onProgress: (progress) {
          final normalized = progress.clamp(0, 100);
          final received = total * normalized ~/ 100;
          final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
          final speed = elapsed <= 0 ? 0.0 : received * 1000 / elapsed;
          final remaining = speed > 0 && received < total
              ? Duration(seconds: ((total - received) / speed).ceil())
              : null;
          _setSnapshot(
            model.id,
            ModelDownloadSnapshot(
              status: ModelDownloadStatus.downloading,
              receivedBytes: received,
              totalBytes: total,
              bytesPerSecond: speed,
              eta: remaining,
              localPath: url,
            ),
            persist: false,
          );
        },
      );
      _setSnapshot(
        model.id,
        ModelDownloadSnapshot(
          status: ModelDownloadStatus.downloaded,
          receivedBytes: total,
          totalBytes: total,
          localPath: url,
        ),
      );
    } catch (error) {
      _setSnapshot(
        model.id,
        ModelDownloadSnapshot(
          status: ModelDownloadStatus.failed,
          totalBytes: total,
          localPath: url,
          errorMessage: error.toString(),
        ),
      );
    }
  }

  Future<void> _reconcileDownloadedFiles() async {
    if (_useWebModelStorage) return;
    var changed = false;
    final next = Map<String, ModelDownloadSnapshot>.of(_snapshots);
    for (final entry in _snapshots.entries) {
      final snapshot = entry.value;
      if (snapshot.status == ModelDownloadStatus.downloaded &&
          snapshot.localPath.isNotEmpty &&
          !File(snapshot.localPath).existsSync()) {
        next[entry.key] = snapshot.copyWith(
          status: ModelDownloadStatus.notDownloaded,
          errorMessage: '',
          localPath: '',
        );
        changed = true;
      }
    }
    if (changed) {
      _snapshots = next;
      await _store.saveSnapshots(_snapshots);
      notifyListeners();
    }
  }
}
