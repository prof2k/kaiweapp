import 'dart:typed_data';

import '../../domain/models/course_draft.dart';

enum DraftSourceKind { file, image, audio, text }

class DraftSourceItem {
  const DraftSourceItem({
    required this.id,
    required this.kind,
    required this.name,
    this.text,
    this.extractedText,
    this.assetPath,
    this.byteCount,
    this.bytes,
  });

  final String id;
  final DraftSourceKind kind;
  final String name;
  final String? text;
  final String? extractedText;
  final String? assetPath;
  final int? byteCount;
  final Uint8List? bytes;

  bool get isImage => kind == DraftSourceKind.image;
  bool get isAudio => kind == DraftSourceKind.audio;

  String get reviewText {
    final sourceText = (text ?? extractedText ?? '').trim();
    if (sourceText.isNotEmpty) return sourceText;
    if (kind == DraftSourceKind.image) {
      return 'Image source "$name" attached for Gemini vision understanding.';
    }
    if (kind == DraftSourceKind.audio) {
      return 'Audio source "$name" attached for Gemini audio understanding.';
    }
    return summary;
  }

  DraftSourceItem copyWith({
    String? id,
    DraftSourceKind? kind,
    String? name,
    String? text,
    String? extractedText,
    String? assetPath,
    int? byteCount,
    Uint8List? bytes,
  }) {
    return DraftSourceItem(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      text: text ?? this.text,
      extractedText: extractedText ?? this.extractedText,
      assetPath: assetPath ?? this.assetPath,
      byteCount: byteCount ?? this.byteCount,
      bytes: bytes ?? this.bytes,
    );
  }

  factory DraftSourceItem.fromSourceMaterial(SourceMaterial source) {
    return DraftSourceItem(
      id: source.id,
      kind: switch (source.kind) {
        SourceMaterialKind.text => DraftSourceKind.text,
        SourceMaterialKind.file => DraftSourceKind.file,
        SourceMaterialKind.image => DraftSourceKind.image,
        SourceMaterialKind.audio => DraftSourceKind.audio,
      },
      name: source.name,
      text: source.text,
      extractedText: source.extractedText,
      assetPath: source.assetPath,
    );
  }

  SourceMaterial toSourceMaterial() {
    return SourceMaterial(
      id: id,
      kind: switch (kind) {
        DraftSourceKind.text => SourceMaterialKind.text,
        DraftSourceKind.file => SourceMaterialKind.file,
        DraftSourceKind.image => SourceMaterialKind.image,
        DraftSourceKind.audio => SourceMaterialKind.audio,
      },
      name: name,
      assetPath: assetPath,
      extractedText: extractedText,
      text: text,
    );
  }

  String get summary {
    final sourceText = (text ?? extractedText ?? '').trim();
    if (kind == DraftSourceKind.text || sourceText.isNotEmpty) {
      if (sourceText.isEmpty) return name;
      return _preview(sourceText, 96);
    }
    if (kind == DraftSourceKind.image) {
      final bytes = byteCount;
      if (bytes == null) return 'Selected image.';
      return 'Compressed image, ${_formatBytes(bytes)}.';
    }
    if (kind == DraftSourceKind.audio) {
      final bytes = byteCount;
      if (bytes == null) return 'Selected audio.';
      return 'Selected audio, ${_formatBytes(bytes)}.';
    }
    final bytes = byteCount;
    if (bytes == null) return 'Selected source.';
    return 'Selected source, ${_formatBytes(bytes)}.';
  }

  String get tileSubtitle {
    if (kind == DraftSourceKind.text) {
      final sourceText = text?.trim() ?? '';
      return sourceText.isEmpty ? 'Typed notes' : _preview(sourceText, 64);
    }
    final extracted = extractedText?.trim() ?? '';
    if (extracted.isNotEmpty) return _preview(extracted, 64);
    if (kind == DraftSourceKind.image) return 'Image source';
    if (kind == DraftSourceKind.audio) return 'Audio source';
    return 'File source';
  }

  static String _preview(String value, int limit) {
    final singleLine = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLine.length <= limit) return singleLine;
    return '${singleLine.substring(0, limit).trim()}...';
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(kb < 10 ? 1 : 0)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} MB';
  }
}

typedef DraftSourcePicker = Future<List<DraftSourceItem>> Function();
