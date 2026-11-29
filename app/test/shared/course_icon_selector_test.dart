import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/mastery_rule.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/shared/course_icons/course_icon_selector.dart';

void main() {
  test('selects math icons from math metadata', () {
    final package = buildSampleFractionsPackage(
      title: 'Linear Algebra and Fractions',
      subject: 'Mathematics',
      grade: 'JSS 2',
    );

    final icon = CourseIconSelector.selectForCourse(package.course);

    expect(icon.id, contains('math'));
  });

  test('selects biology or science icons from biology metadata', () {
    final package = buildSampleFractionsPackage(
      title: 'Cells and DNA',
      subject: 'Biology',
      grade: 'SS 1',
    );

    final icon = CourseIconSelector.selectForCourse(package.course);

    expect(icon.id, anyOf(contains('biology'), contains('science')));
  });

  test('selects geography icons from map and earth metadata', () {
    final package = buildSampleFractionsPackage(
      title: 'Earth, Maps, and Location',
      subject: 'Geography',
      grade: 'SS 2',
    );

    final icon = CourseIconSelector.selectForCourse(package.course);

    expect(icon.id, contains('geography'));
  });

  test('selects English icons from literature metadata', () {
    final package = buildSampleFractionsPackage(
      title: 'Reading Literature',
      subject: 'Literature in English',
      grade: 'SS 1',
    );

    final icon = CourseIconSelector.selectForCourse(package.course);

    expect(icon.id, anyOf(contains('english'), contains('language')));
  });

  test('selects ICT icons from computer studies metadata', () {
    final package = buildSampleFractionsPackage(
      title: 'Programming Basics',
      subject: 'Computer Studies',
      grade: 'JSS 3',
    );

    final icon = CourseIconSelector.selectForCourse(package.course);

    expect(icon.id, contains('ict'));
  });

  test('manual override wins over automatic selection', () {
    final package = buildSampleFractionsPackage(
      title: 'Programming Basics',
      subject: 'Computer Studies',
    );
    final course = package.course.copyWith(
      iconId: 'english_book',
      iconAssetPath: 'assets/course_icons/english_book.svg',
      iconManualOverride: true,
    );

    final icon = CourseIconSelector.resolve(course);

    expect(icon.id, 'english_book');
    expect(icon.manualOverride, isTrue);
  });

  test('non-manual persisted icons are refreshed from metadata', () {
    final course =
        buildSampleFractionsPackage(
          title: 'Computer Hardware and GSM Repairs',
          subject: 'Computer Hardware and GSM Repairs',
          grade: 'SS 1',
        ).course.copyWith(
          iconId: 'primary_basic_science_tech',
          iconAssetPath: 'assets/course_icons/primary_basic_science_tech.svg',
          iconManualOverride: false,
        );

    final icon = CourseIconSelector.resolve(course);

    expect(icon.id, 'hardware_repairs');
    expect(icon.manualOverride, isFalse);
  });

  test('display colors keep enough saturation for course cards', () {
    final course = buildSampleFractionsPackage(
      title: 'Electronics',
      subject: 'Computer Hardware and GSM Repairs',
      grade: 'SS 1',
    ).course;

    final icon = CourseIconSelector.selectForCourse(course);
    final hsl = HSLColor.fromColor(icon.darkAccentColor);

    expect(icon.id, 'hardware_repairs');
    expect(hsl.saturation, greaterThanOrEqualTo(.58));
  });

  test('selects trade icons from vocational metadata', () {
    final package = buildSampleFractionsPackage(
      title: 'Solar Photovoltaic Installation and Maintenance',
      subject: 'Solar Photovoltaic Installation and Maintenance',
      grade: 'JSS 2',
    );

    final icon = CourseIconSelector.selectForCourse(package.course);

    expect(icon.id, 'solar_panel');
  });

  test('selects national values icons from citizenship metadata', () {
    final package = buildSampleFractionsPackage(
      title: 'Citizenship and Heritage Studies',
      subject: 'Citizenship and Heritage Studies',
      grade: 'SS 1',
    );

    final icon = CourseIconSelector.selectForCourse(package.course);

    expect(icon.id, anyOf(contains('citizenship'), contains('civic')));
  });

  test('uses English discussion icon as the broad fallback default', () {
    const course = CourseDraft(
      id: 'blank',
      title: '',
      subject: '',
      grade: 'Primary 1',
      curriculum: '',
      language: '',
      overview: '',
      objectives: [],
      lessons: [],
      masteryRule: MasteryRule(threshold: .8, requiredCorrectAnswers: 1),
      tutorGoals: [],
    );

    final icon = CourseIconSelector.selectForCourse(course);

    expect(icon.id, 'english_discussion');
  });

  test('uses rich display colors instead of dull extracted icon colors', () {
    final package = buildSampleFractionsPackage(
      title: 'Art Class',
      subject: 'Cultural and Creative Arts (CCA)',
      grade: 'Primary 4',
    );

    final icon = CourseIconSelector.selectForCourse(package.course);
    final hsl = HSLColor.fromColor(icon.darkAccentColor);

    expect(icon.id, 'visual_arts');
    expect(hsl.saturation, greaterThanOrEqualTo(.56));
  });

  test('refreshes persisted dull colors through the display palette', () {
    final course = buildSampleFractionsPackage().course.copyWith(
      iconId: 'visual_arts',
      iconAssetPath: 'assets/course_icons/visual_arts.svg',
      accentColorHex: '#D3D9F2',
      darkAccentColorHex: '#818D9F',
      iconManualOverride: true,
    );

    final icon = CourseIconSelector.resolve(course);
    final hsl = HSLColor.fromColor(icon.darkAccentColor);

    expect(icon.id, 'visual_arts');
    expect(hsl.saturation, greaterThanOrEqualTo(.56));
    expect(icon.manualOverride, isTrue);
  });
}
