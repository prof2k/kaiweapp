import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_policy.dart';
import 'package:kaiwe/domain/models/ai_edit.dart';
import 'package:kaiwe/shared/widgets/ask_kaiwe_ai.dart';

void main() {
  testWidgets('shows one reply, scoped to a plain-text block title', (
    tester,
  ) async {
    final instructions = <String>[];
    await tester.pumpWidget(
      _host((instruction, _, _, history, _) async {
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
        (_, _, _, _, _) async => KaiweAiPanelReply(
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
        _host((_, _, _, _, _) async {
          attempts++;
          if (attempts == 1) throw StateError('Try again.');
          return const KaiweAiPanelReply(
            response: KaiweAiEditResponse(message: 'Ready.'),
          );
        }),
      );
      await _submit(tester, 'Try this.');
      _expectIdle(tester);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text('Try this.'), findsOneWidget);
      expect(find.text('Ready.'), findsOneWidget);
    },
  );

  testWidgets('stop cancels an edit and retains partial text while idle', (
    tester,
  ) async {
    late InferenceCancellationToken token;
    final finish = Completer<KaiweAiPanelReply>();
    await tester.pumpWidget(
      _host((_, _, cancellation, _, progress) {
        token = cancellation;
        progress((
          text: 'Draft edit',
          route: InferenceRoute.appleFoundationModels,
          continuingInCloud: false,
          done: false,
        ));
        return finish.future;
      }),
    );
    await tester.enterText(find.byType(TextField), 'Make this clearer.');
    await tester.tap(find.byTooltip('Send instruction'));
    await tester.pump();
    expect(find.text('Draft edit'), findsOneWidget);
    expect(find.text('On-device'), findsOneWidget);
    await tester.tap(find.byTooltip('Stop response'));
    await tester.pumpAndSettle();

    expect(token.isCancelled, isTrue);
    expect(find.text('Draft edit'), findsOneWidget);
    expect(find.text('Response stopped'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    _expectIdle(tester);
    finish.complete(
      const KaiweAiPanelReply(
        response: KaiweAiEditResponse(message: 'Late response'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Late response'), findsNothing);
  });

  testWidgets('recording stop failure releases the composer', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const recorder = MethodChannel('com.llfbandit.record/messages');
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final calls = <String>[];
    messenger.setMockMethodCallHandler(recorder, (call) async {
      calls.add(call.method);
      if (call.method == 'hasPermission') return true;
      if (call.method == 'stop') throw PlatformException(code: 'stop_failed');
      return null;
    });
    messenger.setMockMethodCallHandler(paths, (_) async => '/tmp');
    addTearDown(() {
      messenger.setMockMethodCallHandler(recorder, null);
      messenger.setMockMethodCallHandler(paths, null);
    });
    await tester.pumpWidget(
      _host((_, _, _, _, _) async {
        fail('A failed recording must not submit an edit.');
      }),
    );
    await tester.tap(find.byTooltip('Record voice note'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Recording voice note'), findsOneWidget);
    await tester.tap(find.byTooltip('Stop recording'));
    await tester.pumpAndSettle();

    expect(calls, containsAllInOrder(['start', 'stop', 'cancel', 'dispose']));
    expect(
      find.text('Could not record the voice note. Try again.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    _expectIdle(tester);
  });

  testWidgets('cloud-required failure opens Settings from the inline error', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host((_, _, _, _, _) async {
        throw const CloudInferenceRequiredException();
      }),
    );
    await _submit(tester, 'Edit this.');
    _expectIdle(tester);
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Test settings route'), findsOneWidget);
  });
}

Future<void> _submit(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.byTooltip('Send instruction'));
  await tester.pumpAndSettle();
}

void _expectIdle(WidgetTester tester) {
  expect(find.byTooltip('Stop response'), findsNothing);
  expect(find.byTooltip('Stop recording'), findsNothing);
  expect(
    tester
        .widget<IconButton>(
          find.byWidgetPredicate(
            (widget) =>
                widget is IconButton && widget.tooltip == 'Send instruction',
          ),
        )
        .onPressed,
    isNotNull,
  );
}

Widget _host(KaiweAiPanelSubmit submit) => MaterialApp(
  routes: {
    '/settings': (_) => const Scaffold(body: Text('Test settings route')),
  },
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
