class StudentProgressReport {
  const StudentProgressReport({
    required this.learnerName,
    required this.learnerProfileRole,
    required this.packageId,
    required this.courseId,
    required this.packageVersion,
    required this.contentFingerprint,
    required this.courseTitle,
    required this.subject,
    required this.grade,
    required this.curriculum,
    required this.generatedAt,
    required this.lastRecordedActivityAt,
    required this.totalLessons,
    required this.completedLessons,
    required this.totalPracticeBlocks,
    required this.completedPracticeBlocks,
    required this.waivedPracticeBlocks,
    required this.gemmaHelpInteractions,
    required this.lessons,
  });

  final String? learnerName;
  final String? learnerProfileRole;
  final String packageId;
  final String courseId;
  final String packageVersion;
  final String contentFingerprint;
  final String courseTitle;
  final String subject;
  final String grade;
  final String curriculum;
  final DateTime generatedAt;
  final DateTime? lastRecordedActivityAt;
  final int totalLessons;
  final int completedLessons;
  final int totalPracticeBlocks;
  final int completedPracticeBlocks;
  final int waivedPracticeBlocks;
  final int gemmaHelpInteractions;
  final List<StudentLessonProgressReport> lessons;

  int get totalQuizzes =>
      lessons.fold(0, (total, lesson) => total + lesson.quizzes.length);

  int get assessedQuizzes => lessons.fold(
    0,
    (total, lesson) =>
        total + lesson.quizzes.where((quiz) => quiz.correct != null).length,
  );

  int get correctQuizzes => lessons.fold(
    0,
    (total, lesson) =>
        total + lesson.quizzes.where((quiz) => quiz.correct == true).length,
  );
}

class StudentLessonProgressReport {
  const StudentLessonProgressReport({
    required this.lessonNumber,
    required this.title,
    required this.completed,
    required this.understood,
    required this.totalPracticeBlocks,
    required this.completedPracticeBlocks,
    required this.waivedPracticeBlocks,
    required this.correctPracticeBlocks,
    required this.gemmaHelpInteractions,
    required this.lastRecordedActivityAt,
    required this.quizzes,
  });

  final int lessonNumber;
  final String title;
  final bool completed;
  final bool understood;
  final int totalPracticeBlocks;
  final int completedPracticeBlocks;
  final int waivedPracticeBlocks;
  final int correctPracticeBlocks;
  final int gemmaHelpInteractions;
  final DateTime? lastRecordedActivityAt;
  final List<StudentQuizProgressReport> quizzes;
}

class StudentQuizProgressReport {
  const StudentQuizProgressReport({
    required this.title,
    required this.correct,
    required this.attemptCount,
  });

  final String title;
  final bool? correct;

  /// Null means an older saved snapshot did not include attempt history.
  final int? attemptCount;
}

class StudentProgressReportDocument {
  const StudentProgressReportDocument({
    required this.fileName,
    required this.markdown,
  });

  final String fileName;
  final String markdown;
}
