import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/domain/models/ai_edit.dart';
import 'package:kaiwe/shared/widgets/ask_kaiwe_ai.dart';

void main() {
  testWidgets('KaiweAiEditPopup panel keeps structured actions embedded', (
    tester,
  ) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 420,
            height: 620,
            child: KaiweAiEditPopup.panel(
              target: const KaiweAiEditTarget(
                kind: KaiweAiEditTargetKind.course,
                label: 'Fractions',
              ),
              onClose: () => closed = true,
              onSubmitted: (_, _, _) async => const KaiweAiEditResponse(
                message: 'Choose a direction.',
                editActions: [
                  KaiweAiEditAction(
                    type: KaiweAiEditActionType.askClarifyingQuestion,
                    question: 'Should this be simpler or more advanced?',
                    choices: ['Simpler', 'More advanced'],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(Dialog), findsNothing);
    await tester.enterText(find.byType(TextField), 'Revise the course.');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.near_me));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Question'), findsOneWidget);
    expect(find.text('Simpler'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    expect(closed, isTrue);
  });

  testWidgets('KaiweAiEditPopup renders clarifying choices', (tester) async {
    final submissions = <String>[];
    await tester.pumpWidget(
      _host(
        onSubmitted: (instruction, _, _) async {
          submissions.add(instruction);
          return submissions.length == 1
              ? const KaiweAiEditResponse(
                  message: 'Which direction should I use?',
                  editActions: [
                    KaiweAiEditAction(
                      type: KaiweAiEditActionType.askClarifyingQuestion,
                      question: 'Should this be simpler or more advanced?',
                      choices: ['Simpler', 'More advanced'],
                    ),
                  ],
                )
              : const KaiweAiEditResponse(message: 'I will make it simpler.');
        },
      ),
    );

    await tester.enterText(find.byType(TextField), 'Rewrite this.');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.near_me));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Question'), findsOneWidget);
    expect(find.text('Simpler'), findsOneWidget);
    expect(find.text('More advanced'), findsOneWidget);

    final simplerChoice = find.widgetWithText(ActionChip, 'Simpler');
    await tester.ensureVisible(simplerChoice);
    await tester.pump();
    await tester.tap(simplerChoice);
    await tester.pump(const Duration(milliseconds: 300));

    expect(submissions, ['Rewrite this.', 'Simpler']);
  });

  testWidgets('KaiweAiEditPopup applies proposed edit card', (tester) async {
    var applied = false;
    await tester.pumpWidget(
      _host(
        onSubmitted: (_, _, _) async => const KaiweAiEditResponse(
          message: 'Kaiwe AI proposed an edit.',
          editActions: [
            KaiweAiEditAction(
              type: KaiweAiEditActionType.proposeEdit,
              targetId: 'fraction-highlight',
              targetType: KaiweAiEditTargetType.block,
              originalText: 'A fraction is a part of a whole.',
              proposedText: 'A fraction names equal parts of one whole.',
              summary: 'Clarified the definition.',
            ),
          ],
        ),
        onApplyAction: (_) async {
          applied = true;
        },
      ),
    );

    await tester.enterText(find.byType(TextField), 'Improve this.');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.near_me));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Apply'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(applied, isTrue);
    expect(find.textContaining('Applied:'), findsOneWidget);
  });

  testWidgets('KaiweAiEditPopup shows retry button after submit failure', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      _host(
        onSubmitted: (_, _, _) async {
          attempts += 1;
          throw Exception('temporary failure');
        },
      ),
    );

    await tester.enterText(find.byType(TextField), 'Try this.');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.near_me));
    await tester.pump(const Duration(milliseconds: 1500));

    expect(attempts, 1);
    expect(find.text('Retry'), findsOneWidget);
    expect(
      find.textContaining('Kaiwe AI could not finish this request. Try again.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(milliseconds: 1500));

    expect(attempts, 2);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('KaiweAiEditPopup shows retry button after apply failure', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      _host(
        onSubmitted: (_, _, _) async => const KaiweAiEditResponse(
          message: 'Kaiwe AI proposed an edit.',
          editActions: [
            KaiweAiEditAction(
              type: KaiweAiEditActionType.proposeEdit,
              targetId: 'fraction-highlight',
              targetType: KaiweAiEditTargetType.block,
              originalText: 'A fraction is a part of a whole.',
              proposedText: 'A fraction names equal parts of one whole.',
              summary: 'Clarified the definition.',
            ),
          ],
        ),
        onApplyAction: (_) async {
          attempts += 1;
          throw Exception('target unavailable');
        },
      ),
    );

    await tester.enterText(find.byType(TextField), 'Improve this.');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.near_me));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Apply'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pump(const Duration(milliseconds: 1500));

    expect(attempts, 1);
    expect(find.text('Retry'), findsOneWidget);
    expect(
      find.textContaining('Could not apply this edit. Try again.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(milliseconds: 1500));

    expect(attempts, 2);
    expect(find.text('Retry'), findsOneWidget);
  });
}

Widget _host({
  required KaiweAiContextSubmit onSubmitted,
  Future<void> Function(KaiweAiEditAction)? onApplyAction,
}) {
  return MaterialApp(
    home: Scaffold(
      body: KaiweAiEditPopup(
        target: const KaiweAiEditTarget(
          kind: KaiweAiEditTargetKind.block,
          label: 'Fractions',
          context: 'A fraction is a part of a whole.',
        ),
        onSubmitted: onSubmitted,
        onApplyAction: onApplyAction,
      ),
    ),
  );
}
