import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/domain/models/learn_asset.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/domain/services/learn_bundle_codec.dart';
import 'package:kaiwe/domain/services/learn_codec.dart';
import 'package:kaiwe/domain/services/learn_validator.dart';

void main() {
  test('lesson summary survives .learn normalization and round-trips', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage();
    final lessons = package.course.lessons;
    const summary =
        '- Name equal parts.\n- Identify halves.\n- Identify quarters.';
    final updated = package.copyWith(
      course: package.course.copyWith(
        lessons: [
          lessons.first.copyWith(summary: summary),
          ...lessons.skip(1),
        ],
      ),
    );
    final bytes = codec.encode(updated);
    final decoded = codec.decode(bytes);
    expect(decoded.course.lessons.first.summary, summary);
    expect(decoded.course.lessons.last.summary, isNull);
    expect(codec.encode(decoded), bytes);
  });

  test('LearnBundleCodec exports and imports .learn zip', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage();

    final bytes = codec.encode(package);
    final decoded = codec.decode(bytes);

    expect(decoded.manifest.entrypoint, 'course.json');
    expect(decoded.manifest.assets.single.path, 'assets/fraction-circle.txt');
    expect(decoded.assetBytes.keys, contains('assets/fraction-circle.txt'));
    expect(decoded.course.title, package.course.title);
  });

  test('LearnBundleCodec rejects missing declared assets', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage().copyWith(assetBytes: {});

    expect(() => codec.encode(package), throwsA(isA<LearnBundleException>()));
  });

  test('LearnBundleCodec rejects courses with zero lessons', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage();
    final invalid = package.copyWith(
      course: package.course.copyWith(lessons: const []),
    );

    expect(
      () => codec.encode(invalid),
      _throwsBundleContaining('at least one lesson'),
    );
    expect(
      () => codec.decode(_rawBundle(invalid)),
      _throwsBundleContaining('at least one lesson'),
    );
  });

  test('LearnBundleCodec rejects lessons with no blocks', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage();
    final invalid = package.copyWith(
      course: package.course.copyWith(
        lessons: [package.course.lessons.first.copyWith(blocks: const [])],
      ),
    );

    expect(
      () => codec.encode(invalid),
      _throwsBundleContaining('at least one block'),
    );
    expect(
      () => codec.decode(_rawBundle(invalid)),
      _throwsBundleContaining('at least one block'),
    );
  });

  test(
    'LearnBundleCodec keeps draft validation explicit for local storage',
    () {
      const codec = LearnBundleCodec();
      final package = buildSampleFractionsPackage();
      final draft = package.copyWith(
        course: package.course.copyWith(lessons: const []),
      );
      final bytes = codec.encode(draft, level: LearnValidationLevel.draft);

      expect(
        () => codec.decode(bytes),
        _throwsBundleContaining('at least one lesson'),
      );
      expect(
        codec.decode(bytes, level: LearnValidationLevel.draft).course.lessons,
        isEmpty,
      );
    },
  );

  test('LearnBundleCodec rejects unsafe and duplicate asset paths', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage();
    const unsafePath = 'assets/../course.json';
    final unsafe = package.copyWith(
      manifest: package.manifest.copyWith(
        assets: const [
          LearnAsset(
            path: unsafePath,
            mediaType: 'application/json',
            description: '',
          ),
        ],
      ),
      assetBytes: const {
        unsafePath: [1],
      },
    );
    final duplicate = package.copyWith(
      manifest: package.manifest.copyWith(
        assets: [
          package.manifest.assets.single,
          package.manifest.assets.single,
        ],
      ),
    );

    expect(() => codec.encode(unsafe), _throwsBundleContaining('unsafe'));
    expect(
      () => codec.encode(duplicate),
      _throwsBundleContaining('Duplicate asset path'),
    );
  });

  test('LearnBundleCodec rejects malformed archives and JSON', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage();

    expect(
      () => codec.decode(const [1, 2, 3]),
      throwsA(isA<LearnBundleException>()),
    );
    expect(
      () => codec.decode(_rawBundle(package, manifestSource: '{')),
      throwsA(isA<LearnBundleException>()),
    );
  });

  test('LearnBundleCodec rejects unsafe and duplicate archive entries', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage();

    expect(
      () => codec.decode(
        _rawBundle(
          package,
          extraFiles: [ArchiveFile.string('../escape.txt', 'escape')],
        ),
      ),
      _throwsBundleContaining('Unsafe archive path'),
    );
    expect(
      () => codec.decode(_rawBundle(package, duplicateManifest: true)),
      _throwsBundleContaining('Duplicate archive entry: manifest.json'),
    );
  });

  test('LearnBundleCodec enforces compressed and uncompressed limits', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage();
    final bytes = codec.encode(package);
    final compressedLimit = LearnBundleCodec(
      maxCompressedBytes: bytes.length - 1,
    );
    const uncompressedLimit = LearnBundleCodec(maxUncompressedBytes: 512);

    expect(
      () => compressedLimit.encode(package),
      _throwsBundleContaining('Compressed .learn bundle exceeds'),
    );
    expect(
      () => compressedLimit.decode(bytes),
      _throwsBundleContaining('Compressed .learn bundle exceeds'),
    );
    expect(
      () => uncompressedLimit.encode(package),
      _throwsBundleContaining('Uncompressed .learn bundle exceeds'),
    );
    expect(
      () => uncompressedLimit.decode(bytes),
      _throwsBundleContaining('Uncompressed .learn bundle exceeds'),
    );
  });

  test('LearnBundleCodec bounds actual inflated entry size', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage();
    final bytes = _rawBundle(
      package,
      extraFiles: [
        ArchiveFile('assets/bomb.txt', 4096, List<int>.filled(4096, 0)),
      ],
    );
    final understated = _setCentralUncompressedSize(
      bytes,
      'assets/bomb.txt',
      16,
    );

    expect(
      () => codec.decode(understated),
      _throwsBundleContaining('expands beyond its declared size'),
    );
  });

  test('LearnBundleCodec repeated exports are byte-identical', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage();

    final first = codec.encode(package);
    final second = codec.encode(package);
    final archive = ZipDecoder().decodeBytes(first);

    expect(second, orderedEquals(first));
    expect(
      archive.files.map((file) => file.lastModDateTime),
      everyElement(DateTime.utc(1980)),
    );
  });

  test('LearnBundleCodec exports and imports sample status', () {
    const codec = LearnBundleCodec();
    final package = buildSampleFractionsPackage().copyWith(
      manifest: buildSampleFractionsPackage().manifest.copyWith(
        status: LearnPackageStatus.sample,
      ),
    );

    final decoded = codec.decode(codec.encode(package));

    expect(decoded.manifest.status, LearnPackageStatus.sample);
  });
}

Matcher _throwsBundleContaining(String message) {
  return throwsA(
    isA<LearnBundleException>().having(
      (error) => error.message,
      'message',
      contains(message),
    ),
  );
}

List<int> _rawBundle(
  LearnPackage package, {
  String? manifestSource,
  String? courseSource,
  List<ArchiveFile> extraFiles = const [],
  bool duplicateManifest = false,
}) {
  const codec = LearnCodec();
  final manifestJson = manifestSource ?? codec.encodeManifest(package.manifest);
  final archive = Archive()
    ..addFile(ArchiveFile.string('manifest.json', manifestJson));
  if (duplicateManifest) {
    archive.addFile(ArchiveFile.string('xanifest.json', manifestJson));
  }
  archive
    ..addFile(
      ArchiveFile.string(
        'course.json',
        courseSource ?? codec.encodeCourse(package.course),
      ),
    )
    ..addFile(ArchiveFile('assets/', 0, const <int>[])..isFile = false);
  for (final asset in package.manifest.assets) {
    final bytes = package.assetBytes[asset.path];
    if (bytes != null) {
      archive.addFile(ArchiveFile(asset.path, bytes.length, bytes));
    }
  }
  for (final file in extraFiles) {
    archive.addFile(file);
  }
  final encoded = ZipEncoder().encode(archive, modified: DateTime.utc(1980))!;
  return duplicateManifest
      ? _replaceBytes(encoded, 'xanifest.json', 'manifest.json')
      : encoded;
}

List<int> _replaceBytes(List<int> source, String from, String to) {
  final fromBytes = utf8.encode(from);
  final toBytes = utf8.encode(to);
  if (fromBytes.length != toBytes.length) {
    throw ArgumentError('Replacement names must have equal byte lengths.');
  }

  final bytes = Uint8List.fromList(source);
  var replacements = 0;
  for (var offset = 0; offset <= bytes.length - fromBytes.length; offset++) {
    var matches = true;
    for (var index = 0; index < fromBytes.length; index++) {
      if (bytes[offset + index] != fromBytes[index]) {
        matches = false;
        break;
      }
    }
    if (!matches) continue;
    bytes.setRange(offset, offset + toBytes.length, toBytes);
    replacements++;
    offset += toBytes.length - 1;
  }
  if (replacements != 2) {
    throw StateError(
      'Expected two ZIP filename replacements, got $replacements.',
    );
  }
  return bytes;
}

List<int> _setCentralUncompressedSize(
  List<int> source,
  String entryName,
  int size,
) {
  final bytes = Uint8List.fromList(source);
  final view = ByteData.sublistView(bytes);
  for (var offset = 0; offset <= bytes.length - 46; offset++) {
    if (view.getUint32(offset, Endian.little) != 0x02014b50) continue;
    final nameLength = view.getUint16(offset + 28, Endian.little);
    final extraLength = view.getUint16(offset + 30, Endian.little);
    final commentLength = view.getUint16(offset + 32, Endian.little);
    final entryLength = 46 + nameLength + extraLength + commentLength;
    if (offset + entryLength > bytes.length) break;
    final name = utf8.decode(
      Uint8List.sublistView(bytes, offset + 46, offset + 46 + nameLength),
    );
    if (name == entryName) {
      view.setUint32(offset + 24, size, Endian.little);
      return bytes;
    }
    offset += entryLength - 1;
  }
  throw StateError('Could not find central directory entry: $entryName');
}
