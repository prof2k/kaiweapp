import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/playground/screens/playground_screen.dart';
import 'package:kaiwe/shared/widgets/ask_kaiwe_ai.dart';
import 'package:kaiwe/shared/widgets/course_hero_header.dart';
import 'package:kaiwe/shared/widgets/kaiwe_lesson_content.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final size in const [
    Size(360, 800),
    Size(390, 844),
    Size(430, 932),
    Size(820, 1180),
  ]) {
    testWidgets('student course and lesson fit at ${size.width}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final keyboard = ValueNotifier<double>(0);
      addTearDown(keyboard.dispose);
      final services = KaiweServices(
        inferenceRouter: const InferenceRouter(clients: []),
      );
      final sample = buildSampleFractionsPackage();
      final package = sample.copyWith(
        course: sample.course.copyWith(title: 'Fractions and equal shares'),
      );
      await tester.pumpWidget(
        KaiweScope(
          services: services,
          child: MaterialApp(
            builder: (context, child) => ValueListenableBuilder<double>(
              valueListenable: keyboard,
              child: child,
              builder: (context, inset, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(1.3),
                  padding: EdgeInsets.only(
                    top: 47,
                    bottom: inset == 0 ? 34 : 0,
                  ),
                  viewPadding: const EdgeInsets.only(top: 47, bottom: 34),
                  viewInsets: EdgeInsets.only(bottom: inset),
                ),
                child: child!,
              ),
            ),
            home: StudentCourseScreen(package: package),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final hero = find.byType(CourseHeroHeader);
      final expandedHeroHeight = tester.getSize(hero).height;
      final courseScroll = find.byType(CustomScrollView);
      await tester.drag(courseScroll, const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(hero).height, lessThan(expandedHeroHeight));
      expect(find.text('0%').hitTestable(), findsOneWidget);
      await tester.drag(courseScroll, const Offset(0, 900));
      await tester.pumpAndSettle();

      final start = find.byKey(const ValueKey('playground-continue'));
      await Scrollable.ensureVisible(tester.element(start), alignment: .5);
      await tester.pumpAndSettle();
      expect(start.hitTestable(), findsOneWidget);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(find.byType(StudentLessonScreen), findsOneWidget);
      expect(tester.getSize(hero).height, lessThan(expandedHeroHeight));
      expect(find.text('Today').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (final label in [
        'I understand',
        'Next: Quiz',
        'Start',
        'I understand',
        'Next: Quiz',
      ]) {
        if (size.width == 390 && label == 'Next: Quiz') {
          for (final heading in [
            'Notes',
            'Summary',
            'Do you have a question?',
          ]) {
            expect(
              find.byWidgetPredicate(
                (widget) =>
                    widget is Text &&
                    widget.data == heading &&
                    widget.style == KaiweLessonTypography.section,
              ),
              findsOneWidget,
            );
          }
          expect(find.byType(EditableText), findsNothing);
          expect(tester.testTextInput.isVisible, isFalse);
          final prompt = find.text('Ask Fyre about this lesson…');
          await Scrollable.ensureVisible(tester.element(prompt), alignment: .5);
          await tester.pumpAndSettle();
          await tester.tap(prompt);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.byTooltip('Close Fyre'), findsOneWidget);
          final card = tester.getRect(find.byType(AskKaiweAiBar));
          expect(card.left, 16);
          expect(card.right, 390 - 16);
          expect(card.top, greaterThanOrEqualTo(47 + 16));
          expect(card.bottom, 844 - 34 - 16);
          final input = tester.widget<EditableText>(find.byType(EditableText));
          expect(input.focusNode.hasFocus, isFalse);
          expect(tester.testTextInput.isVisible, isFalse);
          await tester.tap(find.byTooltip('Close Fyre'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
        }
        final action = find.text(label);
        await Scrollable.ensureVisible(tester.element(action), alignment: .5);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 650));
        await tester.pump();
        await Scrollable.ensureVisible(tester.element(action), alignment: .45);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pump();
        expect(
          action.hitTestable(),
          findsOneWidget,
          reason: '$label at ${tester.getRect(action)}',
        );
        await tester.tap(action);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 650));
        await tester.pump();
      }

      final lessonScroll = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      lessonScroll.jumpTo(0);
      await tester.pumpAndSettle();
      final lessonHeaderHeight = tester.getSize(hero).height;
      lessonScroll.jumpTo(16);
      await tester.pumpAndSettle();
      expect(tester.getSize(hero).height, lessThan(lessonHeaderHeight));
      lessonScroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(tester.getSize(hero).height, lessonHeaderHeight);

      if (size.width == 360) {
        final moduleRail = find.byWidgetPredicate(
          (widget) =>
              widget is ListView && widget.scrollDirection == Axis.horizontal,
        );
        final scrollable = find.descendant(
          of: moduleRail,
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scrollable).position;
        await tester.ensureVisible(moduleRail);
        await tester.pumpAndSettle();
        await tester.drag(moduleRail, const Offset(-220, 0));
        await tester.pumpAndSettle();
        expect(position.pixels, greaterThan(0));
      }

      final choice = find.byKey(
        const ValueKey('playground-choice:question-fraction-meaning:0'),
      );
      await Scrollable.ensureVisible(tester.element(choice), alignment: .5);
      await tester.pumpAndSettle();
      expect(choice.hitTestable(), findsOneWidget);
      expect(tester.getSize(choice).height, greaterThanOrEqualTo(44));
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('playground-feedback:question-fraction-meaning'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      final check = find.widgetWithText(KaiweActionButton, 'Check');
      await Scrollable.ensureVisible(tester.element(check), alignment: .5);
      await tester.pumpAndSettle();
      expect(check.hitTestable(), findsOneWidget);
      expect(tester.getSize(check).height, greaterThanOrEqualTo(44));

      await tester.tap(find.byTooltip('Ask Fyre'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byTooltip('Close Fyre'), findsOneWidget);
      final composer = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'Ask for a hint...',
      );
      expect(composer.hitTestable(), findsOneWidget);
      await tester.tap(composer);
      keyboard.value = 300;
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        tester.getBottomLeft(composer).dy,
        lessThanOrEqualTo(size.height - 300),
      );
      expect(tester.takeException(), isNull);
      if (size.width == 390) {
        final emptyState = find.textContaining('Stuck or curious?');
        await tester.tap(emptyState);
        await tester.pump();
        expect(
          tester
              .widget<EditableText>(
                find.descendant(
                  of: composer,
                  matching: find.byType(EditableText),
                ),
              )
              .focusNode
              .hasFocus,
          isFalse,
        );
        await tester.enterText(composer, 'Can you explain the example?');
        await tester.tap(find.byIcon(Icons.arrow_upward));
        await tester.pump(const Duration(milliseconds: 250));
      }
      keyboard.value = 0;
      await tester.tap(find.byTooltip('Close Fyre'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byTooltip('Close Fyre'), findsNothing);
      if (size.width == 390) {
        await tester.tap(find.byTooltip('Ask Fyre'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Can you explain the example?'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
