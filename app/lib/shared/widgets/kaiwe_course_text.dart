import 'package:flutter/material.dart';
import 'package:gpt_markdown/gpt_markdown.dart';

import '../course_text_normalizer.dart';

class KaiweCourseText extends StatelessWidget {
  const KaiweCourseText(
    this.text, {
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.inlineOnly = false,
    this.strutStyle,
    this.textHeightBehavior,
    super.key,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool inlineOnly;
  final StrutStyle? strutStyle;
  final TextHeightBehavior? textHeightBehavior;

  static final _inlineMarkdown = _combinePatterns(
    MarkdownComponent.inlineComponents,
  );
  static final _blockMarkdown = _combinePatterns(
    MarkdownComponent.globalComponents.where((component) => !component.inline),
  );

  static RegExp _combinePatterns(Iterable<MarkdownComponent> components) {
    return RegExp(
      components.map((component) => component.exp.pattern).join('|'),
      multiLine: true,
      dotAll: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayText = normalizeCourseText(text);
    if (!_inlineMarkdown.hasMatch(displayText) &&
        (inlineOnly || !_blockMarkdown.hasMatch(displayText))) {
      return Text(
        displayText,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
        strutStyle: strutStyle,
        textHeightBehavior: textHeightBehavior,
      );
    }

    return GptMarkdown(
      displayText,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      components: inlineOnly ? [NewLines()] : null,
    );
  }
}
