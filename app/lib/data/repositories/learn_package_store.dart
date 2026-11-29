import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/learn_package.dart';
import '../../domain/services/learn_bundle_codec.dart';
import '../../domain/services/learn_id_normalizer.dart';
import '../../domain/services/learn_validator.dart';

abstract interface class LearnPackageStore {
  List<LearnPackage>? loadPackages();

  Future<void> savePackages(List<LearnPackage> packages);

  Set<String> loadHiddenSamplePackageIds();

  Future<void> saveHiddenSamplePackageIds(Set<String> packageIds);
}

class SharedPreferencesLearnPackageStore implements LearnPackageStore {
  const SharedPreferencesLearnPackageStore(
    this._preferences, {
    LearnBundleCodec codec = const LearnBundleCodec(),
  }) : _codec = codec;

  static const packagesKey = 'kaiwe.learn.packages';
  static const _hiddenSamplesKey = 'kaiwe.learn.hiddenSamples';

  final SharedPreferences _preferences;
  final LearnBundleCodec _codec;

  @override
  List<LearnPackage>? loadPackages() {
    final encodedPackages = _preferences.getStringList(packagesKey);
    if (encodedPackages == null) return null;
    if (encodedPackages.isEmpty) return const [];

    final packages = <LearnPackage>[];
    var sawCorruptEntry = false;
    for (final encodedPackage in encodedPackages) {
      try {
        packages.add(
          _codec.decode(
            base64Decode(encodedPackage),
            level: LearnValidationLevel.draft,
          ),
        );
      } catch (_) {
        sawCorruptEntry = true;
      }
    }

    if (sawCorruptEntry && packages.isEmpty) {
      savePackages(const []);
      return null;
    }
    if (sawCorruptEntry) {
      savePackages(packages);
    }
    return packages;
  }

  @override
  Future<void> savePackages(List<LearnPackage> packages) async {
    final encodedPackages = packages
        .map(
          (package) => base64Encode(
            _codec.encode(
              const LearnIdNormalizer().normalize(package),
              level: LearnValidationLevel.draft,
            ),
          ),
        )
        .toList(growable: false);
    await _preferences.setStringList(packagesKey, encodedPackages);
  }

  Future<void> clearPackages() async {
    await _preferences.remove(packagesKey);
  }

  @override
  Set<String> loadHiddenSamplePackageIds() {
    return (_preferences.getStringList(_hiddenSamplesKey) ?? const []).toSet();
  }

  @override
  Future<void> saveHiddenSamplePackageIds(Set<String> packageIds) async {
    await _preferences.setStringList(_hiddenSamplesKey, packageIds.toList());
  }
}

class MemoryLearnPackageStore implements LearnPackageStore {
  MemoryLearnPackageStore([List<LearnPackage>? packages])
    : _packages = List.of(packages ?? const []),
      _hasSavedPackages = packages != null;

  final List<LearnPackage> _packages;
  final Set<String> _hiddenSamplePackageIds = {};
  bool _hasSavedPackages;

  @override
  List<LearnPackage>? loadPackages() =>
      _hasSavedPackages ? List.of(_packages) : null;

  @override
  Future<void> savePackages(List<LearnPackage> packages) async {
    _hasSavedPackages = true;
    _packages
      ..clear()
      ..addAll(packages);
  }

  @override
  Set<String> loadHiddenSamplePackageIds() => Set.of(_hiddenSamplePackageIds);

  @override
  Future<void> saveHiddenSamplePackageIds(Set<String> packageIds) async {
    _hiddenSamplePackageIds
      ..clear()
      ..addAll(packageIds);
  }
}
