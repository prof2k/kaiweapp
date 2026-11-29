import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/data/repositories/learn_package_file_store.dart';
import 'package:kaiwe/data/repositories/learn_package_store.dart';
import 'package:kaiwe/domain/models/learn_asset.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory directory;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    directory = await Directory.systemTemp.createTemp(
      'kaiwe-learn-package-store-',
    );
  });

  tearDown(() async {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  test(
    'stores media packages as indexed learn archives and reloads them',
    () async {
      final preferences = await SharedPreferences.getInstance();
      final store = await FileLearnPackageStore.open(
        directory: directory,
        preferences: preferences,
      );
      final package = _packageWithMedia(title: 'Plant Media');

      await store.savePackages([package]);

      final files = await directory
          .list()
          .where((entity) => entity is File)
          .toList();
      final archiveFiles = files
          .where((entity) => entity.path.endsWith('.learn'))
          .toList();
      expect(archiveFiles, hasLength(1));
      expect(files.where((entity) => entity.path.contains('.tmp-')), isEmpty);

      final index =
          jsonDecode(
                await File.fromUri(
                  directory.uri.resolve(FileLearnPackageStore.indexFileName),
                ).readAsString(),
              )
              as Map<String, dynamic>;
      expect(index['version'], 1);
      expect(index['archives'], hasLength(1));
      expect(
        (index['archives'] as List<dynamic>).single,
        containsPair('packageId', package.manifest.packageId),
      );
      expect(
        preferences.getStringList(
          SharedPreferencesLearnPackageStore.packagesKey,
        ),
        isNull,
      );

      final reopened = await FileLearnPackageStore.open(
        directory: directory,
        preferences: preferences,
      );
      final restored = reopened.loadPackages()!.single;
      expect(restored.course.title, 'Plant Media');
      expect(
        restored.assetBytes['assets/media/diagram.bin'],
        package.assetBytes['assets/media/diagram.bin'],
      );
    },
  );

  test(
    'migrates legacy package preferences but keeps hidden sample ids',
    () async {
      SharedPreferences.setMockInitialValues({
        'kaiwe.learn.hiddenSamples': ['sample-one'],
      });
      final preferences = await SharedPreferences.getInstance();
      final legacyStore = SharedPreferencesLearnPackageStore(preferences);
      final package = _packageWithMedia(title: 'Legacy Media');
      await legacyStore.savePackages([package]);

      final store = await FileLearnPackageStore.open(
        directory: directory,
        preferences: preferences,
      );

      expect(store.loadPackages()!.single.course.title, 'Legacy Media');
      expect(store.loadHiddenSamplePackageIds(), {'sample-one'});
      expect(
        preferences.getStringList(
          SharedPreferencesLearnPackageStore.packagesKey,
        ),
        isNull,
      );
      expect(preferences.getStringList('kaiwe.learn.hiddenSamples'), [
        'sample-one',
      ]);
      expect(
        await File.fromUri(
          directory.uri.resolve(FileLearnPackageStore.indexFileName),
        ).exists(),
        isTrue,
      );
    },
  );

  test('atomically replaces the index and removes stale archives', () async {
    final preferences = await SharedPreferences.getInstance();
    final store = await FileLearnPackageStore.open(
      directory: directory,
      preferences: preferences,
    );
    final package = buildSampleFractionsPackage(title: 'First title');
    await store.savePackages([package]);
    final firstArchive = await _singleArchivePath(directory);

    await store.savePackages([
      package.copyWith(course: package.course.copyWith(title: 'Second title')),
    ]);

    final secondArchive = await _singleArchivePath(directory);
    expect(secondArchive, isNot(firstArchive));
    expect(await File(firstArchive).exists(), isFalse);
    expect(
      await directory
          .list()
          .where((entity) => entity.path.contains('.tmp-'))
          .isEmpty,
      isTrue,
    );
    final reopened = await FileLearnPackageStore.open(
      directory: directory,
      preferences: preferences,
    );
    expect(reopened.loadPackages()!.single.course.title, 'Second title');
  });

  test('persists deletion of the final package as an empty index', () async {
    final preferences = await SharedPreferences.getInstance();
    final store = await FileLearnPackageStore.open(
      directory: directory,
      preferences: preferences,
    );
    await store.savePackages([buildSampleFractionsPackage()]);

    await store.savePackages(const []);

    final reopened = await FileLearnPackageStore.open(
      directory: directory,
      preferences: preferences,
    );
    expect(reopened.loadPackages(), isEmpty);
    expect(await _archivePaths(directory), isEmpty);
  });

  test('repairs an index containing one corrupt archive', () async {
    final preferences = await SharedPreferences.getInstance();
    final store = await FileLearnPackageStore.open(
      directory: directory,
      preferences: preferences,
    );
    final first = buildSampleFractionsPackage(title: 'Corrupt me');
    final secondBase = buildSampleFractionsPackage(title: 'Keep me');
    final second = secondBase.copyWith(
      manifest: secondBase.manifest.copyWith(packageId: 'keep-package'),
    );
    await store.savePackages([first, second]);

    final indexFile = File.fromUri(
      directory.uri.resolve(FileLearnPackageStore.indexFileName),
    );
    final index =
        jsonDecode(await indexFile.readAsString()) as Map<String, dynamic>;
    final entries = index['archives'] as List<dynamic>;
    final corruptFileName =
        (entries.first as Map<String, dynamic>)['file'] as String;
    await File.fromUri(
      directory.uri.resolve(corruptFileName),
    ).writeAsString('not a learn archive', flush: true);

    final reopened = await FileLearnPackageStore.open(
      directory: directory,
      preferences: preferences,
    );

    expect(reopened.loadPackages()!.map((package) => package.course.title), [
      'Keep me',
    ]);
    expect(await _archivePaths(directory), hasLength(1));
  });
}

LearnPackage _packageWithMedia({required String title}) {
  final package = buildSampleFractionsPackage(title: title);
  final bytes = List<int>.generate(256 * 1024, (index) => index % 251);
  return package.copyWith(
    manifest: package.manifest.copyWith(
      assets: const [
        LearnAsset(
          path: 'assets/media/diagram.bin',
          mediaType: 'application/octet-stream',
          description: 'Lesson diagram',
        ),
      ],
    ),
    assetBytes: {'assets/media/diagram.bin': bytes},
  );
}

Future<String> _singleArchivePath(Directory directory) async {
  return (await _archivePaths(directory)).single;
}

Future<List<String>> _archivePaths(Directory directory) async {
  return directory
      .list()
      .where((entity) => entity is File && entity.path.endsWith('.learn'))
      .map((entity) => entity.path)
      .toList();
}
