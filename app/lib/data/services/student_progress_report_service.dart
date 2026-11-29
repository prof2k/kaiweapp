import 'dart:convert';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/user/kaiwe_user_profile.dart';
import '../../domain/models/course_revision.dart';
import '../../domain/models/learn_package.dart';
import '../../domain/models/lesson_block.dart';
import '../../domain/models/student_progress_report.dart';
import '../repositories/playground_progress_store.dart';

class StudentProgressReportService {
  const StudentProgressReportService();

  StudentProgressReport buildReport({
    required LearnPackage package,
    required PlaygroundProgressSnapshot progress,
    required DateTime generatedAt,
    KaiweUserProfile? learnerProfile,
  }) {
    final course = package.course;
    final lessons = <StudentLessonProgressReport>[];
    var completedLessons = 0;
    var totalPracticeBlocks = 0;
    var completedPracticeBlocks = 0;
    var waivedPracticeBlocks = 0;
    var gemmaHelpInteractions = 0;

    for (var index = 0; index < course.lessons.length; index++) {
      final lesson = course.lessons[index];
      final saved = progress.lessons[lesson.id];
      final waivedIds = saved?.waivedBlockIds ?? const <String>{};
      final allInteractiveBlocks = lesson.blocks.where(_isInteractive).toList();
      final interactiveBlocks = allInteractiveBlocks
          .where((block) => !waivedIds.contains(block.id))
          .toList();
      final lessonWaivedCount =
          allInteractiveBlocks.length - interactiveBlocks.length;
      final completedIds = saved?.completedBlockIds ?? const <String>{};
      final correctness = saved?.blockCorrectness ?? const <String, bool>{};
      final attempts = saved?.blockAttemptCounts ?? const <String, int>{};
      final assessedIds = <String>{
        ...completedIds,
        ...correctness.keys,
        ...attempts.entries
            .where((entry) => entry.value > 0)
            .map((entry) => entry.key),
      };
      final assessedCount = interactiveBlocks
          .where((block) => assessedIds.contains(block.id))
          .length;
      final correctCount = interactiveBlocks
          .where(
            (block) => correctness.containsKey(block.id)
                ? correctness[block.id] ?? false
                : completedIds.contains(block.id),
          )
          .length;
      final requiredCorrect = interactiveBlocks.isEmpty
          ? 0
          : course.masteryRule.requiredCorrectAnswers
                .clamp(0, interactiveBlocks.length)
                .toInt();
      final score = interactiveBlocks.isEmpty
          ? 1.0
          : correctCount / interactiveBlocks.length;
      final understood = progress.understoodLessonIds.contains(lesson.id);
      final completed =
          understood &&
          assessedCount == interactiveBlocks.length &&
          score >= course.masteryRule.threshold &&
          correctCount >= requiredCorrect;
      if (completed) completedLessons++;
      totalPracticeBlocks += interactiveBlocks.length;
      completedPracticeBlocks += assessedCount;
      waivedPracticeBlocks += lessonWaivedCount;
      gemmaHelpInteractions += saved?.gemmaHelpInteractions ?? 0;

      final quizBlocks = lesson.blocks
          .where((block) => block.type == LessonBlockType.multipleChoice)
          .toList();
      lessons.add(
        StudentLessonProgressReport(
          lessonNumber: index + 1,
          title: lesson.title,
          completed: completed,
          understood: understood,
          totalPracticeBlocks: interactiveBlocks.length,
          completedPracticeBlocks: assessedCount,
          waivedPracticeBlocks: lessonWaivedCount,
          correctPracticeBlocks: correctCount,
          gemmaHelpInteractions: saved?.gemmaHelpInteractions ?? 0,
          lastRecordedActivityAt: saved?.updatedAt,
          quizzes: [
            for (var quizIndex = 0; quizIndex < quizBlocks.length; quizIndex++)
              StudentQuizProgressReport(
                title: _blockLabel(quizBlocks[quizIndex], quizIndex),
                correct: correctness[quizBlocks[quizIndex].id],
                attemptCount:
                    saved?.blockAttemptCounts[quizBlocks[quizIndex].id],
              ),
          ],
        ),
      );
    }

    return StudentProgressReport(
      learnerName: _nonEmptyOrNull(learnerProfile?.displayName),
      learnerProfileRole: learnerProfile == null
          ? null
          : _profileRoleLabel(learnerProfile.role),
      packageId: package.manifest.packageId,
      courseId: course.id,
      packageVersion: package.manifest.version,
      contentFingerprint: CourseRevision.packageFingerprint(package),
      courseTitle: course.title,
      subject: course.subject,
      grade: course.grade,
      curriculum: course.curriculum,
      generatedAt: generatedAt.toUtc(),
      lastRecordedActivityAt: progress.updatedAt,
      totalLessons: course.lessons.length,
      completedLessons: completedLessons,
      totalPracticeBlocks: totalPracticeBlocks,
      completedPracticeBlocks: completedPracticeBlocks,
      waivedPracticeBlocks: waivedPracticeBlocks,
      gemmaHelpInteractions: gemmaHelpInteractions,
      lessons: List.unmodifiable(lessons),
    );
  }

  StudentProgressReportDocument render(StudentProgressReport report) {
    final buffer = StringBuffer()
      ..writeln('# Kaiwe Student Progress Report')
      ..writeln()
      ..writeln('**Learner:** ${_optionalText(report.learnerName)}')
      ..writeln(
        '**Learner profile:** ${_optionalText(report.learnerProfileRole)}',
      )
      ..writeln('**Course:** ${_escape(report.courseTitle)}')
      ..writeln('**Subject:** ${_escape(report.subject)}')
      ..writeln('**Grade:** ${_escape(report.grade)}')
      ..writeln('**Curriculum:** ${_escape(report.curriculum)}')
      ..writeln('**Package ID:** ${_escape(report.packageId)}')
      ..writeln('**Course ID:** ${_escape(report.courseId)}')
      ..writeln('**Package version:** ${_escape(report.packageVersion)}')
      ..writeln(
        '**Content fingerprint:** ${_escape(report.contentFingerprint)}',
      )
      ..writeln('**Generated:** ${_timestamp(report.generatedAt)}')
      ..writeln(
        '**Last recorded activity:** ${_optionalTimestamp(report.lastRecordedActivityAt)}',
      )
      ..writeln()
      ..writeln('## Course Progress')
      ..writeln()
      ..writeln(
        '- Lessons mastered: ${report.completedLessons} of ${report.totalLessons} '
        '(${_percent(report.completedLessons, report.totalLessons)}%)',
      )
      ..writeln(
        '- Practice blocks completed: ${report.completedPracticeBlocks} of '
        '${report.totalPracticeBlocks}',
      )
      ..writeln(
        '- AI checks skipped while inference was unavailable: '
        '${report.waivedPracticeBlocks}',
      )
      ..writeln(
        '- Quizzes correct: ${report.correctQuizzes} of '
        '${report.assessedQuizzes} assessed (${report.totalQuizzes} total)',
      )
      ..writeln('- Gemma help interactions: ${report.gemmaHelpInteractions}');

    for (final lesson in report.lessons) {
      buffer
        ..writeln()
        ..writeln('## Lesson ${lesson.lessonNumber}: ${_escape(lesson.title)}')
        ..writeln()
        ..writeln('- Status: ${lesson.completed ? 'Mastered' : 'In progress'}')
        ..writeln('- Understanding marked: ${lesson.understood ? 'Yes' : 'No'}')
        ..writeln(
          '- Practice blocks completed: ${lesson.completedPracticeBlocks} of '
          '${lesson.totalPracticeBlocks}',
        )
        ..writeln(
          '- AI checks skipped while inference was unavailable: '
          '${lesson.waivedPracticeBlocks}',
        )
        ..writeln(
          '- Correct practice results: ${lesson.correctPracticeBlocks} of '
          '${lesson.totalPracticeBlocks}',
        )
        ..writeln('- Gemma help interactions: ${lesson.gemmaHelpInteractions}')
        ..writeln(
          '- Last recorded activity: '
          '${_optionalTimestamp(lesson.lastRecordedActivityAt)}',
        );
      if (lesson.quizzes.isEmpty) {
        buffer.writeln('- Quizzes: None in this lesson');
        continue;
      }
      buffer
        ..writeln()
        ..writeln('| Quiz | Result | Attempts |')
        ..writeln('| --- | --- | ---: |');
      for (final quiz in lesson.quizzes) {
        final result = switch (quiz.correct) {
          true => 'Correct',
          false => 'Incorrect',
          null => 'Not attempted',
        };
        final attempts = quiz.correct == null
            ? '0'
            : quiz.attemptCount?.toString() ?? 'Not recorded';
        buffer.writeln('| ${_tableCell(quiz.title)} | $result | $attempts |');
      }
    }

    buffer
      ..writeln()
      ..writeln('---')
      ..writeln(
        'Kaiwe reports only activity saved on this device. Missing learner '
        'profile fields are shown as "Not recorded." For quiz attempts, '
        '"Not recorded" means the answer predates attempt tracking.',
      );
    return StudentProgressReportDocument(
      fileName: '${_safeFileName(report.courseTitle)}-progress.md',
      markdown: buffer.toString(),
    );
  }

  bool _isInteractive(LessonBlock block) => switch (block.type) {
    LessonBlockType.multipleChoice ||
    LessonBlockType.textInput ||
    LessonBlockType.audioResponse ||
    LessonBlockType.imageResponse => true,
    _ => false,
  };

  String _blockLabel(LessonBlock block, int index) {
    final question = block.question?.question.trim();
    if (question != null && question.isNotEmpty) return question;
    final prompt = block.prompt?.trim();
    if (prompt != null && prompt.isNotEmpty) return prompt;
    final title = block.title?.trim();
    if (title != null && title.isNotEmpty) return title;
    return 'Quiz ${index + 1}';
  }

  String _timestamp(DateTime value) {
    final utc = value.toUtc();
    return '${utc.year.toString().padLeft(4, '0')}-'
        '${utc.month.toString().padLeft(2, '0')}-'
        '${utc.day.toString().padLeft(2, '0')} '
        '${utc.hour.toString().padLeft(2, '0')}:'
        '${utc.minute.toString().padLeft(2, '0')} UTC';
  }

  String _optionalTimestamp(DateTime? value) =>
      value == null ? 'Not recorded' : _timestamp(value);

  String _optionalText(String? value) =>
      value == null ? 'Not recorded' : _escape(value);

  String? _nonEmptyOrNull(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  String _profileRoleLabel(KaiweUserRole role) => switch (role) {
    KaiweUserRole.pupil => 'Student',
    KaiweUserRole.teacher => 'Teacher',
  };

  int _percent(int value, int total) =>
      total == 0 ? 0 : ((value / total) * 100).round();

  String _escape(String value) => value.replaceAll('\n', ' ').trim();

  String _tableCell(String value) => _escape(value).replaceAll('|', r'\|');

  String _safeFileName(String value) {
    final safe = value
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '')
        .toLowerCase();
    return safe.isEmpty ? 'kaiwe-course' : safe;
  }
}

enum ProgressReportDeliveryStatus { saved, shared, cancelled, unavailable }

class ProgressReportDeliveryResult {
  const ProgressReportDeliveryResult(this.status, {this.location});

  final ProgressReportDeliveryStatus status;
  final String? location;
}

abstract interface class StudentProgressReportGateway {
  Future<ProgressReportDeliveryResult> save(
    StudentProgressReportDocument document,
  );

  Future<ProgressReportDeliveryResult> share(
    StudentProgressReportDocument document, {
    Rect? sharePositionOrigin,
  });
}

class PluginStudentProgressReportGateway
    implements StudentProgressReportGateway {
  const PluginStudentProgressReportGateway();

  @override
  Future<ProgressReportDeliveryResult> save(
    StudentProgressReportDocument document,
  ) async {
    final path = await FilePicker.saveFile(
      dialogTitle: 'Save student progress report',
      fileName: document.fileName,
      type: FileType.custom,
      allowedExtensions: const ['md'],
      bytes: Uint8List.fromList(utf8.encode(document.markdown)),
    );
    if (kIsWeb) {
      return const ProgressReportDeliveryResult(
        ProgressReportDeliveryStatus.saved,
      );
    }
    if (path == null) {
      return const ProgressReportDeliveryResult(
        ProgressReportDeliveryStatus.cancelled,
      );
    }
    return ProgressReportDeliveryResult(
      ProgressReportDeliveryStatus.saved,
      location: path,
    );
  }

  @override
  Future<ProgressReportDeliveryResult> share(
    StudentProgressReportDocument document, {
    Rect? sharePositionOrigin,
  }) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        title: 'Kaiwe student progress report',
        subject: 'Student progress: ${document.fileName}',
        text: 'Kaiwe student progress report',
        files: [
          XFile.fromData(
            Uint8List.fromList(utf8.encode(document.markdown)),
            mimeType: 'text/markdown',
          ),
        ],
        fileNameOverrides: [document.fileName],
        sharePositionOrigin: sharePositionOrigin,
        downloadFallbackEnabled: true,
      ),
    );
    return switch (result.status) {
      ShareResultStatus.success => const ProgressReportDeliveryResult(
        ProgressReportDeliveryStatus.shared,
      ),
      ShareResultStatus.dismissed => const ProgressReportDeliveryResult(
        ProgressReportDeliveryStatus.cancelled,
      ),
      ShareResultStatus.unavailable => const ProgressReportDeliveryResult(
        ProgressReportDeliveryStatus.unavailable,
      ),
    };
  }
}
