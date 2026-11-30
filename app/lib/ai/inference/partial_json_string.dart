// Read a top-level string field from an unfinished JSON object for display.
// Let the normal JSON parser and schema validator handle the final response.
String? partialJsonString(String text, String field) {
  final input = text.trimLeft().replaceFirst(
    RegExp(r'^```(?:json)?\s*', caseSensitive: false),
    '',
  );
  if (!input.startsWith('{')) return null;

  var depth = 1;
  var previous = '{';
  for (var index = 1; index < input.length && depth > 0; index++) {
    final character = input[index];
    if (character.trim().isEmpty) continue;
    if (character == '"') {
      final token = _readString(input, index + 1);
      if (!token.complete) return null;
      if (depth == 1 &&
          (previous == '{' || previous == ',') &&
          token.value == field) {
        final suffix = input.substring(token.end + 1).trimLeft();
        if (!suffix.startsWith(':')) return null;
        final value = suffix.substring(1).trimLeft();
        return value.startsWith('"') ? _readString(value, 1).value : null;
      }
      index = token.end;
    } else if (character == '{' || character == '[') {
      depth++;
    } else if (character == '}' || character == ']') {
      depth--;
    }
    previous = character;
  }
  return null;
}

({String value, int end, bool complete}) _readString(String input, int start) {
  final output = StringBuffer();
  var index = start;
  for (; index < input.length; index++) {
    final character = input[index];
    if (character == '"') {
      return (value: output.toString(), end: index, complete: true);
    }
    if (character != r'\') {
      output.write(character);
      continue;
    }
    if (++index == input.length) break;
    final escape = input[index];
    if (escape == 'u') {
      if (index + 4 >= input.length) break;
      final hex = input.substring(index + 1, index + 5);
      if (!RegExp(r'^[0-9a-fA-F]{4}$').hasMatch(hex)) break;
      output.writeCharCode(int.parse(hex, radix: 16));
      index += 4;
      continue;
    }
    final decoded = const {
      '"': '"',
      r'\': r'\',
      '/': '/',
      'b': '\b',
      'f': '\f',
      'n': '\n',
      'r': '\r',
      't': '\t',
    }[escape];
    if (decoded == null) break;
    output.write(decoded);
  }

  var value = output.toString();
  if (value.isNotEmpty) {
    final lastUnit = value.codeUnitAt(value.length - 1);
    if (lastUnit >= 0xd800 && lastUnit <= 0xdbff) {
      value = value.substring(0, value.length - 1);
    }
  }
  return (value: value, end: index, complete: false);
}
