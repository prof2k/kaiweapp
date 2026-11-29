import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/data/services/student_media_capture_service.dart';

void main() {
  test('records PCM input as a real WAV audio attachment', () async {
    final recorder = _FakeAudioRecorder();
    final service = PluginStudentMediaCaptureService(
      audioRecorder: recorder,
      imageSelector: const _FakeImageSelector(null),
      now: () => DateTime.fromMicrosecondsSinceEpoch(42),
    );

    await service.startAudioRecording();
    recorder.add(const [1, 2, 3, 4]);
    final capture = await service.stopAudioRecording();

    expect(capture.kind, StudentMediaKind.audio);
    expect(capture.name, 'student-answer-42.wav');
    expect(capture.mimeType, 'audio/wav');
    expect(ascii.decode(capture.bytes.sublist(0, 4)), 'RIFF');
    expect(ascii.decode(capture.bytes.sublist(8, 12)), 'WAVE');
    expect(ascii.decode(capture.bytes.sublist(36, 40)), 'data');
    expect(capture.bytes.sublist(44), [1, 2, 3, 4]);
    expect(recorder.stopCalls, 1);
  });

  test('returns selected image bytes and preserves cancellation', () async {
    final image = StudentSelectedImage(
      name: 'work.png',
      size: 4,
      readBytes: () async => Uint8List.fromList(const [9, 8, 7, 6]),
    );
    final successService = PluginStudentMediaCaptureService(
      audioRecorder: _FakeAudioRecorder(),
      imageSelector: _FakeImageSelector(image),
    );

    final capture = await successService.selectImage();

    expect(capture?.kind, StudentMediaKind.image);
    expect(capture?.mimeType, 'image/png');
    expect(capture?.bytes, [9, 8, 7, 6]);

    final canceledService = PluginStudentMediaCaptureService(
      audioRecorder: _FakeAudioRecorder(),
      imageSelector: const _FakeImageSelector(null),
    );
    expect(await canceledService.selectImage(), isNull);
  });

  test('reports unavailable audio without requesting permission', () async {
    final recorder = _FakeAudioRecorder(supported: false);
    final service = PluginStudentMediaCaptureService(
      audioRecorder: recorder,
      imageSelector: const _FakeImageSelector(null),
    );

    final availability = await service.audioAvailability();

    expect(availability.available, isFalse);
    expect(availability.message, contains('not supported'));
    await expectLater(
      service.startAudioRecording(),
      throwsA(
        isA<StudentMediaCaptureException>().having(
          (error) => error.message,
          'message',
          contains('not supported'),
        ),
      ),
    );
    expect(recorder.permissionCalls, 0);
  });

  test('reports denied microphone permission with a settings action', () async {
    final service = PluginStudentMediaCaptureService(
      audioRecorder: _FakeAudioRecorder(permission: false),
      imageSelector: const _FakeImageSelector(null),
    );

    await expectLater(
      service.startAudioRecording(),
      throwsA(
        isA<StudentMediaCaptureException>().having(
          (error) => error.message,
          'message',
          allOf(contains('permission'), contains('system settings')),
        ),
      ),
    );
  });

  test('stops recording when the PCM size limit is exceeded', () async {
    final recorder = _FakeAudioRecorder();
    final service = PluginStudentMediaCaptureService(
      audioRecorder: recorder,
      imageSelector: const _FakeImageSelector(null),
      maxAudioBytes: 4,
    );

    await service.startAudioRecording();
    recorder.add(const [1, 2, 3, 4, 5]);
    await Future<void>.delayed(Duration.zero);

    await expectLater(
      service.stopAudioRecording(),
      throwsA(
        isA<StudentMediaCaptureException>().having(
          (error) => error.message,
          'message',
          contains('up to 2 minutes'),
        ),
      ),
    );
    expect(recorder.stopCalls, 1);
  });

  test(
    'dispose cancels an active recording and releases the recorder',
    () async {
      final recorder = _FakeAudioRecorder();
      final service = PluginStudentMediaCaptureService(
        audioRecorder: recorder,
        imageSelector: const _FakeImageSelector(null),
      );

      await service.startAudioRecording();
      await service.dispose();
      await service.dispose();

      expect(recorder.cancelCalls, 1);
      expect(recorder.disposeCalls, 1);
    },
  );
}

class _FakeAudioRecorder implements StudentAudioRecorder {
  _FakeAudioRecorder({this.supported = true, this.permission = true});

  final bool supported;
  final bool permission;
  final StreamController<Uint8List> _controller = StreamController<Uint8List>();
  int permissionCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  int disposeCalls = 0;

  void add(List<int> bytes) => _controller.add(Uint8List.fromList(bytes));

  @override
  Future<bool> isPcmStreamSupported() async => supported;

  @override
  Future<bool> hasPermission() async {
    permissionCalls++;
    return permission;
  }

  @override
  Future<Stream<Uint8List>> startPcmStream() async => _controller.stream;

  @override
  Future<void> stop() async {
    stopCalls++;
    await _controller.close();
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    if (!_controller.isClosed) await _controller.close();
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
    if (!_controller.isClosed) await _controller.close();
  }
}

class _FakeImageSelector implements StudentImageSelector {
  const _FakeImageSelector(this.image);

  final StudentSelectedImage? image;

  @override
  Future<StudentSelectedImage?> selectImage() async => image;
}
