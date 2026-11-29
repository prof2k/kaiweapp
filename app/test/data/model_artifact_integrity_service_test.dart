import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/data/services/model_artifact_integrity_service.dart';

void main() {
  const modelId = 'test-model';
  const expectedHash =
      '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81';
  const service = ModelArtifactIntegrityService(
    manifests: {
      modelId: ModelArtifactManifest(byteLength: 3, sha256: expectedHash),
    },
  );

  test('pinned Kaiwe manifests use exact source artifact metadata', () {
    expect(
      kaiweModelArtifactManifests['gemma-4-e2b'],
      isA<ModelArtifactManifest>()
          .having((value) => value.byteLength, 'byteLength', 2588147712)
          .having(
            (value) => value.sha256,
            'sha256',
            '181938105e0eefd105961417e8da75903eacda102c4fce9ce90f50b97139a63c',
          ),
    );
    expect(
      kaiweModelArtifactManifests['gemma-4-e4b'],
      isA<ModelArtifactManifest>()
          .having((value) => value.byteLength, 'byteLength', 3659530240)
          .having(
            (value) => value.sha256,
            'sha256',
            '0b2a8980ce155fd97673d8e820b4d29d9c7d99b8fa6806f425d969b145bd52e0',
          ),
    );
  });

  test('streaming verifier accepts matching length and SHA-256', () {
    final verifier = service.createVerifier(
      modelId: modelId,
      sourceContentLength: 3,
    );

    verifier
      ..add([1])
      ..add([2, 3]);
    final validation = verifier.complete();

    expect(validation.byteLength, 3);
    expect(validation.sha256, expectedHash);
  });

  test('source length mismatch is rejected before download', () {
    expect(
      () => service.createVerifier(modelId: modelId, sourceContentLength: 2),
      throwsA(
        isA<ModelArtifactIntegrityException>().having(
          (error) => error.message,
          'message',
          contains('source reported 2 bytes'),
        ),
      ),
    );
  });

  test('partial local file is rejected before hashing', () async {
    final directory = await Directory.systemTemp.createTemp(
      'kaiwe-integrity-partial-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/model.litertlm');
    await file.writeAsBytes([1, 2]);

    await expectLater(
      service.validateFile(modelId: modelId, file: file),
      throwsA(
        isA<ModelArtifactIntegrityException>().having(
          (error) => error.message,
          'message',
          contains('found 2 bytes, expected 3'),
        ),
      ),
    );
  });

  test('same-length local file with wrong hash is rejected', () async {
    final directory = await Directory.systemTemp.createTemp(
      'kaiwe-integrity-hash-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/model.litertlm');
    await file.writeAsBytes([1, 2, 4]);

    await expectLater(
      service.validateFile(modelId: modelId, file: file),
      throwsA(
        isA<ModelArtifactIntegrityException>().having(
          (error) => error.message,
          'message',
          contains('SHA-256 did not match'),
        ),
      ),
    );
  });
}
