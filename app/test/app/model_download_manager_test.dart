import 'dart:io';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/model_runtime/model_download_manager.dart';
import 'package:kaiwe/data/services/model_artifact_integrity_service.dart';

void main() {
  test('interrupted downloads reload as failed with retry copy', () {
    final snapshot = ModelDownloadSnapshot.fromJson({
      'status': 'downloading',
      'receivedBytes': 128,
      'totalBytes': 256,
      'localPath': '/tmp/model.litertlm',
    });

    expect(snapshot.status, ModelDownloadStatus.failed);
    expect(snapshot.receivedBytes, 128);
    expect(snapshot.totalBytes, 256);
    expect(snapshot.localPath, '/tmp/model.litertlm');
    expect(snapshot.errorMessage, contains('interrupted'));
  });

  test('memory download store persists model snapshots', () async {
    final store = MemoryModelDownloadStore();
    await store.saveSnapshots({
      'gemma-4-e2b': const ModelDownloadSnapshot(
        status: ModelDownloadStatus.downloaded,
        receivedBytes: 10,
        totalBytes: 10,
        localPath: '/models/gemma-4-e2b-it.litertlm',
      ),
    });

    final loaded = store.loadSnapshots();

    expect(loaded['gemma-4-e2b']?.status, ModelDownloadStatus.downloaded);
    expect(loaded['gemma-4-e2b']?.localPath, '/models/gemma-4-e2b-it.litertlm');
  });

  test(
    'initialization clears a downloaded snapshot whose file is gone',
    () async {
      final store = MemoryModelDownloadStore({
        'test-model': const ModelDownloadSnapshot(
          status: ModelDownloadStatus.downloaded,
          receivedBytes: 3,
          totalBytes: 3,
          localPath: '/path/that/does/not/exist/model.litertlm',
        ),
      });
      final manager = ModelDownloadManager(store: store);
      final model = _model(Uri.parse('https://example.com/model.litertlm'));

      await manager.initialized;

      expect(
        manager.snapshotFor(model).status,
        ModelDownloadStatus.notDownloaded,
      );
      expect(manager.snapshotFor(model).localPath, isEmpty);
    },
  );

  test('verified download is promoted to the final model path', () async {
    final fixture = await _DownloadFixture.start([1, 2, 3]);
    addTearDown(fixture.close);
    final manager = ModelDownloadManager(
      integrityService: _integrityService,
      modelDirectoryProvider: () async => fixture.modelDirectory,
    );
    final model = _model(fixture.downloadUrl);

    await manager.download(model);

    final snapshot = manager.snapshotFor(model);
    expect(snapshot.status, ModelDownloadStatus.downloaded);
    expect(snapshot.receivedBytes, 3);
    expect(await File(snapshot.localPath).readAsBytes(), [1, 2, 3]);
    expect(File('${snapshot.localPath}.download').existsSync(), isFalse);
  });

  test('hash mismatch is failed and partial file is removed', () async {
    final fixture = await _DownloadFixture.start([1, 2, 4]);
    addTearDown(fixture.close);
    final manager = ModelDownloadManager(
      integrityService: _integrityService,
      modelDirectoryProvider: () async => fixture.modelDirectory,
    );
    final model = _model(fixture.downloadUrl);

    await manager.download(model);

    final snapshot = manager.snapshotFor(model);
    expect(snapshot.status, ModelDownloadStatus.failed);
    expect(snapshot.errorMessage, contains('SHA-256 did not match'));
    expect(File(snapshot.localPath).existsSync(), isFalse);
    expect(File('${snapshot.localPath}.download').existsSync(), isFalse);
  });

  test('short source response is rejected before file promotion', () async {
    final fixture = await _DownloadFixture.start([1, 2]);
    addTearDown(fixture.close);
    final manager = ModelDownloadManager(
      integrityService: _integrityService,
      modelDirectoryProvider: () async => fixture.modelDirectory,
    );
    final model = _model(fixture.downloadUrl);

    await manager.download(model);

    final snapshot = manager.snapshotFor(model);
    expect(snapshot.status, ModelDownloadStatus.failed);
    expect(snapshot.errorMessage, contains('source reported 2 bytes'));
    expect(File(snapshot.localPath).existsSync(), isFalse);
    expect(File('${snapshot.localPath}.download').existsSync(), isFalse);
  });

  test('corrupt existing artifact is replaced instead of selected', () async {
    final fixture = await _DownloadFixture.start([1, 2, 3]);
    addTearDown(fixture.close);
    final target = File('${fixture.modelDirectory.path}/test-model.litertlm');
    await target.parent.create(recursive: true);
    await target.writeAsBytes([1, 2, 4]);
    final manager = ModelDownloadManager(
      integrityService: _integrityService,
      modelDirectoryProvider: () async => fixture.modelDirectory,
    );
    final model = _model(fixture.downloadUrl);

    await manager.download(model);

    expect(fixture.requestCount, 1);
    expect(manager.snapshotFor(model).status, ModelDownloadStatus.downloaded);
    expect(await target.readAsBytes(), [1, 2, 3]);
  });

  test('browser downloads use the Flutter Gemma model installer', () async {
    var installCalls = 0;
    final manager = ModelDownloadManager(
      useWebModelStorage: true,
      webModelInstaller: ({required model, required onProgress}) async {
        installCalls += 1;
        onProgress(40);
        onProgress(100);
      },
    );
    const model = DownloadableModel(
      id: 'web-gemma',
      name: 'Web Gemma',
      fileName: 'web-gemma.litertlm',
      sizeBytes: 100,
      minimumRamGb: 1,
      description: 'Browser model',
      capabilityLabel: 'Text',
      runtime: DownloadableModelRuntime.liteRtLmPackage,
      downloadUrl: 'https://example.com/web-gemma.litertlm?download=true',
    );

    await manager.download(model);

    final snapshot = manager.snapshotFor(model);
    expect(installCalls, 1);
    expect(snapshot.status, ModelDownloadStatus.downloaded);
    expect(snapshot.receivedBytes, 100);
    expect(snapshot.localPath, model.downloadUrl);
  });

  test('concurrent callers join the same background download', () async {
    var installCalls = 0;
    final finishInstall = Completer<void>();
    final manager = ModelDownloadManager(
      useWebModelStorage: true,
      webModelInstaller: ({required model, required onProgress}) async {
        installCalls += 1;
        await finishInstall.future;
        onProgress(100);
      },
    );
    const model = DownloadableModel(
      id: 'web-gemma',
      name: 'Web Gemma',
      fileName: 'web-gemma.litertlm',
      sizeBytes: 100,
      minimumRamGb: 1,
      description: 'Browser model',
      capabilityLabel: 'Text',
      runtime: DownloadableModelRuntime.liteRtLmPackage,
      downloadUrl: 'https://example.com/web-gemma.litertlm?download=true',
    );

    final first = manager.download(model);
    final second = manager.download(model);
    finishInstall.complete();
    await Future.wait([first, second]);

    expect(installCalls, 1);
    expect(manager.snapshotFor(model).status, ModelDownloadStatus.downloaded);
  });

  test(
    'browser download fails clearly when its installer is unavailable',
    () async {
      final manager = ModelDownloadManager(useWebModelStorage: true);
      const model = DownloadableModel(
        id: 'web-gemma',
        name: 'Web Gemma',
        fileName: 'web-gemma.litertlm',
        sizeBytes: 100,
        minimumRamGb: 1,
        description: 'Browser model',
        capabilityLabel: 'Text',
        runtime: DownloadableModelRuntime.liteRtLmPackage,
        downloadUrl: 'https://example.com/web-gemma.litertlm',
      );

      await manager.download(model);

      expect(manager.snapshotFor(model).status, ModelDownloadStatus.failed);
      expect(
        manager.snapshotFor(model).errorMessage,
        contains('browser storage is not configured'),
      );
    },
  );
}

const _integrityService = ModelArtifactIntegrityService(
  manifests: {
    'test-model': ModelArtifactManifest(
      byteLength: 3,
      sha256:
          '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81',
    ),
  },
);

DownloadableModel _model(Uri downloadUrl) {
  return DownloadableModel(
    id: 'test-model',
    name: 'Test model',
    fileName: 'test-model.litertlm',
    sizeBytes: 3,
    minimumRamGb: 1,
    description: 'Test model',
    capabilityLabel: 'Text',
    runtime: DownloadableModelRuntime.liteRtLmPackage,
    downloadUrl: downloadUrl.toString(),
  );
}

class _DownloadFixture {
  _DownloadFixture._({required this.server, required this.modelDirectory});

  final HttpServer server;
  final Directory modelDirectory;
  int requestCount = 0;

  Uri get downloadUrl =>
      Uri.parse('http://${server.address.host}:${server.port}/model.litertlm');

  static Future<_DownloadFixture> start(List<int> responseBytes) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final directory = await Directory.systemTemp.createTemp(
      'kaiwe-model-download-',
    );
    final fixture = _DownloadFixture._(
      server: server,
      modelDirectory: directory,
    );
    server.listen((request) async {
      fixture.requestCount += 1;
      request.response.contentLength = responseBytes.length;
      request.response.add(responseBytes);
      await request.response.close();
    });
    return fixture;
  }

  Future<void> close() async {
    await server.close(force: true);
    await modelDirectory.delete(recursive: true);
  }
}
