import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/studio/models/studio_course.dart';

void main() {
  test('uses dynamic English course image and matching background', () {
    final package = buildSampleFractionsPackage(
      title: 'Reading Comprehension',
      subject: 'English Language',
      grade: 'Primary 4',
      curriculum: 'NERDC (Nigeria)',
    );

    final course = StudioCourse.fromLearnPackage(package);

    expect(course.icon, startsWith('assets/course_icons/'));
    expect(course.color, isA<Color>());
  });

  test('maps published learn packages to published studio courses', () {
    final package = buildSampleFractionsPackage(
      title: 'Reading Comprehension',
      subject: 'English Language',
      grade: 'Primary 4',
      curriculum: 'NERDC (Nigeria)',
    );

    final course = StudioCourse.fromLearnPackage(
      package.copyWith(
        manifest: package.manifest.copyWith(
          status: LearnPackageStatus.published,
        ),
      ),
    );

    expect(course.status, CourseStatus.published);
  });

  test('maps sample learn packages to sample studio courses', () {
    final package = buildSampleFractionsPackage(
      title: 'Reading Comprehension',
      subject: 'English Language',
      grade: 'Primary 4',
      curriculum: 'NERDC (Nigeria)',
    );

    final course = StudioCourse.fromLearnPackage(
      package.copyWith(
        manifest: package.manifest.copyWith(status: LearnPackageStatus.sample),
      ),
    );

    expect(course.status, CourseStatus.sample);
  });
}
