import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/models/course_draft.dart';
import '../../domain/models/lesson_block.dart';

class CoursePdfExportService {
  const CoursePdfExportService();

  Future<Uint8List> buildPdf(CourseDraft course) async {
    final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/DMSans-Variable.ttf'),
    );
    final document = pw.Document(
      title: course.title,
      author: 'Kaiwe',
      theme: pw.ThemeData.withFont(base: font, bold: font, italic: font),
    );
    document.addPage(
      pw.MultiPage(
        pageTheme: const pw.PageTheme(
          margin: pw.EdgeInsets.fromLTRB(48, 46, 48, 52),
          pageFormat: PdfPageFormat.a4,
        ),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            '${context.pageNumber}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
          ),
        ),
        build: (_) => [
          ..._courseOverview(course),
          _newPage(),
          ..._listSection(
            title: 'Learning Objectives',
            emptyText: 'No learning objectives were added.',
            items: course.objectives,
          ),
          _newPage(),
          ..._listSection(
            title: 'Tutor Goals',
            emptyText: 'No tutor goals were added.',
            items: [for (final goal in course.tutorGoals) goal.description],
          ),
          for (var index = 0; index < course.lessons.length; index++) ...[
            _newPage(),
            ..._lessonSection(course.lessons[index], index),
          ],
        ],
      ),
    );
    return document.save();
  }

  List<pw.Widget> _courseOverview(CourseDraft course) {
    return [
      pw.Text(course.title, style: _titleStyle()),
      pw.SizedBox(height: 12),
      pw.Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          _metaPill(course.subject),
          _metaPill(course.grade),
          _metaPill(course.curriculum),
          _metaPill(course.language),
        ],
      ),
      pw.SizedBox(height: 32),
      _sectionHeading('Overview'),
      ..._bodyTextWidgets(
        course.overview.trim().isEmpty
            ? 'No overview has been generated yet.'
            : course.overview,
      ),
    ];
  }

  List<pw.Widget> _listSection({
    required String title,
    required String emptyText,
    required List<String> items,
  }) {
    final visibleItems = [
      for (final item in items)
        if (item.trim().isNotEmpty) item.trim(),
    ];
    return [
      _sectionHeading(title),
      pw.SizedBox(height: 12),
      if (visibleItems.isEmpty)
        ..._bodyTextWidgets(emptyText)
      else
        for (final item in visibleItems)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Bullet(text: item, style: _bodyStyle()),
          ),
    ];
  }

  List<pw.Widget> _lessonSection(LessonDraft lesson, int index) {
    final quizBlocks = lesson.blocks
        .where((block) => block.type == LessonBlockType.multipleChoice)
        .toList();
    final contentBlocks = lesson.blocks
        .where((block) => block.type != LessonBlockType.multipleChoice)
        .toList();
    return [
      pw.Text('Lesson ${index + 1}', style: _eyebrowStyle()),
      pw.SizedBox(height: 8),
      _sectionHeading(lesson.title),
      pw.SizedBox(height: 18),
      if (contentBlocks.isEmpty)
        ..._bodyTextWidgets('No lesson content has been added yet.')
      else
        for (final block in contentBlocks) ..._blockWidgets(block),
      if (quizBlocks.isNotEmpty) ...[
        pw.SizedBox(height: 18),
        pw.Text('Quiz', style: _subheadingStyle()),
        pw.SizedBox(height: 8),
        for (var quizIndex = 0; quizIndex < quizBlocks.length; quizIndex++)
          ..._quizWidgets(quizBlocks[quizIndex], quizIndex),
      ],
    ];
  }

  List<pw.Widget> _blockWidgets(LessonBlock block) {
    final text = (block.text ?? block.title ?? block.prompt ?? '').trim();
    switch (block.type) {
      case LessonBlockType.heading:
        return [_blockSpacer(), pw.Text(text, style: _subheadingStyle())];
      case LessonBlockType.heading2:
        return [_blockSpacer(), pw.Text(text, style: _minorHeadingStyle())];
      case LessonBlockType.heading3:
        return [_blockSpacer(), pw.Text(text, style: _minorHeadingStyle())];
      case LessonBlockType.bulletList:
        return _listBlock(block.items.values.toList(), numbered: false);
      case LessonBlockType.numberedList:
        return _listBlock(block.items.values.toList(), numbered: true);
      case LessonBlockType.definitions:
        return [
          if (text.isNotEmpty) ...[_blockSpacer(), ..._bodyTextWidgets(text)],
          for (final entry in block.items.entries)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 8),
              child: pw.RichText(
                text: pw.TextSpan(
                  children: [
                    pw.TextSpan(text: '${entry.key}: ', style: _strongStyle()),
                    pw.TextSpan(text: entry.value, style: _bodyStyle()),
                  ],
                ),
              ),
            ),
        ];
      case LessonBlockType.highlight:
        return [
          _blockSpacer(),
          pw.Text('Highlight', style: _minorHeadingStyle()),
          pw.SizedBox(height: 6),
          ..._bodyTextWidgets(text),
        ];
      case LessonBlockType.textInput:
      case LessonBlockType.audioResponse:
      case LessonBlockType.imageResponse:
        return [
          _blockSpacer(),
          pw.Text('Practice', style: _minorHeadingStyle()),
          ..._bodyTextWidgets(text),
        ];
      case LessonBlockType.paragraph:
      case LessonBlockType.multipleChoice:
        return text.isEmpty ? const [] : _bodyTextWidgets(text);
    }
  }

  List<pw.Widget> _listBlock(List<String> items, {required bool numbered}) {
    final visibleItems = [
      for (final item in items)
        if (item.trim().isNotEmpty) item.trim(),
    ];
    return [
      _blockSpacer(),
      for (var index = 0; index < visibleItems.length; index++)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 7),
          child: numbered
              ? pw.Text(
                  '${index + 1}. ${visibleItems[index]}',
                  style: _bodyStyle(),
                )
              : pw.Bullet(text: visibleItems[index], style: _bodyStyle()),
        ),
    ];
  }

  List<pw.Widget> _quizWidgets(LessonBlock block, int index) {
    final question = block.question;
    if (question == null) return const [];
    return [
      pw.SizedBox(height: 8),
      ..._textWidgets(
        '${index + 1}. ${question.question}',
        style: _strongStyle(),
        bottomSpacing: 10,
      ),
      pw.SizedBox(height: 10),
      for (
        var optionIndex = 0;
        optionIndex < question.options.length;
        optionIndex++
      )
        ..._bodyTextWidgets(
          '${String.fromCharCode(65 + optionIndex)}. '
          '${question.options[optionIndex]}',
          bottomSpacing: 6,
        ),
      pw.Divider(color: PdfColors.grey300, height: 14),
    ];
  }

  pw.Widget _newPage() => pw.NewPage();

  pw.Widget _blockSpacer() => pw.SizedBox(height: 12);

  pw.Widget _metaPill(String value) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(14),
      ),
      child: pw.Text(value, style: const pw.TextStyle(fontSize: 10)),
    );
  }

  pw.Widget _sectionHeading(String text) {
    return pw.Text(text, style: _headingStyle());
  }

  List<pw.Widget> _bodyTextWidgets(String text, {double bottomSpacing = 10}) {
    return _textWidgets(
      text,
      style: _bodyStyle(),
      bottomSpacing: bottomSpacing,
    );
  }

  List<pw.Widget> _textWidgets(
    String text, {
    required pw.TextStyle style,
    double bottomSpacing = 10,
  }) {
    final chunks = _textChunks(text);
    if (chunks.isEmpty) return const [];
    return [
      for (final chunk in chunks) ...[
        pw.Text(chunk, style: style, textAlign: pw.TextAlign.left),
        pw.SizedBox(height: bottomSpacing),
      ],
    ];
  }

  List<String> _textChunks(String text) {
    final normalized = text.trim();
    if (normalized.isEmpty) return const [];
    final chunks = <String>[];
    for (final paragraph in normalized.split(RegExp(r'\n\s*\n'))) {
      final trimmed = paragraph.trim();
      if (trimmed.isEmpty) continue;
      const maxChunkLength = 260;
      for (var start = 0; start < trimmed.length; start += maxChunkLength) {
        final end = start + maxChunkLength;
        chunks.add(
          trimmed.substring(start, end > trimmed.length ? trimmed.length : end),
        );
      }
    }
    return chunks;
  }

  pw.TextStyle _titleStyle() {
    return pw.TextStyle(fontSize: 30, fontWeight: pw.FontWeight.bold);
  }

  pw.TextStyle _headingStyle() {
    return pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold);
  }

  pw.TextStyle _subheadingStyle() {
    return pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold);
  }

  pw.TextStyle _minorHeadingStyle() {
    return pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold);
  }

  pw.TextStyle _eyebrowStyle() {
    return pw.TextStyle(
      fontSize: 10,
      letterSpacing: 1.5,
      color: PdfColors.grey600,
      fontWeight: pw.FontWeight.bold,
    );
  }

  pw.TextStyle _bodyStyle() {
    return const pw.TextStyle(fontSize: 11.5, lineSpacing: 3);
  }

  pw.TextStyle _strongStyle() {
    return pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold);
  }
}
