import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/kaiwe_app.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile_store.dart';
import 'package:kaiwe/studio/screens/create_course_screen.dart';
import 'package:kaiwe/studio/screens/draft_editor_screen.dart';

void main() {
  testWidgets(
    'core course actions are named buttons with keyboard activation',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final services = KaiweServices(
        userProfileStore: MemoryUserProfileStore(
          const KaiweUserProfile(
            firstName: 'Nene',
            lastName: 'Ade',
            role: KaiweUserRole.teacher,
          ),
        ),
      );
      await tester.pumpWidget(KaiweApp(services: services));

      final createButton = find.bySemanticsLabel('Create course');
      expect(createButton, findsOneWidget);
      expect(find.byTooltip('Create course'), findsOneWidget);
      expect(
        tester.getSemantics(createButton),
        isSemantics(
          label: 'Create course',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );

      await _focusWithTab(tester, createButton);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.byType(CreateCourseScreen), findsOneWidget);
      final commitButton = find.bySemanticsLabel('Create and open course');
      expect(commitButton, findsOneWidget);
      expect(find.byTooltip('Create and open course'), findsOneWidget);
      expect(
        tester.getSemantics(commitButton),
        isSemantics(
          label: 'Create and open course',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );

      await tester.enterText(find.byType(TextField).first, 'Keyboard Course');
      await _focusWithTab(tester, commitButton);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(DraftEditorScreen), findsOneWidget);
      expect(
        services.repository.userPackages.single.course.title,
        'Keyboard Course',
      );
      semantics.dispose();
    },
  );
}

Future<void> _focusWithTab(WidgetTester tester, Finder target) async {
  for (var attempt = 0; attempt < 30; attempt += 1) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final flags = tester
        .getSemantics(target)
        .getSemanticsData()
        .flagsCollection;
    if (flags.isFocused == ui.Tristate.isTrue) return;
  }
  fail('Could not focus the requested control with the keyboard.');
}
