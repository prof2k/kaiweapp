import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

class ModelArtifactManifest {
  const ModelArtifactManifest({required this.byteLength, required this.sha256});

  final int byteLength;
  final String sha256;
}

// These values are the exact Git LFS pointer metadata behind the model URLs.
// A source artifact update must also update its pinned identity here.
const kaiweModelArtifactManifests = <String, ModelArtifactManifest>{
  'gemma-4-e2b': ModelArtifactManifest(
    byteLength: 2588147712,
    sha256: '181938105e0eefd105961417e8da75903eacda102c4fce9ce90f50b97139a63c',
  ),
  'gemma-4-e4b': ModelArtifactManifest(
    byteLength: 3659530240,
    sha256: '0b2a8980ce155fd97673d8e820b4d29d9c7d99b8fa6806f425d969b145bd52e0',
  ),
};

class ModelArtifactValidation {
  const ModelArtifactValidation({
    required this.byteLength,
    required this.sha256,
  });

  final int byteLength;
  final String sha256;
}

class ModelArtifactIntegrityException implements Exception {
  const ModelArtifactIntegrityException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ModelArtifactIntegrityService {
  const ModelArtifactIntegrityService({
    this.manifests = kaiweModelArtifactManifests,
  });

  final Map<String, ModelArtifactManifest> manifests;

  ModelArtifactManifest? manifestFor(String modelId) => manifests[modelId];

  ModelArtifactVerifier createVerifier({
    required String modelId,
    int? sourceContentLength,
    int? fallbackExpectedLength,
  }) {
    final manifest = manifestFor(modelId);
    final normalizedSourceLength =
        sourceContentLength != null && sourceContentLength > 0
        ? sourceContentLength
        : null;
    if (manifest != null &&
        normalizedSourceLength != null &&
        normalizedSourceLength != manifest.byteLength) {
      throw ModelArtifactIntegrityException(
        'Model integrity check failed: the source reported '
        '$normalizedSourceLength bytes, expected ${manifest.byteLength}.',
      );
    }

    final normalizedFallbackLength =
        fallbackExpectedLength != null && fallbackExpectedLength > 0
        ? fallbackExpectedLength
        : null;
    final expectedLength =
        manifest?.byteLength ??
        normalizedSourceLength ??
        normalizedFallbackLength;
    if (expectedLength == null && manifest?.sha256 == null) {
      throw const ModelArtifactIntegrityException(
        'Model integrity check failed: no exact length or hash metadata was '
        'available.',
      );
    }

    return ModelArtifactVerifier(
      expectedLength: expectedLength,
      expectedSha256: manifest?.sha256,
    );
  }

  Future<ModelArtifactValidation> validateFile({
    required String modelId,
    required File file,
    int? fallbackExpectedLength,
  }) async {
    final manifest = manifestFor(modelId);
    final expectedLength =
        manifest?.byteLength ??
        (fallbackExpectedLength != null && fallbackExpectedLength > 0
            ? fallbackExpectedLength
            : null);
    if (expectedLength == null) {
      throw const ModelArtifactIntegrityException(
        'Model integrity check failed: no exact length or hash metadata was '
        'available.',
      );
    }
    final actualLength = await file.length();
    if (actualLength != expectedLength) {
      throw ModelArtifactIntegrityException(
        'Model integrity check failed: found $actualLength bytes, expected '
        '$expectedLength.',
      );
    }
    final verifier = createVerifier(
      modelId: modelId,
      fallbackExpectedLength: fallbackExpectedLength,
    );
    await for (final chunk in file.openRead()) {
      verifier.add(chunk);
    }
    return verifier.complete();
  }
}

class ModelArtifactVerifier {
  ModelArtifactVerifier({
    required this.expectedLength,
    required this.expectedSha256,
  }) : _digestSink = _DigestSink() {
    _hashSink = sha256.startChunkedConversion(_digestSink);
  }

  final int? expectedLength;
  final String? expectedSha256;
  final _DigestSink _digestSink;
  late final ByteConversionSink _hashSink;
  int _receivedBytes = 0;
  bool _completed = false;

  int get receivedBytes => _receivedBytes;

  void add(List<int> bytes) {
    if (_completed) {
      throw StateError('Cannot add bytes after integrity verification.');
    }
    _receivedBytes += bytes.length;
    _hashSink.add(bytes);
  }

  ModelArtifactValidation complete() {
    if (_completed) {
      throw StateError('Integrity verification has already completed.');
    }
    _completed = true;
    _hashSink.close();

    final expectedBytes = expectedLength;
    if (expectedBytes != null && _receivedBytes != expectedBytes) {
      throw ModelArtifactIntegrityException(
        'Model integrity check failed: received $_receivedBytes bytes, '
        'expected $expectedBytes.',
      );
    }

    final digest = _digestSink.digest;
    if (digest == null) {
      throw const ModelArtifactIntegrityException(
        'Model integrity check failed: SHA-256 could not be calculated.',
      );
    }
    final actualSha256 = digest.toString();
    final expectedHash = expectedSha256?.toLowerCase();
    if (expectedHash != null && actualSha256 != expectedHash) {
      throw const ModelArtifactIntegrityException(
        'Model integrity check failed: SHA-256 did not match the trusted '
        'artifact.',
      );
    }

    return ModelArtifactValidation(
      byteLength: _receivedBytes,
      sha256: actualSha256,
    );
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) {
    digest = data;
  }

  @override
  void close() {}
}
