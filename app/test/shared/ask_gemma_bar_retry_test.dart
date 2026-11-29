import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:kaiwe/shared/widgets/ask_gemma.dart';

void main() {
  testWidgets('panel keeps prior turns and renders Gemma Markdown in bubbles', (
    tester,
  ) async {
    var responseNumber = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 420,
            height: 760,
            child: AskGemmaBar.panel(
              onSubmitted: (_) async {
                responseNumber += 1;
                return responseNumber == 1
                    ? 'The **first answer** stays here.'
                    : 'The **second answer** is added below it.';
              },
            ),
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'First question');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextField), 'Second question');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('First question'), findsOneWidget);
    expect(find.text('Second question'), findsOneWidget);
    expect(find.byType(GptMarkdown), findsNWidgets(2));
    expect(find.textContaining('first answer'), findsOneWidget);
    expect(find.textContaining('second answer'), findsOneWidget);
  });

  testWidgets('AskGemmaBar retries failed submissions before success', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AskGemmaBar(
            onSubmitted: (_) async {
              attempts += 1;
              if (attempts < 3) {
                throw Exception('temporary failure');
              }
              return 'Done after retry.';
            },
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Try this.');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump(const Duration(milliseconds: 900));

    expect(attempts, 3);
    expect(find.textContaining('Done after retry.'), findsOneWidget);
  });

  testWidgets('AskGemmaBar shows retry button after final failure', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AskGemmaBar(
            onSubmitted: (_) async {
              attempts += 1;
              throw Exception('temporary failure');
            },
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Try this.');
    await tester.tap(find.byIcon(Icons.arrow_upward));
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
}
