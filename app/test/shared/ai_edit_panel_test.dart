import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/domain/models/ai_edit.dart';
import 'package:kaiwe/shared/widgets/ask_kaiwe_ai.dart';

void main() {
  testWidgets('shows one reply, scoped to a plain-text block title', (
    tester,
  ) async {
    final instructions = <String>[];
    await tester.pumpWidget(
      _host((instruction, _, _, history) async {
        instructions.add(instruction);
        if (instructions.length == 2) {
          expect(history.map((turn) => turn.text), [
            'Rewrite this.',
            'Which direction should I use?',
          ]);
        }
        return const KaiweAiPanelReply(
          response: KaiweAiEditResponse(
            message: 'Which direction should I use?',
            editActions: [
              KaiweAiEditAction(
                type: KaiweAiEditActionType.askClarifyingQuestion,
                question: 'Which direction should I use?',
                choices: ['Simpler'],
              ),
            ],
          ),
        );
      }),
    );
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Editing: Examples'), findsOneWidget);

    await _submit(tester, 'Rewrite this.');
    expect(find.text('Which direction should I use?'), findsOneWidget);
    expect(find.text('Question'), findsNothing);

    await tester.tap(find.widgetWithText(ActionChip, 'Simpler'));
    await tester.pumpAndSettle();
    expect(instructions, ['Rewrite this.', 'Simpler']);
  });

  testWidgets('Apply attaches the change card to the same reply', (
    tester,
  ) async {
    var applied = 0;
    await tester.pumpWidget(
      _host(
        (_, _, _, _) async => KaiweAiPanelReply(
          response: const KaiweAiEditResponse(
            message: 'I can add a pizza example.',
          ),
          proposalText: '**Pizza slices** can be shared in quarters.',
          onApply: () async {
            applied++;
            return KaiweAiChange(
              summary: 'Added 1 block · Examples',
              after: '**Pizza slices** can be shared in quarters.',
              onShow: () async {},
              onUndo: () async {},
              onAccept: () {},
            );
          },
        ),
      ),
    );

    await _submit(tester, 'Improve it.');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(applied, 1);
    expect(find.text('I can add a pizza example.'), findsOneWidget);
    expect(find.text('Added 1 block · Examples'), findsOneWidget);
    expect(find.text('Apply'), findsNothing);
  });

  testWidgets(
    'failed submissions can be retried without duplicating the turn',
    (tester) async {
      var attempts = 0;
      await tester.pumpWidget(
        _host((_, _, _, _) async {
          attempts++;
          if (attempts == 1) throw StateError('Try again.');
          return const KaiweAiPanelReply(
            response: KaiweAiEditResponse(message: 'Ready.'),
          );
        }),
      );
      await _submit(tester, 'Try this.');
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text('Try this.'), findsOneWidget);
      expect(find.text('Ready.'), findsOneWidget);
    },
  );
}

Future<void> _submit(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.byTooltip('Send instruction'));
  await tester.pumpAndSettle();
}

Widget _host(KaiweAiPanelSubmit submit) => MaterialApp(
  home: Scaffold(
    body: KaiweAiEditPanel(
      target: const KaiweAiEditTarget(
        kind: KaiweAiEditTargetKind.block,
        label: '## Examples',
        blockId: 'examples',
      ),
      onSubmitted: submit,
      onClose: () {},
    ),
  ),
);
