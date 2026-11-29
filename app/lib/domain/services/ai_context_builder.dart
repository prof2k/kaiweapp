import 'dart:convert';

import '../models/course_draft.dart';
import '../models/learn_package.dart';
import '../models/lesson_block.dart';
import 'learn_document.dart';
import 'learn_validator.dart';

class AiContextBuilder {
  const AiContextBuilder({this.validator = const LearnValidator()});

  final LearnValidator validator;

  String buildStudioContext(
    LearnPackage package, {
    String? activeLessonId,
    String? activeBlockId,
    Map<String, Object?>? contextualTarget,
  }) {
    final document = LearnDocument.fromPackage(package);
    final currentPackage = document.toLearnPackage();
    final validation = validator.validate(currentPackage);
    final active = <String, Object?>{};
    if (activeLessonId != null) active['lessonId'] = activeLessonId;
    if (activeBlockId != null) active['blockId'] = activeBlockId;
    final activeLesson = activeLessonId == null
        ? null
        : currentPackage.course.lessons.where((lesson) {
            return lesson.id == activeLessonId;
          }).firstOrNull;
    final context = {
      'course': {
        'id': currentPackage.course.id,
        'title': currentPackage.course.title,
        'subject': currentPackage.course.subject,
        'grade': currentPackage.course.grade,
        'curriculum': currentPackage.course.curriculum,
        'language': currentPackage.course.language,
        'overview': currentPackage.course.overview,
        'objectives': currentPackage.course.objectives,
        'masteryRule': currentPackage.course.masteryRule.toJson(),
        'tutorGoals': [
          for (final goal in currentPackage.course.tutorGoals) goal.toJson(),
        ],
      },
      'active': active,
      'contextualTarget': contextualTarget,
      'lessonNotes': _lessonNotes(currentPackage),
      if (activeLesson != null) 'activeLesson': _lessonContext(activeLesson),
      'outline': [
        for (final lesson in currentPackage.course.lessons)
          _lessonContext(lesson, compact: true),
      ],
      'editableTargets': [
        for (final lesson in currentPackage.course.lessons) ...[
          {'id': lesson.id, 'type': 'section', 'label': lesson.title},
          for (final block in lesson.blocks) ...[
            {
              'id': block.id,
              'type': block.type.name,
              'label': _blockLabel(block),
            },
            if (block.question != null) ...[
              {
                'id': block.question!.id,
                'type': 'question',
                'label': block.question!.question,
              },
              for (var i = 0; i < block.question!.options.length; i++)
                {
                  'id': block.question!.optionIds[i],
                  'type': 'option',
                  'label': block.question!.options[i],
                },
            ],
          ],
        ],
      ],
      'sourceMaterials': [
        for (final source in currentPackage.course.sourceMaterials)
          {
            'id': source.id,
            'kind': source.kind.name,
            'name': source.name,
            'summary': _truncate(source.reviewText, 700),
          },
      ],
      'validationWarnings': [
        for (final issue in validation.issues)
          {'id': issue.id, 'message': issue.message},
      ],
      'allowedPatchActions': const [
        'edit',
        'replace',
        'insert',
        'append',
        'ask_question',
        'suggest',
        'no_action',
        'updateCourseField',
        'updateLesson',
        'updateContentBlock',
        'insertContentBlock',
        'removeContentBlock',
        'moveContentBlock',
        'updateQuizQuestion',
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(context);
  }

  String _lessonNotes(LearnPackage package) {
    final buffer = StringBuffer();
    for (final source in package.course.sourceMaterials) {
      final text = source.reviewText.trim();
      if (text.isEmpty) continue;
      buffer
        ..writeln('# ${source.name}')
        ..writeln(_truncate(text, 3000))
        ..writeln();
    }
    if (buffer.isNotEmpty) return buffer.toString().trim();
    return package.course.overview;
  }

  Map<String, Object?> _lessonContext(
    LessonDraft lesson, {
    bool compact = false,
  }) {
    return {
      'id': lesson.id,
      'title': lesson.title,
      'blocks': [
        for (final block in lesson.blocks)
          compact ? _blockContext(block) : _fullBlockContext(block),
      ],
    };
  }

  String _blockLabel(LessonBlock block) {
    return (block.title ??
            block.text ??
            block.prompt ??
            block.question?.question ??
            '')
        .trim();
  }

  Map<String, Object?> _blockContext(LessonBlock block) {
    return {
      'id': block.id,
      'type': block.type.name,
      if ((block.title ?? '').trim().isNotEmpty) 'title': block.title,
      if ((block.text ?? '').trim().isNotEmpty)
        'text': _truncate(block.text!, 420),
      if ((block.prompt ?? '').trim().isNotEmpty) 'prompt': block.prompt,
      if (block.question != null)
        'question': {
          'id': block.question!.id,
          'text': block.question!.question,
          'options': [
            for (var i = 0; i < block.question!.options.length; i++)
              {
                'id': i < block.question!.optionIds.length
                    ? block.question!.optionIds[i]
                    : null,
                'text': block.question!.options[i],
                'correct': i == block.question!.correctIndex,
              },
          ],
          'hint': block.question!.hint,
        },
    };
  }

  Map<String, Object?> _fullBlockContext(LessonBlock block) {
    return {..._blockContext(block), 'json': block.toJson()};
  }

  String _truncate(String value, int maxLength) {
    if (value.length <= maxLength) return value;
    return '${value.substring(0, maxLength).trimRight()}...';
  }
}
