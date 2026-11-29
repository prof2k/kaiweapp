import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/learn_package.dart';
import '../../domain/services/learn_bundle_codec.dart';
import '../../domain/services/learn_id_normalizer.dart';
import '../../domain/services/learn_validator.dart';
import 'learn_package_store.dart';

class FileLearnPackageStore implements LearnPackageStore {
  FileLearnPackageStore._({
    required Directory directory,
    required SharedPreferences preferences,
    required LearnBundleCodec codec,
  }) : _directory = directory,
       _preferencesStore = SharedPreferencesLearnPackageStore(
         preferences,
         codec: codec,
       ),
       _codec = codec;

  static const indexFileName = 'index.json';
  static const _indexVersion = 1;
  static const _archivePrefix = 'package-';

  final Directory _directory;
  final SharedPreferencesLearnPackageStore _preferencesStore;
  final LearnBundleCodec _codec;
  List<LearnPackage> _packages = const [];
  bool _hasSavedPackages = false;
  Future<void> _writeQueue = Future<void>.value();
  int _writeSequence = 0;

  static Future<FileLearnPackageStore> open({
    required Directory directory,
    required SharedPreferences preferences,
    LearnBundleCodec codec = const LearnBundleCodec(),
  }) async {
    final store = FileLearnPackageStore._(
      directory: directory,
      preferences: preferences,
      codec: codec,
    );
    await store._directory.create(recursive: true);
    await store._deleteTemporaryFiles();

    final stored = await store._readPackages();
    if (stored != null) {
      store
        .._packages = stored.packages
        .._hasSavedPackages = true;
      if (stored.needsRepair) {
        await store.savePackages(stored.packages);
      }
      return store;
    }

    final legacyPackages = store._preferencesStore.loadPackages();
    if (legacyPackages != null) {
      await store.savePackages(legacyPackages);
      await store._preferencesStore.clearPackages();
    }
    return store;
  }

  @override
  List<LearnPackage>? loadPackages() {
    return _hasSavedPackages ? List<LearnPackage>.of(_packages) : null;
  }

  @override
  Future<void> savePackages(List<LearnPackage> packages) {
    final snapshot = List<LearnPackage>.of(packages);
    final previousWrite = _writeQueue;
    final operation = () async {
      try {
        await previousWrite;
      } catch (_) {
        // A failed write must not prevent a later save from being attempted.
      }
      await _savePackages(snapshot);
    }();
    _writeQueue = operation;
    return operation;
  }

  @override
  Set<String> loadHiddenSamplePackageIds() {
    return _preferencesStore.loadHiddenSamplePackageIds();
  }

  @override
  Future<void> saveHiddenSamplePackageIds(Set<String> packageIds) {
    return _preferencesStore.saveHiddenSamplePackageIds(packageIds);
  }

  Future<_ReadPackagesResult?> _readPackages() async {
    final indexFile = File.fromUri(_directory.uri.resolve(indexFileName));
    if (!await indexFile.exists()) return null;

    try {
      final index = jsonDecode(await indexFile.readAsString());
      if (index is! Map<String, dynamic> ||
          index['version'] != _indexVersion ||
          index['archives'] is! List<dynamic>) {
        return null;
      }

      final packages = <LearnPackage>[];
      final packageIds = <String>{};
      var needsRepair = false;
      for (final value in index['archives'] as List<dynamic>) {
        if (value is! Map<String, dynamic>) {
          needsRepair = true;
          continue;
        }
        final packageId = value['packageId'];
        final fileName = value['file'];
        if (packageId is! String ||
            fileName is! String ||
            !_isArchiveFileName(fileName) ||
            packageIds.contains(packageId)) {
          needsRepair = true;
          continue;
        }

        try {
          final archiveFile = File.fromUri(_directory.uri.resolve(fileName));
          final package = _codec.decode(
            await archiveFile.readAsBytes(),
            level: LearnValidationLevel.draft,
          );
          if (package.manifest.packageId != packageId) {
            needsRepair = true;
            continue;
          }
          packages.add(package);
          packageIds.add(packageId);
        } catch (_) {
          needsRepair = true;
        }
      }
      return _ReadPackagesResult(packages, needsRepair: needsRepair);
    } catch (_) {
      return null;
    }
  }

  Future<void> _savePackages(List<LearnPackage> packages) async {
    final writeId =
        '${DateTime.now().microsecondsSinceEpoch}-${_writeSequence++}';
    final archives = <Map<String, String>>[];
    final newArchiveFiles = <File>[];

    try {
      for (var index = 0; index < packages.length; index++) {
        final normalized = const LearnIdNormalizer().normalize(packages[index]);
        final fileName = '$_archivePrefix$writeId-$index.learn';
        final archiveFile = File.fromUri(_directory.uri.resolve(fileName));
        await _atomicWrite(
          archiveFile,
          _codec.encode(normalized, level: LearnValidationLevel.draft),
        );
        newArchiveFiles.add(archiveFile);
        archives.add({
          'packageId': normalized.manifest.packageId,
          'file': fileName,
        });
      }

      final indexFile = File.fromUri(_directory.uri.resolve(indexFileName));
      await _atomicWrite(
        indexFile,
        utf8.encode(
          jsonEncode({'version': _indexVersion, 'archives': archives}),
        ),
      );
    } catch (_) {
      for (final file in newArchiveFiles) {
        try {
          await file.delete();
        } catch (_) {
          // Orphan cleanup is best-effort; the committed index remains valid.
        }
      }
      rethrow;
    }

    _packages = [
      for (final package in packages)
        const LearnIdNormalizer().normalize(package),
    ];
    _hasSavedPackages = true;
    try {
      await _deleteStaleArchives(archives.map((item) => item['file']!).toSet());
    } catch (_) {
      // Cleanup does not affect the newly committed index.
    }
  }

  Future<void> _atomicWrite(File target, List<int> bytes) async {
    final tempFile = File(
      '${target.path}.tmp-'
      '${DateTime.now().microsecondsSinceEpoch}-${_writeSequence++}',
    );
    try {
      await tempFile.writeAsBytes(bytes, flush: true);
      await tempFile.rename(target.path);
    } catch (_) {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      rethrow;
    }
  }

  Future<void> _deleteStaleArchives(Set<String> activeFileNames) async {
    await for (final entity in _directory.list()) {
      if (entity is! File) continue;
      final fileName = entity.uri.pathSegments.last;
      if (_isArchiveFileName(fileName) && !activeFileNames.contains(fileName)) {
        try {
          await entity.delete();
        } catch (_) {
          // A stale archive can be retried after the next successful save.
        }
      }
    }
  }

  Future<void> _deleteTemporaryFiles() async {
    try {
      await for (final entity in _directory.list()) {
        if (entity is! File || !entity.path.contains('.tmp-')) continue;
        try {
          await entity.delete();
        } catch (_) {
          // A later launch or save can retry abandoned temp-file cleanup.
        }
      }
    } catch (_) {
      // Temp-file cleanup must not prevent loading committed package data.
    }
  }

  static bool _isArchiveFileName(String fileName) {
    return fileName.startsWith(_archivePrefix) &&
        fileName.endsWith('.learn') &&
        !fileName.contains('/') &&
        !fileName.contains(r'\');
  }
}

class _ReadPackagesResult {
  const _ReadPackagesResult(this.packages, {required this.needsRepair});

  final List<LearnPackage> packages;
  final bool needsRepair;
}
