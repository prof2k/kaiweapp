import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/services/ai_edit_schema.dart';
import 'package:kaiwe/domain/models/ai_edit.dart';

void main() {
  test(
    'insert actions use edit text even when it arrives in a replacement field',
    () {
      const schema = AiEditSchema();
      final action = schema.actionFromJson({
        'action': 'insert_after',
        'targetId': 'p-Anchor',
        'replacementText': 'Compare equal slices of bread.',
      });
      expect(action.content, 'Compare equal slices of bread.');
    },
  );

  test('AiEditSchema exposes the structured edit actions', () {
    const registry = AiEditSchema();
    final schema = registry.fallbackSchema['schema'] as Map<String, Object?>;
    final properties = schema['properties'] as Map<String, Object?>;
    final actions = properties['actions'] as Map<String, Object?>;
    final item = actions['items'] as Map<String, Object?>;
    final actionProperties = item['properties'] as Map<String, Object?>;
    final action = actionProperties['action'] as Map<String, Object?>;
    final fallbackNames = (action['enum'] as List).cast<String>().toSet();

    expect(
      fallbackNames,
      containsAll({
        'reply_to_user',
        'ask_clarifying_question',
        'propose_edit',
        'apply_edit',
        'insert_after',
        'append_to_section',
        'update_quiz',
        'create_quiz',
        'remove_block',
        'no_action',
      }),
    );
  });

  test('normalizes structured JSON into Kaiwe AI edit actions', () {
    const registry = AiEditSchema();

    final action = registry.actionFromJson(const {
      'action': 'propose_edit',
      'targetId': 'fraction-highlight',
      'targetType': 'block',
      'originalText': 'A fraction is a part of a whole.',
      'proposedText': 'A fraction names equal parts of one whole.',
      'summary': 'Clarified the definition.',
    });

    expect(action.type, KaiweAiEditActionType.proposeEdit);
    expect(action.targetId, 'fraction-highlight');
    expect(action.proposedText, contains('equal parts'));
  });
}
