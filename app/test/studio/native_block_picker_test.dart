import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/ai/services/course_generation_service.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/data/repositories/draft_editor_progress_store.dart';
import 'package:kaiwe/data/repositories/learn_package_store.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/studio/models/studio_course.dart';
import 'package:kaiwe/studio/screens/draft_editor_screen.dart';

void main() {
  testWidgets('insert control opens the block picker and adds a quiz', (
    tester,
  ) async {
    await _pumpModuleEditor(tester);

    const paragraph =
        'When we share food, paper, or shapes into equal pieces, each piece can be described with a fraction.';
    await _bringIntoView(tester, find.text(paragraph));
    await tester.tap(find.text(paragraph));
    await tester.pump();
    final insert = find.byKey(const ValueKey('native-insert-block-2'));
    await _bringIntoView(tester, insert);
    await tester.tap(insert);
    await tester.pump();

    expect(
      find.byKey(const ValueKey('native-block-command-menu')),
      findsOneWidget,
    );
    expect(find.text('Text'), findsOneWidget);
    expect(find.text('Quiz question'), findsOneWidget);

    await tester.tap(find.text('Quiz question'));
    await _pumpUntil(
      tester,
      () => find
          .text('What should learners understand next?')
          .evaluate()
          .isNotEmpty,
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Add answer'), findsOneWidget);
    expect(_answerFields(), findsNWidgets(3));
    await _bringIntoView(tester, find.text('Add answer'));
    await tester.tap(find.text('Add answer'));
    await tester.pump();
    expect(_answerFields(), findsNWidgets(4));
    await _bringIntoView(tester, find.byTooltip('Remove answer').first);
    await tester.tap(find.byTooltip('Remove answer').first);
    await tester.pump();
    expect(_answerFields(), findsNWidgets(3));
  });

  testWidgets('slash command opens the same picker and changes block type', (
    tester,
  ) async {
    await _pumpModuleEditor(tester);
    const paragraph =
        'When we share food, paper, or shapes into equal pieces, each piece can be described with a fraction.';
    final paragraphText = find.text(paragraph);
    await _bringIntoView(tester, paragraphText);
    await tester.tap(paragraphText);
    await tester.pump(const Duration(milliseconds: 200));
    final editor = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.controller?.text == paragraph,
    );

    await tester.enterText(editor, '');
    await tester.pump();
    final empty = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.focusNode == null &&
          widget.controller?.text.isEmpty == true,
    );
    await tester.enterText(empty, '/qui');
    await tester.pump();

    expect(
      find.byKey(const ValueKey('native-block-command-menu')),
      findsOneWidget,
    );
    expect(find.text('Quiz question'), findsOneWidget);
    await tester.tap(find.text('Quiz question'));
    await _pumpUntil(
      tester,
      () => find
          .text('What should learners understand next?')
          .evaluate()
          .isNotEmpty,
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Add answer'), findsOneWidget);
  });

  testWidgets('keyboard edits flow through the document and undo and redo', (
    tester,
  ) async {
    await _pumpModuleEditor(tester);
    const original =
        'When we share food, paper, or shapes into equal pieces, each piece can be described with a fraction.';
    await _bringIntoView(tester, find.text(original));
    await tester.tap(find.text(original));
    await tester.pump();

    TextEditingController controller() {
      return tester
          .widget<EditableText>(
            find.byWidgetPredicate(
              (widget) => widget is EditableText && widget.focusNode.hasFocus,
            ),
          )
          .controller;
    }

    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump();
      await tester.pump();
    }

    controller().selection = const TextSelection.collapsed(
      offset: original.length,
    );
    await key(LogicalKeyboardKey.enter);
    expect(controller().text, isEmpty);
    await key(LogicalKeyboardKey.backspace);
    expect(controller().text, original);
    expect(controller().selection.baseOffset, original.length);

    await key(LogicalKeyboardKey.enter);
    tester.testTextInput.enterText('New example');
    await tester.pump();
    controller().selection = const TextSelection.collapsed(offset: 0);
    await key(LogicalKeyboardKey.backspace);
    expect(controller().text, '${original}New example');
    expect(controller().selection.baseOffset, original.length);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await key(LogicalKeyboardKey.keyZ);
    expect(controller().text, original);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await key(LogicalKeyboardKey.keyZ);
    expect(controller().text, '${original}New example');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);

    await key(LogicalKeyboardKey.enter);
    tester.testTextInput.enterText('- First item');
    await tester.pump();
    await tester.pump();
    expect(controller().text, 'First item');
    await key(LogicalKeyboardKey.enter);
    expect(controller().text, 'First item\n');
    await key(LogicalKeyboardKey.enter);
    expect(controller().text, isEmpty);
    await key(LogicalKeyboardKey.arrowUp);
    expect(controller().text, 'First item');

    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'scoped AI list edits show added and edited items, and Undo restores both',
    (tester) async {
      final sample = buildSampleFractionsPackage();
      final package = sample.copyWith(
        course: sample.course.copyWith(
          lessons: [
            sample.course.lessons.first.copyWith(
              blocks: const [
                LessonBlock(
                  id: 'h-Examples',
                  type: LessonBlockType.heading2,
                  title: 'Examples',
                ),
                LessonBlock(
                  id: 'l-Examples',
                  type: LessonBlockType.bulletList,
                  text: 'Share a cake.\nSplit some grapes.',
                ),
                LessonBlock(
                  id: 'h-Practice',
                  type: LessonBlockType.heading2,
                  title: 'Practice',
                ),
              ],
            ),
            ...sample.course.lessons.skip(1),
          ],
        ),
      );
      final client = _ListEditClient();
      await _pumpModuleEditor(tester, package: package, client: client);

      final heading = find.text('Examples');
      await _bringIntoView(tester, heading);
      await tester.tap(heading);
      await tester.pump();
      await tester.tap(find.byTooltip('Block actions'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(PopupMenuItem<String>, 'Edit with Kaiwe AI'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Editing: Examples'), findsOneWidget);

      final composer = find.widgetWithText(TextField, 'Ask Kaiwe AI…');
      Future<void> submit(String instruction) async {
        await tester.enterText(composer, instruction);
        await tester.tap(find.byTooltip('Send instruction'));
        await tester.pumpAndSettle();
      }

      await tester.enterText(composer, 'Add one more example to this section.');
      await tester.tap(find.byTooltip('Send instruction'));
      await tester.pumpAndSettle();
      final document = find.byKey(const ValueKey('lesson-document'));
      final newExample = find.descendant(
        of: document,
        matching: find.text('Compare equal slices of bread.'),
      );
      final practice = find.descendant(
        of: document,
        matching: find.text('Practice'),
      );
      expect(find.text('Added a bread'), findsOneWidget);
      expect(find.text('Cloud'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
      expect(newExample, findsNothing);
      client.finishFirstEdit.complete();
      await tester.pumpAndSettle();
      expect(find.text('Added a bread example.'), findsOneWidget);
      expect(find.text('Added a bread'), findsNothing);
      expect(find.descendant(of: document, matching: heading), findsOneWidget);
      expect(find.text('Share a cake.'), findsOneWidget);
      expect(newExample, findsOneWidget);
      expect(
        tester.getTopLeft(newExample).dy,
        lessThan(tester.getTopLeft(practice).dy),
      );
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(newExample, findsNothing);

      await submit('Add another classroom example.');
      expect(find.text('Retry'), findsOneWidget);
      expect(
        find.descendant(of: document, matching: find.text('Example 2')),
        findsNothing,
      );
      expect(
        find.descendant(of: document, matching: find.text('Share a cake.')),
        findsOneWidget,
      );

      await submit('Do something.');
      expect(find.text('Apply'), findsOneWidget);
      await submit('Yes, go ahead.');
      expect(
        client.lastRequest.context['recentConversation'].toString(),
        contains('Pending proposal content'),
      );
      expect(
        client.lastRequest.context['contextualTarget'].toString(),
        isNot(contains('Practice')),
      );

      expect(find.text('I updated the sharing examples.'), findsOneWidget);
      final edited = find.byKey(const ValueKey('ai-edited-item-l-Examples-0'));
      final added = find.byKey(const ValueKey('ai-added-item-l-Examples-2'));
      expect(edited, findsOneWidget);
      expect(added, findsOneWidget);
      expect(tester.getTopLeft(edited).dy, inInclusiveRange(80, 500));
      expect(
        find.text('Added 1 item · Edited 1 item · Examples'),
        findsOneWidget,
      );
      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(edited).dy, inInclusiveRange(80, 500));
      expect(edited, findsOneWidget);
      expect(added, findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(edited, findsNothing);
      expect(added, findsNothing);
      expect(find.text('Share a cake.'), findsOneWidget);
      expect(find.text('Split some grapes.'), findsOneWidget);
      expect(find.text('Divide a sandwich.'), findsNothing);
    },
  );

  testWidgets('dragging a gutter handle reorders blocks and autosaves', (
    tester,
  ) async {
    final sample = buildSampleFractionsPackage();
    final package = sample.copyWith(
      course: sample.course.copyWith(
        lessons: [
          sample.course.lessons.first.copyWith(
            blocks: const [
              LessonBlock(
                id: 'p-First',
                type: LessonBlockType.paragraph,
                text: 'First example',
              ),
              LessonBlock(
                id: 'p-Second',
                type: LessonBlockType.paragraph,
                text: 'Second example',
              ),
              LessonBlock(
                id: 'p-Third',
                type: LessonBlockType.paragraph,
                text: 'Third example',
              ),
            ],
          ),
          ...sample.course.lessons.skip(1),
        ],
      ),
    );
    final store = _DelayedLearnPackageStore([package]);
    await _pumpModuleEditor(tester, package: package, packageStore: store);
    final first = find.text('First example');
    final third = find.text('Third example');
    await _bringIntoView(tester, first);
    await tester.tap(first);
    await tester.pumpAndSettle();

    final handle = find.byTooltip('Drag to reorder');
    final start = tester.getCenter(handle);
    final end = Offset(start.dx, tester.getBottomLeft(third).dy + 52);
    final drag = await tester.startGesture(start);
    await drag.moveBy(const Offset(0, 16));
    await tester.pump();
    await drag.moveTo(end);
    await tester.pump(const Duration(milliseconds: 350));
    await drag.up();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      store.packages.single.course.lessons.first.blocks.map(
        (block) => block.id,
      ),
      ['p-Second', 'p-Third', 'p-First'],
    );
  });

  testWidgets('normal-speed typing coalesces into one autosave', (
    tester,
  ) async {
    final package = buildSampleFractionsPackage();
    final store = _DelayedLearnPackageStore([package]);
    await _pumpModuleEditor(tester, package: package, packageStore: store);

    const original =
        'When we share food, paper, or shapes into equal pieces, each piece can be described with a fraction.';
    const additions = [
      ' Rapid',
      ' Rapid typing',
      ' Rapid typing must',
      ' Rapid typing must remain',
      ' Rapid typing must remain fully',
      ' Rapid typing must remain fully responsive.',
    ];
    final finalDraft = '$original${additions.last}';
    final paragraph = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.controller?.text == original,
    );
    await _bringIntoView(tester, find.text(original));
    await tester.tap(find.text(original));
    await tester.pump();
    final controller = tester.widget<TextField>(paragraph).controller!;

    for (final addition in additions) {
      final liveParagraph = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && identical(widget.controller, controller),
      );
      await tester.enterText(liveParagraph, '$original$addition');
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.controller?.text == finalDraft,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    expect(store.saveCalls, 0);

    await tester.pump(const Duration(milliseconds: 300));
    expect(store.saveCalls, 1);
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.controller?.text == finalDraft,
      ),
      findsOneWidget,
    );
    expect(
      store.packages.single.course.lessons.first.blocks.last.text,
      finalDraft,
    );
  });

  testWidgets('restored modules remain reviewable with stale progress', (
    tester,
  ) async {
    await _pumpModuleEditor(tester, completedModuleCount: 0);

    const secondLessonText =
        'Have you ever shared a banana, an orange, or a biscuit with someone? When you cut something into two or more equal pieces, each piece is called a fraction.';
    final secondLessonTitle = find.text('What is a fraction?');
    await _bringIntoView(tester, secondLessonTitle);
    expect(find.text(secondLessonText), findsNothing);

    await tester.tap(find.byKey(const ValueKey('module-review:1')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(secondLessonText), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Finder _answerFields() {
  return find.byWidgetPredicate(
    (widget) =>
        widget is TextField && widget.decoration?.hintText == 'Answer option',
  );
}

Future<void> _pumpModuleEditor(
  WidgetTester tester, {
  LearnPackage? package,
  LearnPackageStore? packageStore,
  int? completedModuleCount,
  InferenceClient? client,
}) async {
  await tester.binding.setSurfaceSize(const Size(1400, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final activePackage = package ?? buildSampleFractionsPackage();
  final lessonPlan = CourseLessonPlan.fromCourseDraft(activePackage.course);
  final progressStore = MemoryDraftEditorProgressStore({
    activePackage.manifest.packageId: DraftEditorProgress(
      packageId: activePackage.manifest.packageId,
      currentStep: 4,
      maxUnlockedStep: 6,
      completedSteps: const {1, 2, 3},
      completedModuleCount:
          completedModuleCount ?? activePackage.course.lessons.length,
      lessonPlanJson: lessonPlan.json,
      lessonPlanStatus: DraftLessonPlanStatus.ready,
    ),
  });
  await tester.pumpWidget(
    MaterialApp(
      home: KaiweScope(
        services: KaiweServices(
          draftEditorProgressStore: progressStore,
          learnPackageStore: packageStore,
          inferenceRouter: client == null
              ? null
              : InferenceRouter(clients: [client]),
        ),
        child: DraftEditorScreen(
          course: StudioCourse.fromLearnPackage(activePackage),
          package: activePackage,
        ),
      ),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 20; i++) {
    if (condition()) return;
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(condition(), isTrue);
}

Future<void> _bringIntoView(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 8; i++) {
    final rect = tester.getRect(target);
    if (rect.top >= 260 && rect.bottom <= 940) return;
    await tester.drag(
      find.byType(CustomScrollView).first,
      Offset(0, rect.top > 940 ? -400 : 400),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  final rect = tester.getRect(target);
  expect(rect.top, greaterThanOrEqualTo(260));
  expect(rect.bottom, lessThanOrEqualTo(940));
}

class _DelayedLearnPackageStore implements LearnPackageStore {
  _DelayedLearnPackageStore(List<LearnPackage> packages)
    : packages = List.of(packages);

  List<LearnPackage> packages;
  int saveCalls = 0;

  @override
  List<LearnPackage> loadPackages() => List.of(packages);

  @override
  Set<String> loadHiddenSamplePackageIds() => const {};

  @override
  Future<void> saveHiddenSamplePackageIds(Set<String> packageIds) async {}

  @override
  Future<void> savePackages(List<LearnPackage> nextPackages) async {
    saveCalls++;
    await Future<void>.delayed(const Duration(milliseconds: 250));
    packages = List.of(nextPackages);
  }
}

class _ListEditClient implements InferenceClient {
  late InferenceRequest lastRequest;
  final finishFirstEdit = Completer<void>();
  static const _replacement =
      'Share a cake in quarters.\nSplit some grapes.\nDivide a sandwich.';

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) async {
    lastRequest = request;
    if (request.prompt.contains('Add another classroom example.')) {
      return InferenceResponse(
        route: route,
        text: '',
        structured: const {
          'message': 'Added a second example.',
          'summary': 'Sharing examples',
          'actions': [
            {
              'action': 'insert_after',
              'targetId': 'h-Examples',
              'content': '# Example 2\n\nShare a cake.\nSplit some grapes.',
            },
          ],
        },
      );
    }
    if (request.prompt.contains('Add one more example to this section.')) {
      return InferenceResponse(
        route: route,
        text: '',
        structured: const {
          'message': 'Added a bread example.',
          'summary': 'Sharing examples',
          'actions': [
            {
              'action': 'apply_edit',
              'targetType': 'block',
              'targetId': 'h-Examples',
              'replacementText':
                  'Share a cake.\nSplit some grapes.\n\nCompare equal slices of bread.',
            },
          ],
        },
      );
    }
    final confirm = request.prompt.contains('Yes, go ahead.');
    return InferenceResponse(
      route: route,
      text: '',
      structured: {
        'message': confirm
            ? 'I updated the sharing examples.'
            : 'I can clarify the cake example and add one about a sandwich.',
        'summary': 'Sharing examples',
        'actions': [
          {
            'action': confirm ? 'apply_edit' : 'propose_edit',
            'targetType': 'block',
            'targetId': 'l-Examples',
            (confirm ? 'replacementText' : 'proposedText'): _replacement,
          },
        ],
      },
    );
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    final response = await complete(request);
    if (request.prompt.contains('Add one more example to this section.')) {
      const partial = '{"message":"Added a bread';
      yield InferenceStreamChunk(
        route: route,
        textDelta: partial,
        accumulatedText: partial,
      );
      await finishFirstEdit.future;
    }
    yield InferenceStreamChunk(
      route: route,
      textDelta: '',
      accumulatedText: jsonEncode(response.structured),
      structured: response.structured,
      done: true,
    );
  }
}
