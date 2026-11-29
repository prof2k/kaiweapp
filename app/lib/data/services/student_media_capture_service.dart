import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

enum StudentMediaKind { audio, image }

class StudentMediaCapture {
  const StudentMediaCapture({
    required this.kind,
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  final StudentMediaKind kind;
  final String name;
  final String mimeType;
  final Uint8List bytes;
}

class StudentMediaAvailability {
  const StudentMediaAvailability.available() : available = true, message = null;

  const StudentMediaAvailability.unavailable(this.message) : available = false;

  final bool available;
  final String? message;
}

class StudentMediaCaptureException implements Exception {
  const StudentMediaCaptureException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class StudentMediaCaptureService {
  Future<StudentMediaAvailability> audioAvailability();

  Future<StudentMediaAvailability> imageAvailability();

  Future<void> startAudioRecording();

  Future<StudentMediaCapture> stopAudioRecording();

  Future<void> cancelAudioRecording();

  Future<StudentMediaCapture?> selectImage();

  Future<void> dispose();
}

abstract interface class StudentAudioRecorder {
  Future<bool> isPcmStreamSupported();

  Future<bool> hasPermission();

  Future<Stream<Uint8List>> startPcmStream();

  Future<void> stop();

  Future<void> cancel();

  Future<void> dispose();
}

abstract interface class StudentImageSelector {
  Future<StudentSelectedImage?> selectImage();
}

class StudentSelectedImage {
  const StudentSelectedImage({
    required this.name,
    required this.size,
    required this.readBytes,
  });

  final String name;
  final int size;
  final Future<Uint8List> Function() readBytes;
}

class PluginStudentMediaCaptureService implements StudentMediaCaptureService {
  PluginStudentMediaCaptureService({
    StudentAudioRecorder? audioRecorder,
    StudentImageSelector? imageSelector,
    DateTime Function()? now,
    int maxAudioBytes = _defaultMaxAudioBytes,
  }) : _audioRecorder = audioRecorder,
       _imageSelector = imageSelector ?? const FilePickerStudentImageSelector(),
       _now = now ?? DateTime.now,
       _maxAudioBytes = maxAudioBytes,
       assert(maxAudioBytes > 0);

  static const _sampleRate = 16000;
  static const _channelCount = 1;
  static const _bitsPerSample = 16;
  static const _maxImageBytes = 15 * 1024 * 1024;
  static const _maxAudioDurationSeconds = 120;
  static const _defaultMaxAudioBytes =
      _sampleRate *
      _channelCount *
      (_bitsPerSample ~/ 8) *
      _maxAudioDurationSeconds;

  StudentAudioRecorder? _audioRecorder;
  final StudentImageSelector _imageSelector;
  final DateTime Function() _now;
  final int _maxAudioBytes;
  BytesBuilder? _recordedPcm;
  StreamSubscription<Uint8List>? _recordingSubscription;
  Completer<void>? _recordingDone;
  Future<void>? _limitStopFuture;
  Object? _recordingError;
  bool _disposed = false;

  StudentAudioRecorder get _recorder =>
      _audioRecorder ??= RecordStudentAudioRecorder();

  @override
  Future<StudentMediaAvailability> audioAvailability() async {
    if (_disposed) {
      return const StudentMediaAvailability.unavailable(
        'Audio recording is no longer available on this screen.',
      );
    }
    try {
      if (await _recorder.isPcmStreamSupported()) {
        return const StudentMediaAvailability.available();
      }
      return const StudentMediaAvailability.unavailable(
        'Audio recording is not supported on this device. Use a device with a '
        'working microphone and PCM recording support.',
      );
    } catch (_) {
      return const StudentMediaAvailability.unavailable(
        'Kaiwe could not access an audio recorder on this platform. Check that '
        'a microphone is connected and available, then try again.',
      );
    }
  }

  @override
  Future<StudentMediaAvailability> imageAvailability() async {
    return const StudentMediaAvailability.available();
  }

  @override
  Future<void> startAudioRecording() async {
    if (_disposed) {
      throw const StudentMediaCaptureException(
        'Audio recording is no longer available on this screen.',
      );
    }
    if (_recordedPcm != null) {
      throw const StudentMediaCaptureException(
        'An audio answer is already recording. Stop or cancel it before '
        'starting another.',
      );
    }
    final availability = await audioAvailability();
    if (!availability.available) {
      throw StudentMediaCaptureException(availability.message!);
    }
    if (_disposed) {
      throw const StudentMediaCaptureException(
        'Audio recording is no longer available on this screen.',
      );
    }
    if (!await _recorder.hasPermission()) {
      throw const StudentMediaCaptureException(
        'Microphone permission is required. Allow microphone access in system '
        'settings, then try recording again.',
      );
    }
    if (_disposed) {
      throw const StudentMediaCaptureException(
        'Audio recording is no longer available on this screen.',
      );
    }

    try {
      final stream = await _recorder.startPcmStream();
      if (_disposed) {
        await _recorder.cancel();
        throw const StudentMediaCaptureException(
          'Audio recording is no longer available on this screen.',
        );
      }
      final done = Completer<void>();
      _recordedPcm = BytesBuilder(copy: false);
      _recordingDone = done;
      _limitStopFuture = null;
      _recordingError = null;
      _recordingSubscription = stream.listen(
        (bytes) {
          final recordedPcm = _recordedPcm;
          if (recordedPcm == null || _limitStopFuture != null) return;
          if (recordedPcm.length + bytes.length > _maxAudioBytes) {
            _recordingError = const _AudioRecordingLimitReached();
            _limitStopFuture = _stopRecorderAtLimit(done);
            return;
          }
          recordedPcm.add(bytes);
        },
        onError: (Object error, StackTrace stackTrace) {
          _recordingError = error;
          if (!done.isCompleted) done.complete();
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
        cancelOnError: true,
      );
    } on StudentMediaCaptureException {
      await _resetAudioSession();
      rethrow;
    } catch (error) {
      await _resetAudioSession();
      throw StudentMediaCaptureException(
        'Kaiwe could not start recording. Check that the microphone is not in '
        'use by another app, then try again. ($error)',
      );
    }
  }

  @override
  Future<StudentMediaCapture> stopAudioRecording() async {
    final recordedPcm = _recordedPcm;
    final recordingDone = _recordingDone;
    if (recordedPcm == null || recordingDone == null) {
      throw const StudentMediaCaptureException(
        'No audio answer is currently recording.',
      );
    }

    try {
      final limitStopFuture = _limitStopFuture;
      if (limitStopFuture == null) {
        await _recorder.stop();
      } else {
        await limitStopFuture;
      }
      await recordingDone.future;
      final recordingError = _recordingError;
      if (recordingError is _AudioRecordingLimitReached) {
        throw const StudentMediaCaptureException(
          'Audio answers can be up to 2 minutes. Record a shorter answer and '
          'try again.',
        );
      }
      if (recordingError != null) {
        throw StudentMediaCaptureException(
          'Audio recording stopped before Kaiwe could read it. Try again. '
          '($recordingError)',
        );
      }
      final pcmBytes = recordedPcm.takeBytes();
      if (pcmBytes.isEmpty) {
        throw const StudentMediaCaptureException(
          'No audio was captured. Check the selected microphone and try again.',
        );
      }
      return StudentMediaCapture(
        kind: StudentMediaKind.audio,
        name: 'student-answer-${_now().microsecondsSinceEpoch}.wav',
        mimeType: 'audio/wav',
        bytes: _wavFromPcm(pcmBytes),
      );
    } on StudentMediaCaptureException {
      rethrow;
    } catch (error) {
      throw StudentMediaCaptureException(
        'Kaiwe could not finish the audio recording. Try recording the answer '
        'again. ($error)',
      );
    } finally {
      await _resetAudioSession();
    }
  }

  @override
  Future<void> cancelAudioRecording() async {
    if (_recordedPcm == null) return;
    try {
      final limitStopFuture = _limitStopFuture;
      if (limitStopFuture == null) {
        await _recorder.cancel();
      } else {
        await limitStopFuture;
      }
    } finally {
      await _resetAudioSession();
    }
  }

  @override
  Future<StudentMediaCapture?> selectImage() async {
    final availability = await imageAvailability();
    if (!availability.available) {
      throw StudentMediaCaptureException(availability.message!);
    }
    try {
      final selected = await _imageSelector.selectImage();
      if (selected == null) return null;
      if (selected.size > _maxImageBytes) {
        throw const StudentMediaCaptureException(
          'That image is larger than 15 MB. Choose a smaller JPG, PNG, or WebP '
          'image and try again.',
        );
      }
      final mimeType = _imageMimeType(selected.name);
      final bytes = await selected.readBytes();
      if (bytes.isEmpty) {
        throw const StudentMediaCaptureException(
          'Kaiwe could not read any image data. Choose a different image and '
          'try again.',
        );
      }
      if (bytes.length > _maxImageBytes) {
        throw const StudentMediaCaptureException(
          'That image is larger than 15 MB. Choose a smaller JPG, PNG, or WebP '
          'image and try again.',
        );
      }
      return StudentMediaCapture(
        kind: StudentMediaKind.image,
        name: selected.name,
        mimeType: mimeType,
        bytes: bytes,
      );
    } on StudentMediaCaptureException {
      rethrow;
    } catch (error) {
      throw StudentMediaCaptureException(
        'Kaiwe could not open that image. Check that the file is available and '
        'try again. ($error)',
      );
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await cancelAudioRecording();
    await _audioRecorder?.dispose();
  }

  Future<void> _stopRecorderAtLimit(Completer<void> done) async {
    try {
      await _recorder.stop();
    } catch (error) {
      _recordingError = error;
    } finally {
      if (!done.isCompleted) done.complete();
    }
  }

  Future<void> _resetAudioSession() async {
    await _recordingSubscription?.cancel();
    _recordingSubscription = null;
    _recordedPcm = null;
    _recordingDone = null;
    _limitStopFuture = null;
    _recordingError = null;
  }

  Uint8List _wavFromPcm(Uint8List pcmBytes) {
    const headerLength = 44;
    final bytes = Uint8List(headerLength + pcmBytes.length);
    final header = ByteData.sublistView(bytes);
    void writeAscii(int offset, String value) {
      for (var index = 0; index < value.length; index++) {
        bytes[offset + index] = value.codeUnitAt(index);
      }
    }

    final byteRate = _sampleRate * _channelCount * _bitsPerSample ~/ 8;
    final blockAlign = _channelCount * _bitsPerSample ~/ 8;
    writeAscii(0, 'RIFF');
    header.setUint32(4, 36 + pcmBytes.length, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, _channelCount, Endian.little);
    header.setUint32(24, _sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, _bitsPerSample, Endian.little);
    writeAscii(36, 'data');
    header.setUint32(40, pcmBytes.length, Endian.little);
    bytes.setRange(headerLength, bytes.length, pcmBytes);
    return bytes;
  }

  String _imageMimeType(String name) {
    final extension = name.split('.').last.toLowerCase();
    return switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => throw const StudentMediaCaptureException(
        'Kaiwe can evaluate JPG, PNG, or WebP images. Choose one of those '
        'formats and try again.',
      ),
    };
  }
}

class _AudioRecordingLimitReached {
  const _AudioRecordingLimitReached();
}

class RecordStudentAudioRecorder implements StudentAudioRecorder {
  RecordStudentAudioRecorder({AudioRecorder? recorder})
    : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;

  @override
  Future<bool> isPcmStreamSupported() {
    return _recorder.isEncoderSupported(AudioEncoder.pcm16bits);
  }

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<Stream<Uint8List>> startPcmStream() {
    return _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: PluginStudentMediaCaptureService._sampleRate,
        numChannels: PluginStudentMediaCaptureService._channelCount,
      ),
    );
  }

  @override
  Future<void> stop() async {
    await _recorder.stop();
  }

  @override
  Future<void> cancel() => _recorder.cancel();

  @override
  Future<void> dispose() => _recorder.dispose();
}

class FilePickerStudentImageSelector implements StudentImageSelector {
  const FilePickerStudentImageSelector();

  @override
  Future<StudentSelectedImage?> selectImage() async {
    final result = await FilePicker.pickFiles(
      dialogTitle: 'Choose an image answer',
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
      withData: kIsWeb,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    return StudentSelectedImage(
      name: file.name,
      size: file.size,
      readBytes: file.xFile.readAsBytes,
    );
  }
}
