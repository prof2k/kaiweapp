import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/domain/models/gemma_edit.dart';
import 'package:kaiwe/shared/widgets/ask_gemma.dart';

void main() {
  testWidgets('GemmaEditPopup panel keeps structured actions embedded', (
    tester,
  ) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 420,
            height: 620,
            child: GemmaEditPopup.panel(
              target: const GemmaEditTarget(
                kind: GemmaEditTargetKind.course,
                label: 'Fractions',
              ),
              onClose: () => closed = true,
              onSubmitted: (_, _) async => const GemmaEditResponse(
                message: 'Choose a direction.',
                editActions: [
                  GemmaEditAction(
                    type: GemmaEditActionType.askClarifyingQuestion,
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

  testWidgets('GemmaEditPopup renders clarifying choices', (tester) async {
    final submissions = <String>[];
    await tester.pumpWidget(
      _host(
        onSubmitted: (instruction, _) async {
          submissions.add(instruction);
          return submissions.length == 1
              ? const GemmaEditResponse(
                  message: 'Which direction should I use?',
                  editActions: [
                    GemmaEditAction(
                      type: GemmaEditActionType.askClarifyingQuestion,
                      question: 'Should this be simpler or more advanced?',
                      choices: ['Simpler', 'More advanced'],
                    ),
                  ],
                )
              : const GemmaEditResponse(message: 'I will make it simpler.');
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

  testWidgets('GemmaEditPopup applies proposed edit card', (tester) async {
    var applied = false;
    await tester.pumpWidget(
      _host(
        onSubmitted: (_, _) async => const GemmaEditResponse(
          message: 'Gemma proposed an edit.',
          editActions: [
            GemmaEditAction(
              type: GemmaEditActionType.proposeEdit,
              targetId: 'fraction-highlight',
              targetType: GemmaEditTargetType.block,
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

  testWidgets('GemmaEditPopup retries failed submissions before success', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      _host(
        onSubmitted: (_, _) async {
          attempts += 1;
          if (attempts < 3) {
            throw Exception('temporary failure');
          }
          return const GemmaEditResponse(message: 'Done after retry.');
        },
      ),
    );

    await tester.enterText(find.byType(TextField), 'Try this.');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.near_me));
    await tester.pump(const Duration(milliseconds: 900));

    expect(attempts, 3);
    expect(find.text('I hit a snag. Trying again...'), findsOneWidget);
    expect(find.text('Still working on it. Trying again...'), findsOneWidget);
    expect(find.text('Done after retry.'), findsOneWidget);
  });

  testWidgets('GemmaEditPopup shows retry button after submit failure', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      _host(
        onSubmitted: (_, _) async {
          attempts += 1;
          throw Exception('temporary failure');
        },
      ),
    );

    await tester.enterText(find.byType(TextField), 'Try this.');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.near_me));
    await tester.pump(const Duration(milliseconds: 1500));

    expect(attempts, 4);
    expect(find.text('Retry'), findsOneWidget);
    expect(
      find.textContaining('Gemma tried again 3 times but could not finish.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(milliseconds: 1500));

    expect(attempts, 8);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('GemmaEditPopup shows retry button after apply failure', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      _host(
        onSubmitted: (_, _) async => const GemmaEditResponse(
          message: 'Gemma proposed an edit.',
          editActions: [
            GemmaEditAction(
              type: GemmaEditActionType.proposeEdit,
              targetId: 'fraction-highlight',
              targetType: GemmaEditTargetType.block,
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

    expect(attempts, 4);
    expect(find.text('Retry'), findsOneWidget);
    expect(
      find.textContaining(
        'Gemma tried again 3 times but could not apply the edit.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(milliseconds: 1500));

    expect(attempts, 8);
    expect(find.text('Retry'), findsOneWidget);
  });
}

Widget _host({
  required Future<GemmaEditResponse> Function(String, String?) onSubmitted,
  Future<void> Function(GemmaEditAction)? onApplyAction,
}) {
  return MaterialApp(
    home: Scaffold(
      body: GemmaEditPopup(
        target: const GemmaEditTarget(
          kind: GemmaEditTargetKind.block,
          label: 'Fractions',
          context: 'A fraction is a part of a whole.',
        ),
        onSubmitted: onSubmitted,
        onApplyAction: onApplyAction,
      ),
    ),
  );
}
