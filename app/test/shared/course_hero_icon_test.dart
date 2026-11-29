import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/shared/widgets/course_hero_header.dart';
import 'package:kaiwe/studio/models/studio_course.dart';

void main() {
  testWidgets('course hero icon is tappable in edit mode', (tester) async {
    var tapped = false;
    await tester.binding.setSurfaceSize(const Size(1280, 720));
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
                CourseHeroTabData(id: 'overview', label: 'Overview'),
              ],
              activeTab: 'overview',
              editMode: true,
              draft: true,
              onIconTap: () => tapped = true,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('course-hero-icon')));
    await tester.pump();

    expect(tapped, isTrue);
  });
}
