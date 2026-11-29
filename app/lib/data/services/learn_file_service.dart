import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../../domain/models/learn_package.dart';
import '../../domain/services/learn_bundle_codec.dart';
import '../../domain/services/learn_document.dart';
import 'course_pdf_export_service.dart';

class LearnFileService {
  const LearnFileService({
    this.codec = const LearnBundleCodec(),
    this.pdfExporter = const CoursePdfExportService(),
  });

  final LearnBundleCodec codec;
  final CoursePdfExportService pdfExporter;

  Future<String?> exportPackage(LearnPackage package) async {
    final normalized = LearnDocument.fromPackage(package).toLearnPackage();
    final bytes = Uint8List.fromList(codec.encode(normalized));
    return _saveBytes(
      dialogTitle: 'Save .learn course',
      fileName: '${_safeTitle(normalized.course.title)}.learn',
      allowedExtensions: const ['learn'],
      bytes: bytes,
    );
  }

  Future<String?> exportPdf(LearnPackage package) async {
    final normalized = LearnDocument.fromPackage(package).toLearnPackage();
    final bytes = await pdfExporter.buildPdf(normalized.course);
    return _saveBytes(
      dialogTitle: 'Save printable course PDF',
      fileName: '${_safeTitle(normalized.course.title)}.pdf',
      allowedExtensions: const ['pdf'],
      bytes: bytes,
    );
  }

  Future<String?> _saveBytes({
    required String dialogTitle,
    required String fileName,
    required List<String> allowedExtensions,
    required Uint8List bytes,
  }) async {
    final path = await FilePicker.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
      bytes: kIsWeb ? bytes : null,
    );
    if (path == null) return null;

    if (!kIsWeb) {
      await File(path).writeAsBytes(bytes, flush: true);
    }
    return path;
  }

  Future<void> openLocation(String path) async {
    final file = File(path);
    final location = file.existsSync() ? file.parent.path : path;
    if (Platform.isMacOS) {
      await Process.run('open', [location]);
      return;
    }
    if (Platform.isWindows) {
      await Process.run('explorer', [location]);
      return;
    }
    if (Platform.isLinux) {
      await Process.run('xdg-open', [location]);
      return;
    }
    throw UnsupportedError('Could not open export location.');
  }

  String _safeTitle(String title) {
    final safeTitle = title
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return safeTitle.isEmpty ? 'Course' : safeTitle;
  }

  Future<LearnPackage> importPackage(String path) async {
    final bytes = await File(path).readAsBytes();
    return importPackageBytes(bytes);
  }

  LearnPackage importPackageBytes(List<int> bytes) {
    return LearnDocument.fromPackage(codec.decode(bytes)).toLearnPackage();
  }
}
