import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../models/learn_package.dart';
import 'learn_codec.dart';
import 'learn_document.dart';
import 'learn_validator.dart';

class LearnBundleException implements Exception {
  const LearnBundleException(this.message);

  final String message;

  @override
  String toString() => 'LearnBundleException: $message';
}

class LearnBundleCodec {
  const LearnBundleCodec({
    this.codec = const LearnCodec(),
    this.maxCompressedBytes = defaultMaxCompressedBytes,
    this.maxUncompressedBytes = defaultMaxUncompressedBytes,
    this.maxArchiveEntries = defaultMaxArchiveEntries,
  }) : assert(maxCompressedBytes > 0),
       assert(maxUncompressedBytes > 0),
       assert(maxArchiveEntries > 0);

  static const defaultMaxCompressedBytes = 32 * 1024 * 1024;
  static const defaultMaxUncompressedBytes = 64 * 1024 * 1024;
  static const defaultMaxArchiveEntries = 1024;
  static final _fixedArchiveModified = DateTime.utc(1980);

  final LearnCodec codec;
  final int maxCompressedBytes;
  final int maxUncompressedBytes;
  final int maxArchiveEntries;

  List<int> encode(
    LearnPackage package, {
    LearnValidationLevel level = LearnValidationLevel.export,
  }) {
    final normalized = LearnDocument.fromPackage(
      package,
      idRandom: Random(_normalizationSeed(package)),
    ).toLearnPackage();
    final validation = const LearnValidator().validate(
      normalized,
      level: level,
    );
    _throwIfInvalid(validation);
    final seenAssetPaths = <String>{};
    for (final asset in normalized.manifest.assets) {
      if (!LearnValidator.isSafeAssetPath(asset.path)) {
        throw LearnBundleException(
          'Asset path is unsafe or outside assets/: ${asset.path}',
        );
      }
      if (!seenAssetPaths.add(asset.path)) {
        throw LearnBundleException('Duplicate asset path: ${asset.path}.');
      }
    }
    final archiveEntryCount = normalized.manifest.assets.length + 3;
    if (archiveEntryCount > maxArchiveEntries) {
      throw LearnBundleException(
        'Archive contains more than $maxArchiveEntries entries.',
      );
    }

    final manifestBytes = utf8.encode(
      codec.encodeManifest(normalized.manifest),
    );
    final courseBytes = utf8.encode(codec.encodeCourse(normalized.course));
    var uncompressedBytes = manifestBytes.length + courseBytes.length;
    _checkUncompressedSize(uncompressedBytes);

    final archive = Archive()
      ..addFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
      )
      ..addFile(ArchiveFile('course.json', courseBytes.length, courseBytes))
      ..addFile(ArchiveFile('assets/', 0, const <int>[])..isFile = false);

    for (final asset in normalized.manifest.assets) {
      final bytes = normalized.assetBytes[asset.path];
      if (bytes == null) {
        throw LearnBundleException(
          'Declared asset is missing bytes: ${asset.path}',
        );
      }
      uncompressedBytes += bytes.length;
      _checkUncompressedSize(uncompressedBytes);
      archive.addFile(ArchiveFile(asset.path, bytes.length, bytes));
    }

    final encoded = ZipEncoder().encode(
      archive,
      modified: _fixedArchiveModified,
    );
    if (encoded == null || encoded.isEmpty) {
      throw const LearnBundleException('Could not encode .learn bundle.');
    }
    if (encoded.length > maxCompressedBytes) {
      throw LearnBundleException(
        'Compressed .learn bundle exceeds the $maxCompressedBytes byte limit.',
      );
    }
    return encoded;
  }

  LearnPackage decode(
    List<int> bytes, {
    LearnValidationLevel level = LearnValidationLevel.export,
  }) {
    try {
      return _decode(bytes, level);
    } on LearnBundleException {
      rethrow;
    } catch (_) {
      throw const LearnBundleException('Invalid or malformed .learn bundle.');
    }
  }

  LearnPackage _decode(List<int> bytes, LearnValidationLevel level) {
    if (bytes.isEmpty) {
      throw const LearnBundleException('The .learn bundle is empty.');
    }
    if (bytes.length > maxCompressedBytes) {
      throw LearnBundleException(
        'Compressed .learn bundle exceeds the $maxCompressedBytes byte limit.',
      );
    }

    final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    final metadata = _readArchiveMetadata(data);
    final directory = ZipDirectory.read(InputStream(data));
    if (directory.fileHeaders.length != metadata.length) {
      throw const LearnBundleException(
        'Archive entry count does not match its central directory.',
      );
    }

    final entries = <String, _DecodedArchiveEntry>{};
    for (var index = 0; index < metadata.length; index++) {
      final entry = metadata[index];
      final header = directory.fileHeaders[index];
      if (header.filename != entry.name ||
          header.compressedSize != entry.compressedSize ||
          header.uncompressedSize != entry.uncompressedSize ||
          header.crc32 != entry.crc32) {
        throw const LearnBundleException(
          'Archive metadata changed while reading the bundle.',
        );
      }

      entries[entry.name] = _decodeArchiveEntry(entry, header);
    }

    final manifest = codec.decodeManifest(
      _decodeUtf8(_requiredFile(entries, 'manifest.json')),
    );
    final course = codec.decodeCourse(
      _decodeUtf8(_requiredFile(entries, 'course.json')),
    );
    final assetBytes = <String, List<int>>{};
    for (final asset in manifest.assets) {
      if (!LearnValidator.isSafeAssetPath(asset.path)) {
        throw LearnBundleException(
          'Asset path is unsafe or outside assets/: ${asset.path}',
        );
      }
      assetBytes[asset.path] = _requiredFile(entries, asset.path);
    }

    final imported = LearnPackage(
      manifest: manifest,
      course: course,
      assetBytes: assetBytes,
    );
    _throwIfInvalid(const LearnValidator().validate(imported, level: level));

    return LearnDocument.fromPackage(imported).toLearnPackage();
  }

  List<_ArchiveEntryMetadata> _readArchiveMetadata(Uint8List data) {
    final view = ByteData.sublistView(data);
    final eocdOffset = _findEndOfCentralDirectory(view);
    final diskNumber = view.getUint16(eocdOffset + 4, Endian.little);
    final centralDirectoryDisk = view.getUint16(eocdOffset + 6, Endian.little);
    final entriesOnDisk = view.getUint16(eocdOffset + 8, Endian.little);
    final entryCount = view.getUint16(eocdOffset + 10, Endian.little);
    final centralDirectorySize = view.getUint32(eocdOffset + 12, Endian.little);
    final centralDirectoryOffset = view.getUint32(
      eocdOffset + 16,
      Endian.little,
    );

    if (diskNumber != 0 ||
        centralDirectoryDisk != 0 ||
        entriesOnDisk != entryCount) {
      throw const LearnBundleException(
        'Multi-disk .learn archives are not supported.',
      );
    }
    if (entryCount == 0xffff ||
        centralDirectorySize == 0xffffffff ||
        centralDirectoryOffset == 0xffffffff) {
      throw const LearnBundleException(
        'ZIP64 .learn archives are not supported.',
      );
    }
    if (entryCount > maxArchiveEntries) {
      throw LearnBundleException(
        'Archive contains more than $maxArchiveEntries entries.',
      );
    }

    final centralDirectoryEnd = centralDirectoryOffset + centralDirectorySize;
    if (centralDirectoryOffset > eocdOffset ||
        centralDirectoryEnd != eocdOffset) {
      throw const LearnBundleException('Invalid ZIP central directory.');
    }

    final entries = <_ArchiveEntryMetadata>[];
    final seenNames = <String>{};
    var cursor = centralDirectoryOffset;
    var uncompressedBytes = 0;
    for (var index = 0; index < entryCount; index++) {
      _requireRange(cursor, 46, centralDirectoryEnd);
      if (view.getUint32(cursor, Endian.little) != 0x02014b50) {
        throw const LearnBundleException(
          'Invalid ZIP central directory entry.',
        );
      }

      final versionMadeBy = view.getUint16(cursor + 4, Endian.little);
      final flags = view.getUint16(cursor + 8, Endian.little);
      final compressionMethod = view.getUint16(cursor + 10, Endian.little);
      final crc32 = view.getUint32(cursor + 16, Endian.little);
      final compressedSize = view.getUint32(cursor + 20, Endian.little);
      final uncompressedSize = view.getUint32(cursor + 24, Endian.little);
      final nameLength = view.getUint16(cursor + 28, Endian.little);
      final extraLength = view.getUint16(cursor + 30, Endian.little);
      final commentLength = view.getUint16(cursor + 32, Endian.little);
      final diskStart = view.getUint16(cursor + 34, Endian.little);
      final externalAttributes = view.getUint32(cursor + 38, Endian.little);
      final localHeaderOffset = view.getUint32(cursor + 42, Endian.little);
      final entryLength = 46 + nameLength + extraLength + commentLength;
      _requireRange(cursor, entryLength, centralDirectoryEnd);

      if (compressedSize == 0xffffffff ||
          uncompressedSize == 0xffffffff ||
          localHeaderOffset == 0xffffffff ||
          diskStart == 0xffff) {
        throw const LearnBundleException(
          'ZIP64 .learn entries are not supported.',
        );
      }
      if (diskStart != 0) {
        throw const LearnBundleException(
          'Multi-disk .learn entries are not supported.',
        );
      }
      if (flags & 0x1 != 0) {
        throw const LearnBundleException(
          'Encrypted .learn entries are not supported.',
        );
      }
      if (compressionMethod != ZipFile.zipCompressionStore &&
          compressionMethod != ZipFile.zipCompressionDeflate) {
        throw LearnBundleException(
          'Unsupported ZIP compression method: $compressionMethod.',
        );
      }

      final name = utf8.decode(
        Uint8List.sublistView(data, cursor + 46, cursor + 46 + nameLength),
      );
      if (!LearnValidator.isSafeRelativeBundlePath(
        name,
        allowDirectory: true,
      )) {
        throw LearnBundleException('Unsafe archive path: $name');
      }
      if (!seenNames.add(name)) {
        throw LearnBundleException('Duplicate archive entry: $name');
      }

      final hostSystem = versionMadeBy >> 8;
      final fileType = (externalAttributes >> 16) & 0xf000;
      if (hostSystem == 3 && fileType == 0xa000) {
        throw LearnBundleException('Symbolic links are not allowed: $name');
      }
      final isDirectory =
          name.endsWith('/') || (hostSystem == 3 && fileType == 0x4000);
      if (isDirectory && (compressedSize != 0 || uncompressedSize != 0)) {
        throw LearnBundleException(
          'Archive directory contains file data: $name',
        );
      }

      _validateLocalEntry(
        view,
        data,
        name: name,
        flags: flags,
        compressionMethod: compressionMethod,
        compressedSize: compressedSize,
        localHeaderOffset: localHeaderOffset,
        centralDirectoryOffset: centralDirectoryOffset,
      );

      uncompressedBytes += uncompressedSize;
      _checkUncompressedSize(uncompressedBytes);
      entries.add(
        _ArchiveEntryMetadata(
          name: name,
          compressionMethod: compressionMethod,
          compressedSize: compressedSize,
          uncompressedSize: uncompressedSize,
          crc32: crc32,
          isDirectory: isDirectory,
        ),
      );
      cursor += entryLength;
    }

    if (cursor != centralDirectoryEnd) {
      throw const LearnBundleException(
        'Archive entry count does not match its central directory.',
      );
    }
    return entries;
  }

  int _findEndOfCentralDirectory(ByteData data) {
    const minimumSize = 22;
    const maximumCommentSize = 0xffff;
    if (data.lengthInBytes < minimumSize) {
      throw const LearnBundleException('Invalid or truncated ZIP archive.');
    }

    final earliestOffset = data.lengthInBytes > minimumSize + maximumCommentSize
        ? data.lengthInBytes - minimumSize - maximumCommentSize
        : 0;
    for (
      var offset = data.lengthInBytes - minimumSize;
      offset >= earliestOffset;
      offset--
    ) {
      if (data.getUint32(offset, Endian.little) != 0x06054b50) continue;
      final commentLength = data.getUint16(offset + 20, Endian.little);
      if (offset + minimumSize + commentLength == data.lengthInBytes) {
        return offset;
      }
    }
    throw const LearnBundleException(
      'Could not find the ZIP central directory.',
    );
  }

  void _validateLocalEntry(
    ByteData view,
    Uint8List data, {
    required String name,
    required int flags,
    required int compressionMethod,
    required int compressedSize,
    required int localHeaderOffset,
    required int centralDirectoryOffset,
  }) {
    _requireRange(localHeaderOffset, 30, centralDirectoryOffset);
    if (view.getUint32(localHeaderOffset, Endian.little) != 0x04034b50) {
      throw LearnBundleException('Invalid local ZIP header for $name.');
    }

    final localFlags = view.getUint16(localHeaderOffset + 6, Endian.little);
    final localCompressionMethod = view.getUint16(
      localHeaderOffset + 8,
      Endian.little,
    );
    final localNameLength = view.getUint16(
      localHeaderOffset + 26,
      Endian.little,
    );
    final localExtraLength = view.getUint16(
      localHeaderOffset + 28,
      Endian.little,
    );
    final dataOffset =
        localHeaderOffset + 30 + localNameLength + localExtraLength;
    _requireRange(
      localHeaderOffset,
      30 + localNameLength + localExtraLength + compressedSize,
      centralDirectoryOffset,
    );

    final localName = utf8.decode(
      Uint8List.sublistView(
        data,
        localHeaderOffset + 30,
        localHeaderOffset + 30 + localNameLength,
      ),
    );
    if (localName != name ||
        localFlags != flags ||
        localCompressionMethod != compressionMethod ||
        dataOffset + compressedSize > centralDirectoryOffset) {
      throw LearnBundleException('Conflicting local ZIP header for $name.');
    }
  }

  _DecodedArchiveEntry _decodeArchiveEntry(
    _ArchiveEntryMetadata metadata,
    ZipFileHeader header,
  ) {
    final file = header.file;
    final rawContent = file?.rawContent;
    if (file == null ||
        rawContent == null ||
        file.compressionMethod != metadata.compressionMethod ||
        file.compressedSize != metadata.compressedSize ||
        file.uncompressedSize != metadata.uncompressedSize ||
        file.crc32 != metadata.crc32 ||
        rawContent.length != metadata.compressedSize) {
      throw LearnBundleException(
        'Invalid compressed data for ${metadata.name}.',
      );
    }

    final List<int> content;
    if (metadata.compressionMethod == ZipFile.zipCompressionStore) {
      content = Uint8List.fromList(rawContent.toUint8List());
    } else {
      final output = _BoundedOutputStream(metadata.uncompressedSize);
      Inflate.stream(rawContent, output);
      content = output.getBytes();
    }

    if (content.length != metadata.uncompressedSize) {
      throw LearnBundleException(
        'Archive entry size does not match for ${metadata.name}.',
      );
    }
    if (getCrc32(content) != metadata.crc32) {
      throw LearnBundleException(
        'Archive entry checksum failed for ${metadata.name}.',
      );
    }
    return _DecodedArchiveEntry(bytes: content, isFile: !metadata.isDirectory);
  }

  List<int> _requiredFile(
    Map<String, _DecodedArchiveEntry> entries,
    String name,
  ) {
    final entry = entries[name];
    if (entry == null || !entry.isFile) {
      throw LearnBundleException('Missing required bundle file: $name');
    }
    return entry.bytes;
  }

  String _decodeUtf8(List<int> bytes) {
    return utf8.decode(bytes, allowMalformed: false);
  }

  void _checkUncompressedSize(int byteCount) {
    if (byteCount > maxUncompressedBytes) {
      throw LearnBundleException(
        'Uncompressed .learn bundle exceeds the '
        '$maxUncompressedBytes byte limit.',
      );
    }
  }

  void _throwIfInvalid(LearnValidationResult validation) {
    if (validation.isValid) return;
    throw LearnBundleException(
      validation.issues.map((issue) => issue.message).join(' '),
    );
  }

  int _normalizationSeed(LearnPackage package) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(codec.encodeCourse(package.course))) {
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }

  void _requireRange(int offset, int length, int upperBound) {
    if (offset < 0 || length < 0 || offset > upperBound - length) {
      throw const LearnBundleException('Invalid or truncated ZIP archive.');
    }
  }
}

class _ArchiveEntryMetadata {
  const _ArchiveEntryMetadata({
    required this.name,
    required this.compressionMethod,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.crc32,
    required this.isDirectory,
  });

  final String name;
  final int compressionMethod;
  final int compressedSize;
  final int uncompressedSize;
  final int crc32;
  final bool isDirectory;
}

class _DecodedArchiveEntry {
  const _DecodedArchiveEntry({required this.bytes, required this.isFile});

  final List<int> bytes;
  final bool isFile;
}

class _BoundedOutputStream extends OutputStream {
  _BoundedOutputStream(this.maxLength) : super(size: maxLength);

  final int maxLength;

  @override
  void writeByte(int value) {
    _checkWrite(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, [int? len]) {
    final byteCount = len ?? bytes.length;
    if (byteCount > bytes.length) {
      throw const LearnBundleException('Invalid compressed ZIP data.');
    }
    _checkWrite(byteCount);
    super.writeBytes(bytes, byteCount);
  }

  @override
  void writeInputStream(InputStreamBase stream) {
    _checkWrite(stream.length);
    super.writeInputStream(stream);
  }

  void _checkWrite(int byteCount) {
    if (byteCount < 0 || length > maxLength - byteCount) {
      throw const LearnBundleException(
        'Archive entry expands beyond its declared size.',
      );
    }
  }
}
