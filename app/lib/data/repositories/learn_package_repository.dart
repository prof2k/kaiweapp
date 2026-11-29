import 'package:flutter/foundation.dart';

import '../../domain/models/learn_package.dart';
import '../../domain/services/learn_document.dart';
import 'learn_package_store.dart';

class LearnPackageRepository extends ChangeNotifier {
  LearnPackageRepository({
    LearnPackage? initialPackage,
    LearnPackageStore? store,
    List<LearnPackage> samplePackages = const [],
  }) : _store = store ?? MemoryLearnPackageStore(),
       _samplePackagesById = {
         for (final package in _normalizeSamples(samplePackages))
           package.manifest.packageId: package,
       },
       _packages = <LearnPackage>[],
       _sampleOverridesById = <String, LearnPackage>{},
       _hiddenSamplePackageIds = Set<String>.of(
         (store ?? MemoryLearnPackageStore()).loadHiddenSamplePackageIds(),
       ) {
    _loadInitialPackages(initialPackage, store);
  }

  final LearnPackageStore _store;
  final Map<String, LearnPackage> _samplePackagesById;
  final Map<String, LearnPackage> _sampleOverridesById;
  final Set<String> _hiddenSamplePackageIds;
  final List<LearnPackage> _packages;
  String? _lastExportPath;

  static List<LearnPackage> _normalizeSamples(List<LearnPackage> packages) {
    return [
      for (final package in packages)
        LearnDocument.fromPackage(
          package.copyWith(
            manifest: package.manifest.copyWith(
              status: LearnPackageStatus.sample,
            ),
          ),
        ).toLearnPackage(),
    ];
  }

  void _loadInitialPackages(
    LearnPackage? initialPackage,
    LearnPackageStore? store,
  ) {
    if (initialPackage != null) {
      _loadStoredPackage(initialPackage);
      return;
    }
    final storedPackages = store?.loadPackages();
    if (storedPackages != null) {
      for (final package in storedPackages) {
        _loadStoredPackage(package);
      }
    }
  }

  void _loadStoredPackage(LearnPackage package) {
    final normalized = _normalize(package);
    if (_isSamplePackageId(normalized.manifest.packageId)) {
      if (normalized.manifest.status == LearnPackageStatus.sample) {
        _sampleOverridesById[normalized.manifest.packageId] = _asSample(
          normalized,
        );
      } else {
        _packages.add(normalized);
        _hiddenSamplePackageIds.add(normalized.manifest.packageId);
      }
      return;
    }
    _packages.add(normalized);
  }

  LearnPackage get currentPackage =>
      _packages.isNotEmpty ? _packages.last : samplePackages.last;

  String? get lastExportPath => _lastExportPath;

  List<LearnPackage> get userPackages => List.unmodifiable(_packages);

  List<LearnPackage> get samplePackages {
    return List.unmodifiable([
      for (final entry in _samplePackagesById.entries)
        if (!_hiddenSamplePackageIds.contains(entry.key))
          _sampleOverridesById[entry.key] ?? entry.value,
    ]);
  }

  List<LearnPackage> get packages =>
      List.unmodifiable([...samplePackages, ..._packages]);

  Future<void> addPackage(LearnPackage package) async {
    if (_isSamplePackageId(package.manifest.packageId)) return;
    await _persistMutation(() => _packages.add(_normalize(package)));
  }

  Future<void> savePackage(LearnPackage package) async {
    if (_isSamplePackageId(package.manifest.packageId) &&
        package.manifest.status == LearnPackageStatus.sample) {
      final normalized = _asSample(_normalize(package));
      await _persistMutation(() {
        _sampleOverridesById[normalized.manifest.packageId] = normalized;
        _hiddenSamplePackageIds.remove(normalized.manifest.packageId);
      });
      return;
    }
    final normalized = _normalize(package);
    await _persistMutation(() {
      _upsertUserPackage(normalized);
      if (_isSamplePackageId(normalized.manifest.packageId)) {
        _sampleOverridesById.remove(normalized.manifest.packageId);
        _hiddenSamplePackageIds.add(normalized.manifest.packageId);
      }
    });
  }

  Future<void> deletePackage(String packageId) async {
    if (_isSamplePackageId(packageId)) {
      final promotedDraftIndex = _packages.indexWhere(
        (item) => item.manifest.packageId == packageId,
      );
      await _persistMutation(() {
        if (promotedDraftIndex == -1) {
          _sampleOverridesById.remove(packageId);
          _hiddenSamplePackageIds.add(packageId);
        } else {
          _packages.removeAt(promotedDraftIndex);
          _hiddenSamplePackageIds.remove(packageId);
        }
      });
      return;
    }
    await _persistMutation(
      () =>
          _packages.removeWhere((item) => item.manifest.packageId == packageId),
    );
  }

  Future<void> clearLocalData() async {
    await _persistMutation(() {
      _packages.clear();
      _sampleOverridesById.clear();
      _hiddenSamplePackageIds.clear();
      _lastExportPath = null;
    });
  }

  void rememberExportPath(String path) {
    _lastExportPath = path;
    notifyListeners();
  }

  Future<void> _persist() async {
    await _store.savePackages([..._packages, ..._sampleOverridesById.values]);
    await _store.saveHiddenSamplePackageIds(_hiddenSamplePackageIds);
  }

  Future<void> _persistMutation(void Function() mutate) async {
    final packagesBefore = List<LearnPackage>.of(_packages);
    final overridesBefore = Map<String, LearnPackage>.of(_sampleOverridesById);
    final hiddenBefore = Set<String>.of(_hiddenSamplePackageIds);
    final lastExportPathBefore = _lastExportPath;
    mutate();
    try {
      await _persist();
    } catch (_) {
      _packages
        ..clear()
        ..addAll(packagesBefore);
      _sampleOverridesById
        ..clear()
        ..addAll(overridesBefore);
      _hiddenSamplePackageIds
        ..clear()
        ..addAll(hiddenBefore);
      _lastExportPath = lastExportPathBefore;
      rethrow;
    }
    notifyListeners();
  }

  LearnPackage _normalize(LearnPackage package) {
    return LearnDocument.fromPackage(package).toLearnPackage();
  }

  bool _isSamplePackageId(String packageId) {
    return _samplePackagesById.containsKey(packageId);
  }

  void _upsertUserPackage(LearnPackage package) {
    final index = _packages.indexWhere(
      (item) => item.manifest.packageId == package.manifest.packageId,
    );
    if (index == -1) {
      _packages.add(package);
    } else {
      _packages[index] = package;
    }
  }

  LearnPackage _asSample(LearnPackage package) {
    return package.copyWith(
      manifest: package.manifest.copyWith(status: LearnPackageStatus.sample),
    );
  }
}
