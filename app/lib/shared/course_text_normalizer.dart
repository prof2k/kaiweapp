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
  return source.replaceAllMapped(_latexInCourseText, (result) {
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
