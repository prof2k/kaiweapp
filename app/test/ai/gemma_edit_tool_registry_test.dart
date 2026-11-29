import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/services/gemma_edit_tool_registry.dart';
import 'package:kaiwe/domain/models/gemma_edit.dart';

void main() {
  test('GemmaEditToolRegistry exposes all edit action tools', () {
    const registry = GemmaEditToolRegistry();
    final names = registry.tools.map((tool) => tool.name).toSet();

    expect(
      names,
      containsAll({
        'reply_to_user',
        'ask_clarifying_question',
        'propose_edit',
        'apply_edit',
        'insert_after',
        'append_to_section',
        'update_quiz',
        'create_quiz',
        'no_action',
      }),
    );
  });

  test('fallback schema includes the same action names as tools', () {
    const registry = GemmaEditToolRegistry();
    final schema = registry.fallbackSchema['schema'] as Map<String, Object?>;
    final properties = schema['properties'] as Map<String, Object?>;
    final actions = properties['actions'] as Map<String, Object?>;
    final item = actions['items'] as Map<String, Object?>;
    final actionProperties = item['properties'] as Map<String, Object?>;
    final action = actionProperties['action'] as Map<String, Object?>;
    final fallbackNames = (action['enum'] as List).cast<String>().toSet();

    expect(fallbackNames, registry.tools.map((tool) => tool.name).toSet());
  });

  test('normalizes provider tool calls into Gemma edit actions', () {
    const registry = GemmaEditToolRegistry();

    final action = registry.actionFromToolCall(
      const InferenceToolCall(
        name: 'propose_edit',
        arguments: {
          'targetId': 'fraction-highlight',
          'targetType': 'block',
          'originalText': 'A fraction is a part of a whole.',
          'proposedText': 'A fraction names equal parts of one whole.',
          'summary': 'Clarified the definition.',
        },
      ),
    );

    expect(action.type, GemmaEditActionType.proposeEdit);
    expect(action.targetId, 'fraction-highlight');
    expect(action.proposedText, contains('equal parts'));
  });
}
