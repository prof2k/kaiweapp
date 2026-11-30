const _latexSymbols = {
  'rightarrow': '→',
  'to': '→',
  'leftarrow': '←',
  'times': '×',
  'div': '÷',
  'le': '≤',
  'ge': '≥',
  'ne': '≠',
};

final _latexInCourseText = RegExp(
  r'(?<![\\$])\$\$(?<block>.+?)(?<!\\)\$\$|\\\[.*?\\\]|\\\(.*?\\\)'
  r'|(?<![\\$])\$(?!\$)(?<inline>(?:\\.|[^$\r\n])+?)(?<!\\)\$(?![$\\\p{L}\p{N}])'
  '|(?<!\\\\)\\\\(?<command>${_latexSymbols.keys.join('|')})(?![a-zA-Z])',
  dotAll: true,
  unicode: true,
);
final _plainWords = RegExp(r'^\p{L}{2,}(?:[ \t]+\p{L}+)*$', unicode: true);

/// Cleans up prose and uses explicit LaTeX delimiters for intentional math.
/// This lets the Markdown renderer leave currency dollar signs alone.
String normalizeCourseText(String source) {
  return _flattenNestedEmphasis(source).replaceAllMapped(_latexInCourseText, (
    result,
  ) {
    final match = result as RegExpMatch;
    final command = match.namedGroup('command');
    if (command != null) return _latexSymbols[command]!;

    final block = match.namedGroup('block');
    if (block != null) return '\\[$block\\]';

    final inline = match.namedGroup('inline')?.trim();
    if (inline != null) {
      if (inline.startsWith(r'\')) {
        final symbol = _latexSymbols[inline.substring(1)];
        if (symbol != null) return symbol;
      }
      if (_plainWords.hasMatch(inline)) return inline;
      return '\\($inline\\)';
    }

    return match[0]!;
  });
}

// `*She said she *was* happy*`: an emphasis span opened inside another one.
// The inner opener follows a space and the inner closer precedes a space or
// punctuation, which keeps two separate spans like `*a* and *b*` untouched.
final _nestedEmphasis = RegExp(
  r'(?<![*\w])\*(?=\S)([^*\n]*?\s)\*(?=\S)([^*\n]+?)(?<=\S)\*(?=[\s\p{P}])([^*\n]*?)(?<=\S)\*(?![*\w])',
  unicode: true,
);

/// The Markdown renderer cannot nest emphasis, so the inner span becomes bold
/// between two italic runs instead of leaking literal asterisks.
String _flattenNestedEmphasis(String source) {
  return source.replaceAllMapped(_nestedEmphasis, (match) {
    final before = match[1]!.trimRight();
    final inner = match[2]!;
    final after = match[3]!;
    final tail = after.trim();
    final buffer = StringBuffer('*$before* **$inner**');
    if (tail.isNotEmpty) {
      if (after.startsWith(RegExp(r'\s'))) buffer.write(' ');
      // Punctuation alone stays plain; words keep the outer italics.
      buffer.write(
        RegExp(r'^\p{P}+$', unicode: true).hasMatch(tail) ? tail : '*$tail*',
      );
    }
    return buffer.toString();
  });
}
