import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/partial_json_string.dart';

void main() {
  test(
    'reads a partial root field and ignores nested keys and string values',
    () {
      const text =
          '{"actions":[{"message":"Ignore me"}],"summary":"message","message":"Hello';
      expect(partialJsonString(text, 'message'), 'Hello');
      expect(
        partialJsonString(
          '{"summary":"message","actions":[{"message":"nested"}]}',
          'message',
        ),
        isNull,
      );
      expect(partialJsonString('{"message":42}', 'message'), isNull);
    },
  );

  test('decodes split escapes and stops before an unfinished escape', () {
    expect(
      partialJsonString(r'{"message":"Say \"yes\".\nNext\tline \\', 'message'),
      'Say "yes".\nNext\tline \\',
    );
    expect(partialJsonString('{"message":"Before\\', 'message'), 'Before');
    expect(partialJsonString(r'{"message":"Before\u00', 'message'), 'Before');
  });

  test('waits for both UTF-16 surrogates and handles literal Unicode', () {
    expect(
      partialJsonString(r'{"message":"caf\u00e9 \uD83D', 'message'),
      'café ',
    );
    expect(
      partialJsonString(r'{"message":"caf\u00e9 \uD83D\uDE42', 'message'),
      'café 🙂',
    );
    expect(
      partialJsonString('  ```json\n{"message":"你好 👋"}\n```', 'message'),
      '你好 👋',
    );
  });
}
