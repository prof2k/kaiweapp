import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/kaiwe_app.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile_store.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/playground/screens/playground_screen.dart';
import 'package:kaiwe/studio/screens/create_course_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Studio and Playground core actions survive enlarged text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      KaiweApp(services: _servicesFor(KaiweUserRole.teacher)),
    );
    await tester.pump();

    final studioAction = find.bySemanticsLabel('Create course');
    expect(studioAction, findsOneWidget);
    expect(
      MediaQuery.textScalerOf(tester.element(find.text('Courses'))).scale(16),
      32,
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      KaiweApp(services: _servicesFor(KaiweUserRole.pupil)),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Import .learn'), findsOneWidget);
    expect(find.text('Import a .learn course to begin.'), findsOneWidget);
    expect(
      MediaQuery.textScalerOf(
        tester.element(find.text('My Lessons')),
      ).scale(16),
      32,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Studio create action is named and keyboard reachable', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      KaiweApp(services: _servicesFor(KaiweUserRole.teacher)),
    );
    await tester.pump();

    final createCourse = find.bySemanticsLabel('Create course');
    expect(
      tester.getSemantics(createCourse),
      isSemantics(
        label: 'Create course',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );

    await _focusWithTab(tester, createCourse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.byType(CreateCourseScreen), findsOneWidget);
    semantics.dispose();
  });

  testWidgets(
    'Playground actions have semantics and course opens by keyboard',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        KaiweApp(
          services: _servicesFor(
            KaiweUserRole.pupil,
            includeSampleCourse: true,
          ),
        ),
      );
      await tester.pump();

      final importLearn = find.bySemanticsLabel('Import .learn');
      final importSemantics = tester
          .getSemantics(importLearn)
          .getSemanticsData();
      expect(importSemantics.label, 'Import .learn');
      expect(importSemantics.hasAction(ui.SemanticsAction.tap), isTrue);
      expect(importSemantics.hasAction(ui.SemanticsAction.focus), isTrue);
      await _focusWithTab(tester, importLearn);

      final fractionsCourse = find.bySemanticsLabel(RegExp(r'Fractions'));
      final fractionsSemantics = tester.getSemantics(fractionsCourse);
      expect(
        fractionsSemantics.getSemanticsData().label,
        contains('Fractions'),
      );
      expect(
        fractionsSemantics.getSemanticsData().hasAction(ui.SemanticsAction.tap),
        isTrue,
      );
      expect(
        fractionsSemantics.getSemanticsData().hasAction(
          ui.SemanticsAction.focus,
        ),
        isTrue,
      );
      await _focusWithTab(tester, fractionsCourse);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.byType(StudentCourseScreen), findsOneWidget);
      semantics.dispose();
    },
  );
}

KaiweServices _servicesFor(
  KaiweUserRole role, {
  bool includeSampleCourse = false,
}) {
  return KaiweServices(
    userProfileStore: MemoryUserProfileStore(
      KaiweUserProfile(
        firstName: role == KaiweUserRole.teacher ? 'Nene' : 'Ayo',
        lastName: role == KaiweUserRole.teacher ? 'Ade' : 'Bello',
        role: role,
      ),
    ),
    samplePackages: includeSampleCourse
        ? [buildSampleFractionsPackage()]
        : const [],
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
  fail('Could not focus the requested action with the keyboard.');
}
