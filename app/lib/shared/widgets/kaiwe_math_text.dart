import 'package:flutter/material.dart';
import 'package:gpt_markdown/gpt_markdown.dart';

class KaiweMathText extends StatelessWidget {
  const KaiweMathText(
    this.text, {
    required this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    super.key,
  });

  final String text;
  final TextStyle style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  static final RegExp _dollarMath = RegExp(
    r'(?<!\\)\$(?!\$|\s)(?:\\.|[^$\n])*?(?<!\\)(?<!\s)\$',
  );
  static final RegExp _blockDollarMath = RegExp(
    r'(?<!\\)\$\$.+?(?<!\\)\$\$',
    dotAll: true,
  );
  static final RegExp _bracketMath = RegExp(
    r'\\\(.+?\\\)|\\\[.+?\\\]',
    dotAll: true,
  );

  static bool containsLatex(String text) {
    return _dollarMath.hasMatch(text) ||
        _blockDollarMath.hasMatch(text) ||
        _bracketMath.hasMatch(text);
  }

  @override
  Widget build(BuildContext context) {
    if (!containsLatex(text)) {
      return Text(
        text,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    return GptMarkdown(
      text,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      useDollarSignsForLatex: true,
    );
  }
}
