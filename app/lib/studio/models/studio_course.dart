import 'package:flutter/material.dart';

import '../../domain/models/learn_package.dart';
import '../../shared/course_icons/course_icon_selector.dart';

class StudioCourse {
  const StudioCourse({
    required this.subject,
    required this.title,
    required this.grade,
    required this.curriculum,
    required this.icon,
    required this.color,
    this.status,
    this.updates,
    this.completion = 0.2,
    this.modules = 12,
    this.students = 22,
    this.performance = 'A+',
  });

  final String subject;
  final String title;
  final String grade;
  final String curriculum;
  final String icon;
  final Color color;
  final CourseStatus? status;
  final String? updates;
  final double completion;
  final int modules;
  final int students;
  final String performance;

  factory StudioCourse.fromLearnPackage(LearnPackage package) {
    final course = package.course;
    final icon = CourseIconSelector.resolve(course);
    return StudioCourse(
      subject: course.subject,
      title: course.title,
      grade: course.grade,
      curriculum: course.curriculum,
      icon: icon.assetPath,
      color: icon.darkAccentColor,
      status: switch (package.manifest.status) {
        LearnPackageStatus.published => CourseStatus.published,
        LearnPackageStatus.sample => CourseStatus.sample,
        LearnPackageStatus.draft => CourseStatus.draft,
      },
      modules: course.lessons.length,
    );
  }
}

enum CourseStatus { draft, published, sample, inProgress }
