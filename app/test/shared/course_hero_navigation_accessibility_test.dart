import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/shared/widgets/course_hero_header.dart';
import 'package:kaiwe/studio/models/studio_course.dart';

void main() {
  testWidgets('mode options expose selection and support keyboard changes', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var editMode = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return Center(
                child: ModeSegmentedControl(
                  editMode: editMode,
                  selectedForeground: const Color(0xFF245C46),
                  onChanged: (value) => setState(() => editMode = value),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();

    final preview = find.bySemanticsLabel('Preview');
    final edit = find.bySemanticsLabel('Edit');
    expect(
      tester.getSemantics(preview),
      isSemantics(
        label: 'Preview',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(edit),
      isSemantics(
        label: 'Edit',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasSelectedState: true,
        isSelected: false,
        hasTapAction: true,
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(find.byKey(const ValueKey('mode-focus:Preview')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(find.byKey(const ValueKey('mode-focus:Edit')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(editMode, isTrue);
    expect(_isSelected(tester, edit), ui.Tristate.isTrue);
    expect(_isSelected(tester, preview), ui.Tristate.isFalse);

    semantics.dispose();
  });

  testWidgets('hero tabs expose states and skip disabled tabs in traversal', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var activeTab = 'overview';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFF245C46),
          body: StatefulBuilder(
            builder: (context, setState) {
              return CourseHeroTabs(
                tabs: const [
                  CourseHeroTabData(
                    id: 'overview',
                    label: 'Overview',
                    icon: Icons.article_outlined,
                  ),
                  CourseHeroTabData(
                    id: 'modules',
                    label: 'Modules',
                    icon: Icons.view_module_outlined,
                    enabled: false,
                  ),
                  CourseHeroTabData(
                    id: 'review',
                    label: 'Review',
                    icon: Icons.rate_review_outlined,
                  ),
                ],
                activeTab: activeTab,
                onTabSelected: (value) => setState(() => activeTab = value),
              );
            },
          ),
        ),
      ),
    );

    final overview = find.bySemanticsLabel('Overview');
    final modules = find.bySemanticsLabel('Modules');
    expect(
      tester.getSemantics(overview),
      isSemantics(
        label: 'Overview',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(modules),
      isSemantics(
        label: 'Modules',
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
        hasSelectedState: true,
        isSelected: false,
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('hero-tab-focus:overview')),
      findsOneWidget,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(find.byKey(const ValueKey('hero-tab-focus:modules')), findsNothing);
    expect(find.byKey(const ValueKey('hero-tab-focus:review')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(activeTab, 'review');
    expect(
      _isSelected(tester, find.bySemanticsLabel('Review')),
      ui.Tristate.isTrue,
    );

    semantics.dispose();
  });

  testWidgets('collapsed hero removes hidden controls from traversal', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(1400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      KaiweScope(
        services: KaiweServices(),
        child: MaterialApp(
          home: Scaffold(
            body: CourseHeroHeader(
              course: const StudioCourse(
                subject: 'Computer Studies',
                title: 'Programming Basics',
                grade: 'JSS 3',
                curriculum: 'NERDC (Nigeria)',
                icon: 'assets/course_icons/ict_programming.svg',
                color: Color(0xFF2F5A6D),
              ),
              onBack: () {},
              tabs: const [
                CourseHeroTabData(
                  id: 'overview',
                  label: 'Overview',
                  icon: Icons.article_outlined,
                ),
              ],
              activeTab: 'overview',
              onToggleMode: (_) {},
              onTabSelected: (_) {},
              collapseProgress: 1,
              height: CourseHeroHeader.collapsedHeroHeight,
              showTopChrome: false,
              topChromeProgress: 0,
              topChromeLayoutProgress: 0,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Download'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final backFlags = tester
        .getSemantics(find.bySemanticsLabel('Back'))
        .getSemanticsData()
        .flagsCollection;
    expect(backFlags.isFocused, ui.Tristate.isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('hero-tab-focus:overview')),
      findsOneWidget,
    );

    semantics.dispose();
  });

  testWidgets('published course exposes one working Download action', (
    tester,
  ) async {
    var downloads = 0;
    await tester.binding.setSurfaceSize(const Size(1400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: Scaffold(
            body: CourseHeroHeader(
              course: const StudioCourse(
                subject: 'Computer Studies',
                title: 'Programming Basics',
                grade: 'JSS 3',
                curriculum: 'NERDC (Nigeria)',
                icon: 'assets/course_icons/ict_programming.svg',
                color: Color(0xFF2F5A6D),
                status: CourseStatus.published,
              ),
              onBack: () {},
              tabs: const [
                CourseHeroTabData(id: 'overview', label: 'Overview'),
              ],
              activeTab: 'overview',
              onToggleMode: (_) {},
              onTabSelected: (_) {},
              onDownload: () => downloads += 1,
              showTopChrome: false,
              topChromeProgress: 0,
              topChromeLayoutProgress: 0,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Share/Download'), findsNothing);
    expect(find.text('Download'), findsOneWidget);
    await tester.tap(find.text('Download'));
    await tester.pump();
    expect(downloads, 1);
  });
}

ui.Tristate _isSelected(WidgetTester tester, Finder finder) {
  return tester
      .getSemantics(finder)
      .getSemanticsData()
      .flagsCollection
      .isSelected;
}
