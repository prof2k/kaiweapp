import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:gpt_markdown/gpt_markdown.dart';

import '../../app/theme/kaiwe_colors.dart';
import '../../domain/models/lesson_block.dart';
import '../kaiwe_assets.dart';
import 'kaiwe_course_text.dart';

class KaiweLessonTypography {
  static const measure = 629.0;
  static const gap = 30.0;
  static const body = TextStyle(
    fontFamily: 'DM Sans',
    fontSize: 14,
    height: 2.1,
    letterSpacing: -.28,
    color: Colors.black,
    fontWeight: FontWeight.w400,
  );
  static const eyebrow = TextStyle(
    fontFamily: 'DM Sans',
    fontSize: 10,
    letterSpacing: 4.3,
    color: Color(0xFF0C0C0C),
    height: 1,
  );
  static const title = TextStyle(
    fontFamily: 'Slippery Trial',
    fontSize: 32,
    height: 1,
    letterSpacing: -.64,
    color: Colors.black,
    fontWeight: FontWeight.w400,
  );
  static const section = TextStyle(
    fontFamily: 'Slippery Trial',
    fontSize: 25,
    height: 1.2,
    letterSpacing: -.5,
    color: Colors.black,
    fontWeight: FontWeight.w400,
  );
  static const subheading = TextStyle(
    fontFamily: 'Slippery Trial',
    fontSize: 20,
    height: 1.2,
    letterSpacing: -.4,
    color: Colors.black,
    fontWeight: FontWeight.w400,
  );
}

class KaiweLessonMarkdown extends StatelessWidget {
  const KaiweLessonMarkdown(this.markdown, {super.key});

  final String markdown;

  static final _heading = RegExp(r'^#{1,6}\s+');
  static final _number = RegExp(r'^(\s*)(\d+)[.)](\s+)');
  static final _bullet = RegExp(r'^\s*[-*+]\s+');
  static final _fence = RegExp(r'^\s*(`{3,}|~{3,})');

  List<String> _blocks() {
    final blocks = <String>[];
    final lines = <String>[];
    var kind = '';
    String? fence;
    var number = 1;

    void flush() {
      if (lines.isNotEmpty) blocks.add(lines.join('\n'));
      lines.clear();
      kind = '';
    }

    for (final line in markdown.replaceAll('\r\n', '\n').split('\n')) {
      if (fence != null) {
        lines.add(line);
        if (line.trimLeft().startsWith(fence)) {
          fence = null;
          flush();
        }
        continue;
      }
      if (_fence.firstMatch(line) case final match?) {
        flush();
        fence = match.group(1)!;
        lines.add(line);
        continue;
      }
      if (line.trim().isEmpty) {
        flush();
        continue;
      }
      if (_heading.hasMatch(line)) {
        flush();
        blocks.add(line);
        continue;
      }

      final ordered = _number.firstMatch(line);
      final nextKind = ordered != null
          ? 'ordered'
          : _bullet.hasMatch(line)
          ? 'bullet'
          : 'body';
      if (nextKind != kind) {
        flush();
        kind = nextKind;
        number = int.tryParse(ordered?.group(2) ?? '') ?? 1;
      }
      lines.add(
        ordered == null
            ? line
            : '${ordered.group(1)}${number++}. ${line.substring(ordered.end)}',
      );
    }
    flush();
    return blocks;
  }

  @override
  Widget build(BuildContext context) {
    return GptMarkdownTheme(
      gptThemeData: GptMarkdownThemeData(
        brightness: Theme.of(context).brightness,
        autoAddDividerLineAfterH1: false,
        h1: KaiweLessonTypography.title,
        h2: KaiweLessonTypography.section,
        h3: KaiweLessonTypography.subheading,
        h4: KaiweLessonTypography.subheading,
        h5: KaiweLessonTypography.subheading,
        h6: KaiweLessonTypography.subheading,
      ),
      child: Column(
        spacing: KaiweLessonTypography.gap,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final block in _blocks())
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: _heading.hasMatch(block)
                    ? double.infinity
                    : KaiweLessonTypography.measure,
              ),
              child: KaiweCourseText(block, style: KaiweLessonTypography.body),
            ),
        ],
      ),
    );
  }
}

class KaiweLessonContent extends StatelessWidget {
  const KaiweLessonContent({required this.block, super.key});

  final LessonBlock block;

  Widget _heading(TextStyle style) => KaiweCourseText(
    block.title ?? block.text ?? '',
    style: style,
    inlineOnly: true,
  );

  @override
  Widget build(BuildContext context) {
    return switch (block.type) {
      LessonBlockType.heading => _heading(KaiweLessonTypography.title),
      LessonBlockType.heading2 => _heading(KaiweLessonTypography.section),
      LessonBlockType.heading3 => _heading(KaiweLessonTypography.subheading),
      LessonBlockType.paragraph => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: KaiweLessonTypography.gap,
        children: [
          if (block.title != null)
            KaiweCourseText(
              block.title!,
              style: KaiweLessonTypography.section,
              inlineOnly: true,
            ),
          KaiweLessonMarkdown(block.text ?? ''),
        ],
      ),
      LessonBlockType.bulletList || LessonBlockType.numberedList => _list(),
      LessonBlockType.highlight => _highlight(),
      LessonBlockType.definitions => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: KaiweLessonTypography.gap,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 30,
                height: 30,
                child: Center(
                  child: Text('📌', style: TextStyle(fontSize: 25, height: 1)),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: KaiweCourseText(
                  block.title ?? 'Key Definitions/Summary',
                  style: KaiweLessonTypography.section,
                ),
              ),
            ],
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: KaiweLessonTypography.measure,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final entry in block.items.entries)
                  KaiweCourseText(
                    '**${entry.key}** – ${entry.value}',
                    inlineOnly: true,
                    style: KaiweLessonTypography.body.copyWith(
                      fontSize: 16,
                      letterSpacing: -.32,
                      color: KaiweColors.ink,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      LessonBlockType.textInput ||
      LessonBlockType.audioResponse ||
      LessonBlockType.imageResponse => const SizedBox.shrink(),
      LessonBlockType.multipleChoice => const SizedBox.shrink(),
    };
  }

  Widget _list() {
    final items = (block.text ?? '')
        .split(RegExp(r'\r?\n(?=\S)'))
        .where((item) => item.trim().isNotEmpty)
        .toList();
    final numbered = block.type == LessonBlockType.numberedList;
    return ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: KaiweLessonTypography.measure,
      ),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++)
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                SizedBox(
                  width: numbered ? 30 : 21,
                  child: Text(
                    numbered ? '${i + 1}.' : '  •',
                    style: KaiweLessonTypography.body,
                  ),
                ),
                Expanded(
                  child: KaiweCourseText(
                    items[i].replaceAll(RegExp(r'\n[ \t]+'), '\n').trim(),
                    style: KaiweLessonTypography.body,
                    inlineOnly: true,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _highlight() {
    const ink = Color(0xFF0E4D8F);
    return Container(
      constraints: const BoxConstraints(
        maxWidth: KaiweLessonTypography.measure,
      ),
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: const Color(0xFFEDF6FF),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        spacing: 20,
        children: [
          SvgPicture.asset(KaiweAssets.highlight, width: 30, height: 30),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 5,
              children: [
                KaiweCourseText(
                  (block.title ?? 'Highlight').toUpperCase(),
                  style: KaiweLessonTypography.eyebrow.copyWith(color: ink),
                ),
                KaiweCourseText(
                  _unwrapFullBold(block.text ?? ''),
                  style: KaiweLessonTypography.body.copyWith(
                    fontSize: 16,
                    letterSpacing: -.32,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Highlights bold only their key phrase, so drop bold around the whole text.
String _unwrapFullBold(String text) {
  final trimmed = text.trim();
  final match = RegExp(r'^(\*\*|__)([^*_]+)\1$').firstMatch(trimmed);
  return match == null ? text : match.group(2)!.trim();
}
