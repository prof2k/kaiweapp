import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/shared/widgets/ask_kaiwe_ai.dart';

void main() {
  testWidgets(
    'panel keeps prior turns and renders Kaiwe AI Markdown in bubbles',
    (tester) async {
      var responseNumber = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 420,
              height: 760,
              child: AskKaiweAiBar.panel(
                onSubmitted: (_, _, _) async {
                  responseNumber += 1;
                  return responseNumber == 1
                      ? const InferenceResponse(
                          route: InferenceRoute.appleFoundationModels,
                          text: 'The **first answer** stays here.',
                        )
                      : const InferenceResponse(
                          route: InferenceRoute.firebaseAI,
                          text: 'The **second answer** is added below it.',
                        );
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
      expect(find.text('On-device'), findsOneWidget);
      expect(find.text('Cloud'), findsOneWidget);
      expect(find.textContaining('first answer'), findsOneWidget);
      expect(find.textContaining('second answer'), findsOneWidget);
    },
  );

  testWidgets('AskKaiweAiBar shows retry button after final failure', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AskKaiweAiBar(
            onSubmitted: (_, _, _) async {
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

  testWidgets('tutor replaces its partial bubble when cloud takes over', (
    tester,
  ) async {
    final finish = Completer<InferenceResponse>();
    late ValueChanged<InferenceProgress> emit;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AskKaiweAiBar.panel(
            onSubmitted: (_, _, onProgress) {
              emit = onProgress;
              return finish.future;
            },
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Explain this.');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pump();
    emit((
      text: 'Local partial',
      route: InferenceRoute.appleFoundationModels,
      continuingInCloud: false,
      done: false,
    ));
    await tester.pump();
    expect(find.text('Local partial'), findsOneWidget);
    expect(find.text('On-device'), findsOneWidget);
    emit((
      text: '',
      route: InferenceRoute.firebaseAI,
      continuingInCloud: true,
      done: false,
    ));
    await tester.pump();
    expect(find.text('Local partial'), findsOneWidget);
    expect(find.text('Continuing in the cloud…'), findsOneWidget);
    emit((
      text: 'Cloud partial',
      route: InferenceRoute.firebaseAI,
      continuingInCloud: false,
      done: false,
    ));
    await tester.pump();
    expect(find.text('Local partial'), findsNothing);
    expect(find.text('On-device'), findsNothing);
    expect(find.text('Cloud partial'), findsOneWidget);
    expect(find.text('Cloud'), findsOneWidget);
    finish.complete(
      const InferenceResponse(
        route: InferenceRoute.firebaseAI,
        text: 'Cloud partial answer',
      ),
    );
    await tester.pump();
    expect(find.text('Cloud partial'), findsNothing);
    expect(find.text('Cloud partial answer'), findsOneWidget);
    expect(find.text('Cloud'), findsOneWidget);
  });
}
