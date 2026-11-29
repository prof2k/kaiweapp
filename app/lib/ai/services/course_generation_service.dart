import 'dart:async';
import 'dart:convert';

import '../../domain/models/course_draft.dart';
import '../../domain/models/learn_package.dart';
import '../../domain/models/lesson_block.dart';
import '../../domain/models/mastery_rule.dart';
import '../../domain/models/tutor_goal.dart';
import '../../domain/services/learn_document.dart';
import '../../domain/services/learn_validator.dart';
import '../../shared/course_icons/course_icon_selector.dart';
import '../../shared/kaiwe_identifiers.dart';
import '../debug/generation_debug_log.dart';
import '../inference/inference_client.dart';
import '../inference/inference_router.dart';
import '../prompts/prompt_templates.dart';

class CourseGenerationException implements Exception {
  const CourseGenerationException(this.message);

  final String message;

  @override
  String toString() => message;
}

List<String> _stringListFromRaw(Object? raw) {
  final values = <String>[];
  if (raw is String) {
    for (final value in _splitGeneratedListText(raw)) {
      _addUniqueString(values, value);
    }
    return values;
  }
  if (raw is! List) return const [];

  for (final item in raw) {
    if (item is String) {
      for (final value in _splitGeneratedListText(item)) {
        _addUniqueString(values, value);
      }
      continue;
    }
    if (item is Map) {
      final mapped = _stringFromGeneratedMap(item);
      if (mapped != null) _addUniqueString(values, mapped);
    }
  }
  return values;
}

List<String> _splitGeneratedListText(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return const [];
  final normalized = text.replaceAll('\r\n', '\n');
  final lineParts = normalized
      .split('\n')
      .map(_stripGeneratedListMarker)
      .where((value) => value.isNotEmpty)
      .toList();
  if (lineParts.length > 1) return lineParts;

  final markerParts = normalized
      .split(RegExp(r'\s+(?=(?:\d+[.)]|[-*•])\s+)'))
      .map(_stripGeneratedListMarker)
      .where((value) => value.isNotEmpty)
      .toList();
  if (markerParts.length > 1) return markerParts;

  final semicolonParts = normalized
      .split(';')
      .map(_stripGeneratedListMarker)
      .where((value) => value.isNotEmpty)
      .toList();
  if (semicolonParts.length > 1) return semicolonParts;

  return [_stripGeneratedListMarker(normalized)];
}

String _stripGeneratedListMarker(String text) {
  return text.trim().replaceFirst(RegExp(r'^[-*•\d.)\s]+'), '').trim();
}

String? _stringFromGeneratedMap(Map<dynamic, dynamic> json) {
  for (final key in const [
    'objective',
    'goal',
    'description',
    'title',
    'text',
    'content',
    'summary',
    'plan',
    'learningGoal',
    'successCriteria',
  ]) {
    final value = json[key];
    if (value is String && value.trim().isNotEmpty) {
      return _stripGeneratedListMarker(value);
    }
  }
  return null;
}

void _addUniqueString(List<String> values, String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return;
  final normalized = trimmed.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  final exists = values.any(
    (existing) =>
        existing.toLowerCase().replaceAll(RegExp(r'\s+'), ' ') == normalized,
  );
  if (!exists) values.add(trimmed);
}

Object _generatedJsonShape(Object? value, {int depth = 0}) {
  if (depth >= 4) return value.runtimeType.toString();
  if (value is Map) {
    return {
      for (final entry in value.entries)
        entry.key.toString(): _generatedJsonShape(
          entry.value,
          depth: depth + 1,
        ),
    };
  }
  if (value is List) {
    return {
      'length': value.length,
      if (value.isNotEmpty)
        'items': [
          for (final item in value.take(3))
            _generatedJsonShape(item, depth: depth + 1),
        ],
    };
  }
  if (value is String) return 'String(${value.length})';
  return value.runtimeType.toString();
}

class CourseLessonPlan {
  CourseLessonPlan({required Map<String, dynamic> json})
    : json = Map<String, dynamic>.from(json);

  factory CourseLessonPlan.fromCourseDraft(CourseDraft course) {
    return CourseLessonPlan(
      json: {
        'title': course.title,
        'subject': course.subject,
        'grade': course.grade,
        'curriculum': course.curriculum,
        'language': course.language,
        'lessonPlan': course.overview,
        'overview': {'type': 'block', 'content': course.overview},
        'objectives': course.objectives,
        'goals': [for (final goal in course.tutorGoals) goal.description],
        'subModules': [
          for (final lesson in course.lessons)
            {'id': lesson.id, 'title': lesson.title, 'plan': lesson.title},
        ],
        'masteryRule': course.masteryRule.toJson(),
        'tutorGoals': [for (final goal in course.tutorGoals) goal.toJson()],
      },
    );
  }

  final Map<String, dynamic> json;

  String get title => _string('title');
  String get subject => _string('subject');
  String get grade => _string('grade');
  String get curriculum => _string('curriculum');
  String get language => _string('language');

  String get overview {
    final raw = json['overview'];
    if (raw is Map) return raw['content'] as String? ?? '';
    final overview = _string('overview');
    if (overview.trim().isNotEmpty) return overview;
    return lessonPlanMarkdown;
  }

  String get lessonPlanMarkdown {
    final lessonPlan = _string('lessonPlan');
    if (lessonPlan.trim().isNotEmpty) return lessonPlan;
    return _string('content');
  }

  String get lessonNotes => _string('lessonNotes');

  List<String> get objectives => _stringList('objectives');
  List<String> get goals => _stringList('goals');

  List<Map<String, dynamic>> get submodules {
    final raw = json['subModules'] ?? json['submodules'];
    if (raw is! List) return const [];
    return [
      for (var index = 0; index < raw.length; index++)
        if (raw[index] is String)
          {
            'id': 'submodule-${index + 1}',
            'title': raw[index] as String,
            'plan': raw[index] as String,
          }
        else if (raw[index] is Map)
          _normalizeSubmodule(
            Map<String, dynamic>.from(raw[index] as Map),
            index,
          ),
    ];
  }

  MasteryRule get masteryRule {
    final raw = json['masteryRule'];
    if (raw is Map) {
      return MasteryRule.fromJson(Map<String, dynamic>.from(raw));
    }
    return const MasteryRule(threshold: 0.8, requiredCorrectAnswers: 2);
  }

  List<TutorGoal> get tutorGoals {
    final raw = json['tutorGoals'];
    if (raw is! List) {
      return [
        for (var index = 0; index < goals.length; index++)
          TutorGoal(
            id: 'goal-${index + 1}',
            description: goals[index],
            successCriteria: goals[index],
          ),
      ];
    }
    return [
      for (final item in raw)
        if (item is Map) TutorGoal.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  String get reviewText {
    final buffer = StringBuffer();
    if (lessonNotes.trim().isNotEmpty) {
      buffer
        ..writeln('# Generated Lesson Notes')
        ..writeln(lessonNotes.trim())
        ..writeln();
    }
    if (overview.trim().isNotEmpty) {
      buffer
        ..writeln('## Overview')
        ..writeln(overview.trim())
        ..writeln();
    }
    if (objectives.isNotEmpty) {
      buffer.writeln('## Objectives');
      for (final objective in objectives) {
        buffer.writeln('- $objective');
      }
      buffer.writeln();
    }
    if (goals.isNotEmpty) {
      buffer.writeln('## Goals');
      for (final goal in goals) {
        buffer.writeln('- $goal');
      }
      buffer.writeln();
    }
    if (submodules.isNotEmpty) {
      buffer.writeln('## Submodules');
      for (final submodule in submodules) {
        final title = submodule['title'] as String? ?? 'Untitled submodule';
        final plan = submodule['plan'] as String? ?? '';
        buffer.writeln('- $title${plan.isEmpty ? '' : ': $plan'}');
      }
    }
    return buffer.toString().trim();
  }

  CourseLessonPlan withCourseEdits(CourseDraft course) {
    final editedJson = Map<String, dynamic>.from(json);
    editedJson
      ..['title'] = course.title
      ..['subject'] = course.subject
      ..['grade'] = course.grade
      ..['curriculum'] = course.curriculum
      ..['language'] = course.language
      ..['lessonPlan'] = course.overview
      ..['overview'] = {'type': 'block', 'content': course.overview}
      ..['objectives'] = course.objectives
      ..['goals'] = [for (final goal in course.tutorGoals) goal.description]
      ..['subModules'] = [
        for (final submodule in submodules) submodule['title'] as String,
      ];
    return CourseLessonPlan(json: editedJson);
  }

  CourseLessonPlan withReviewedDocument(LessonDraft document) {
    final editedJson = Map<String, dynamic>.from(json);
    final originalSubmodulesByBlockId = {
      for (final submodule in submodules) '${submodule['id']}-title': submodule,
    };
    final lessonPlan = StringBuffer();
    final objectives = <String>[];
    final goals = <String>[];
    final reviewedSubmodules = <Map<String, dynamic>>[];
    var section = _LessonPlanSection.lessonPlan;

    for (final block in document.blocks) {
      final text = _blockText(block).trim();
      if (text.isEmpty) continue;
      final normalized = text.toLowerCase();
      if (_isSectionHeading(block, normalized, 'objectives')) {
        section = _LessonPlanSection.objectives;
        continue;
      }
      if (_isSectionHeading(block, normalized, 'goals')) {
        section = _LessonPlanSection.goals;
        continue;
      }
      if (_isSectionHeading(block, normalized, 'submodules') ||
          _isSectionHeading(block, normalized, 'proposed submodules')) {
        section = _LessonPlanSection.submodules;
        continue;
      }

      switch (section) {
        case _LessonPlanSection.lessonPlan:
          if (lessonPlan.isNotEmpty) lessonPlan.writeln();
          lessonPlan.write(_blockAsMarkdown(block));
        case _LessonPlanSection.objectives:
          objectives.add(_stripListMarker(text));
        case _LessonPlanSection.goals:
          goals.add(_stripListMarker(text));
        case _LessonPlanSection.submodules:
          final original = originalSubmodulesByBlockId[block.id];
          final id = original?['id'] as String? ?? block.id;
          reviewedSubmodules.add({
            'id': id,
            'title': _stripListMarker(text),
            'plan': original?['plan'] as String? ?? '',
          });
      }
    }

    editedJson
      ..['lessonPlan'] = lessonPlan.toString().trim()
      ..['overview'] = {
        'type': 'block',
        'content': lessonPlan.toString().trim(),
      }
      ..['objectives'] = objectives
      ..['goals'] = goals
      ..['subModules'] = [
        for (final submodule in reviewedSubmodules)
          submodule['title'] as String? ?? 'Untitled submodule',
      ];
    return CourseLessonPlan(json: editedJson);
  }

  LessonDraft toEditableDocument() {
    return LessonDraft(
      id: 'lesson-plan-document',
      title: 'Lesson Plan',
      blocks: [
        ..._markdownBlocks(
          lessonPlanMarkdown.trim().isEmpty
              ? overview.trim()
              : lessonPlanMarkdown.trim(),
          lessonTitle: title,
        ),
        const LessonBlock(
          id: 'lesson-plan-heading-objectives',
          type: LessonBlockType.heading2,
          title: 'Objectives',
        ),
        for (var index = 0; index < objectives.length; index++)
          LessonBlock(
            id: 'lesson-plan-objective-${index + 1}',
            type: LessonBlockType.bulletList,
            text: objectives[index],
          ),
        const LessonBlock(
          id: 'lesson-plan-heading-goals',
          type: LessonBlockType.heading2,
          title: 'Goals',
        ),
        for (var index = 0; index < goals.length; index++)
          LessonBlock(
            id: 'lesson-plan-goal-${index + 1}',
            type: LessonBlockType.bulletList,
            text: goals[index],
          ),
        const LessonBlock(
          id: 'lesson-plan-heading-submodules',
          type: LessonBlockType.heading2,
          title: 'Proposed Submodules',
        ),
        for (final submodule in submodules)
          LessonBlock(
            id: '${submodule['id']}-title',
            type: LessonBlockType.bulletList,
            text: submodule['title'] as String? ?? 'Untitled submodule',
          ),
      ],
    );
  }

  CourseDraft applyToCourse(CourseDraft course, {List<LessonDraft>? lessons}) {
    return course.copyWith(
      title: title.trim().isEmpty ? course.title : title,
      subject: subject.trim().isEmpty ? course.subject : subject,
      grade: grade.trim().isEmpty ? course.grade : grade,
      curriculum: curriculum.trim().isEmpty ? course.curriculum : curriculum,
      language: language.trim().isEmpty ? course.language : language,
      overview: overview,
      objectives: objectives,
      lessons: lessons ?? course.lessons,
      masteryRule: masteryRule,
      tutorGoals: tutorGoals,
    );
  }

  List<LessonDraft> matchingLessons(List<LessonDraft> lessons) {
    final remaining = [...lessons];
    final matched = <LessonDraft>[];
    for (final submodule in submodules) {
      final id = (submodule['id'] as String? ?? '').trim();
      final title = (submodule['title'] as String? ?? '').trim().toLowerCase();
      var matchIndex = id.isEmpty
          ? -1
          : remaining.indexWhere((lesson) => lesson.id == id);
      if (matchIndex < 0 && title.isNotEmpty) {
        matchIndex = remaining.indexWhere(
          (lesson) => lesson.title.trim().toLowerCase() == title,
        );
      }
      if (matchIndex >= 0) matched.add(remaining.removeAt(matchIndex));
    }
    return matched;
  }

  String _string(String key) => json[key] as String? ?? '';

  List<String> _stringList(String key) {
    return _stringListFromRaw(json[key]);
  }

  Map<String, dynamic> _normalizeSubmodule(
    Map<String, dynamic> submodule,
    int index,
  ) {
    final title = submodule['title'] as String? ?? 'Submodule ${index + 1}';
    final plan =
        submodule['plan'] as String? ??
        submodule['learningGoal'] as String? ??
        submodule['purpose'] as String? ??
        '';
    return {
      'id': submodule['id'] as String? ?? 'submodule-${index + 1}',
      'title': title,
      'plan': plan,
      if (submodule['phase'] != null) 'phase': submodule['phase'],
      if (submodule['keyIdeas'] != null) 'keyIdeas': submodule['keyIdeas'],
      if (submodule['formativeCheck'] != null)
        'formativeCheck': submodule['formativeCheck'],
    };
  }

  bool _isSectionHeading(
    LessonBlock block,
    String normalized,
    String sectionName,
  ) {
    final isHeading =
        block.type == LessonBlockType.heading ||
        block.type == LessonBlockType.heading2 ||
        block.type == LessonBlockType.heading3;
    return isHeading && normalized == sectionName;
  }

  String _blockText(LessonBlock block) => block.title ?? block.text ?? '';

  String _stripListMarker(String text) {
    return text.trim().replaceFirst(RegExp(r'^[-•\d.)\s]+'), '').trim();
  }

  String _blockAsMarkdown(LessonBlock block) {
    final text = _blockText(block).trim();
    return switch (block.type) {
      LessonBlockType.heading => '# $text',
      LessonBlockType.heading2 => '## $text',
      LessonBlockType.heading3 => '### $text',
      LessonBlockType.bulletList => '- ${_stripListMarker(text)}',
      LessonBlockType.numberedList => '1. ${_stripListMarker(text)}',
      _ => text,
    };
  }

  List<LessonBlock> _markdownBlocks(
    String markdown, {
    required String lessonTitle,
  }) {
    final blocks = <LessonBlock>[];
    final paragraph = StringBuffer();
    var counter = 1;
    final normalizedTitle = _normalizeLessonTitle(lessonTitle);

    void flushParagraph() {
      final text = paragraph.toString().trim();
      if (text.isEmpty) return;
      blocks.add(
        LessonBlock(
          id: 'lesson-plan-body-${counter++}',
          type: LessonBlockType.paragraph,
          text: _cleanInlineMarkdown(text),
        ),
      );
      paragraph.clear();
    }

    for (final rawLine in _sanitizeGeneratedMarkdown(markdown).split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        flushParagraph();
        continue;
      }
      final heading = RegExp(r'^(#{1,3})\s+(.+)$').firstMatch(line);
      if (heading != null) {
        flushParagraph();
        final level = heading.group(1)!.length;
        final headingTitle = _cleanInlineMarkdown(heading.group(2) ?? '');
        if (blocks.isEmpty &&
            _isDuplicateLessonHeading(headingTitle, normalizedTitle)) {
          continue;
        }
        blocks.add(
          LessonBlock(
            id: 'lesson-plan-body-${counter++}',
            type: switch (level) {
              1 => LessonBlockType.heading,
              2 => LessonBlockType.heading2,
              _ => LessonBlockType.heading3,
            },
            title: headingTitle,
          ),
        );
        continue;
      }
      final bullet = RegExp(r'^[-*•]\s+(.+)$').firstMatch(line);
      if (bullet != null) {
        flushParagraph();
        blocks.add(
          LessonBlock(
            id: 'lesson-plan-body-${counter++}',
            type: LessonBlockType.bulletList,
            text: _cleanInlineMarkdown(bullet.group(1) ?? ''),
          ),
        );
        continue;
      }
      final numbered = RegExp(r'^\d+[.)]\s+(.+)$').firstMatch(line);
      if (numbered != null) {
        flushParagraph();
        blocks.add(
          LessonBlock(
            id: 'lesson-plan-body-${counter++}',
            type: LessonBlockType.numberedList,
            text: _cleanInlineMarkdown(numbered.group(1) ?? ''),
          ),
        );
        continue;
      }
      if (paragraph.isNotEmpty) paragraph.write(' ');
      paragraph.write(line);
    }
    flushParagraph();

    if (blocks.isEmpty) {
      blocks.add(
        const LessonBlock(
          id: 'lesson-plan-body-1',
          type: LessonBlockType.paragraph,
          text: 'Write the lesson plan here.',
        ),
      );
    }
    return blocks;
  }

  String _cleanInlineMarkdown(String text) {
    var cleaned = _stripGenerationArtifacts(text);
    for (final pattern in [
      RegExp(r'\*\*(.*?)\*\*'),
      RegExp(r'__(.*?)__'),
      RegExp(r'`([^`]+)`'),
    ]) {
      cleaned = cleaned.replaceAllMapped(
        pattern,
        (match) => match.group(1) ?? '',
      );
    }
    return _stripGenerationArtifacts(cleaned).trim();
  }

  String _sanitizeGeneratedMarkdown(String source) {
    return source
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map(_stripGenerationArtifacts)
        .where((line) => line.trim() != r'$1')
        .join('\n');
  }

  String _stripGenerationArtifacts(String line) {
    var cleaned = line.replaceAll(r'\#', '#').replaceAll(r'\$', r'$');
    cleaned = _stripPlaceholderDollarTokens(cleaned);
    cleaned = cleaned.replaceAllMapped(
      RegExp(r'^(\s*(?:[-*]|\d+\.)\s*)\$1(?::\s*|\s+(?=[A-Z])|(?=[A-Z])|$)'),
      (match) => match.group(1) ?? '',
    );
    cleaned = cleaned.replaceFirst(RegExp(r'^\s*\$1\s*$'), '');
    cleaned = cleaned.replaceFirst(
      RegExp(r'^\s*hash\s+one\s+', caseSensitive: false),
      '# ',
    );
    return cleaned;
  }

  String _stripPlaceholderDollarTokens(String line) {
    var cleaned = line.replaceAll(
      RegExp(r'^\s*\$1(?::\s*|\s+(?=[A-Z])|(?=[A-Z])|$)'),
      '',
    );
    cleaned = cleaned.replaceAll(RegExp(r'\$1\s+(?=\()'), '');
    cleaned = cleaned.replaceAllMapped(
      RegExp(r'([:;,]\s*)\$1(?=,|\s+and|\s+or|[.;:]|$)'),
      (match) => match.group(1) ?? '',
    );
    cleaned = cleaned.replaceAllMapped(
      RegExp(
        r'\b(a|an|the|called|into|as|is|are|means|mean)\s+\$[A-Za-z0-9]+(?=[\s.,;:!?)]|$)',
        caseSensitive: false,
      ),
      (match) => match.group(1) ?? '',
    );
    cleaned = cleaned.replaceAllMapped(
      RegExp(r'\s+([.,;:!?])'),
      (match) => match.group(1) ?? '',
    );
    cleaned = cleaned.replaceAll(RegExp(r'\s{2,}'), ' ');
    return cleaned;
  }

  bool _isDuplicateLessonHeading(String heading, String normalizedTitle) {
    final normalizedHeading = _normalizeLessonTitle(heading);
    if (normalizedHeading.isEmpty || normalizedTitle.isEmpty) return false;
    return normalizedHeading == normalizedTitle ||
        normalizedHeading == 'lesson plan' ||
        normalizedHeading == 'lesson plan $normalizedTitle';
  }

  String _normalizeLessonTitle(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
  }
}

enum _LessonPlanSection { lessonPlan, objectives, goals, submodules }

class CourseLessonPlanStreamUpdate {
  const CourseLessonPlanStreamUpdate({
    required this.rawText,
    this.lessonPlan,
    this.done = false,
  });

  final String rawText;
  final CourseLessonPlan? lessonPlan;
  final bool done;
}

enum SubmoduleGenerationStage {
  queued,
  connecting,
  structuring,
  writingLesson,
  addingPractice,
  addingReflection,
  complete,
}

class SubmoduleGenerationStreamUpdate {
  const SubmoduleGenerationStreamUpdate({
    required this.rawText,
    required this.previewText,
    required this.stage,
    required this.generatedItemCount,
    this.lesson,
    this.done = false,
  });

  final String rawText;
  final String previewText;
  final SubmoduleGenerationStage stage;
  final int generatedItemCount;
  final LessonDraft? lesson;
  final bool done;
}

class SubmoduleGenerationPolicy {
  const SubmoduleGenerationPolicy({this.maxConcurrentSubmodules = 3})
    : assert(maxConcurrentSubmodules > 0);

  final int maxConcurrentSubmodules;

  Future<void> run({
    required int taskCount,
    required Future<void> Function(int index) task,
  }) async {
    if (taskCount <= 0) return;

    var nextIndex = 0;
    Object? firstError;
    StackTrace? firstStackTrace;

    Future<void> worker() async {
      while (nextIndex < taskCount) {
        final index = nextIndex++;
        try {
          await task(index);
        } catch (error, stackTrace) {
          firstError ??= error;
          firstStackTrace ??= stackTrace;
        }
      }
    }

    final workerCount = taskCount < maxConcurrentSubmodules
        ? taskCount
        : maxConcurrentSubmodules;
    await Future.wait([
      for (var index = 0; index < workerCount; index++) worker(),
    ]);

    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStackTrace!);
    }
  }
}

class CourseGenerationService {
  const CourseGenerationService({
    required InferenceRouter router,
    this.submoduleGenerationPolicy = const SubmoduleGenerationPolicy(),
    this.requestTimeout = const Duration(minutes: 3),
  }) : _router = router;

  final InferenceRouter _router;
  final SubmoduleGenerationPolicy submoduleGenerationPolicy;
  final Duration requestTimeout;

  static const _jsonEncoder = JsonEncoder.withIndent('  ');
  static const _lessonPlanMaxOutputTokens = 4096;

  Future<InferenceResponse> _completeWithTimeout(InferenceRequest request) {
    final cancellationToken = InferenceCancellationToken();
    return _router
        .complete(request.withCancellationToken(cancellationToken))
        .timeout(
          requestTimeout,
          onTimeout: () {
            cancellationToken.cancel(
              'Kaiwe stopped the inference request after ${requestTimeout.inSeconds} seconds.',
            );
            throw TimeoutException(
              'Gemma did not finish before Kaiwe\'s generation timeout.',
              requestTimeout,
            );
          },
        );
  }

  Stream<InferenceStreamChunk> _streamWithTimeout(InferenceRequest request) {
    final cancellationToken = InferenceCancellationToken();
    final source = _router
        .completeStream(request.withCancellationToken(cancellationToken))
        .timeout(
          requestTimeout,
          onTimeout: (sink) {
            cancellationToken.cancel(
              'Kaiwe stopped the inference stream after ${requestTimeout.inSeconds} seconds.',
            );
            sink.addError(
              TimeoutException(
                'Gemma stopped responding before Kaiwe\'s generation timeout.',
                requestTimeout,
              ),
            );
            sink.close();
          },
        );
    StreamSubscription<InferenceStreamChunk>? subscription;
    late final StreamController<InferenceStreamChunk> controller;
    controller = StreamController<InferenceStreamChunk>(
      sync: true,
      onListen: () {
        subscription = source.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
      },
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: () {
        // Cancel inference before awaiting source teardown so a transport that
        // is waiting on this token cannot deadlock stream cancellation.
        cancellationToken.cancel(
          'Kaiwe stopped consuming the inference stream.',
        );
        final activeSubscription = subscription;
        if (activeSubscription != null) {
          unawaited(activeSubscription.cancel());
        }
      },
    );
    return controller.stream;
  }

  Future<LearnPackage> generate({
    required String title,
    required String subject,
    required String grade,
    required String curriculum,
    required String sourceMaterial,
    List<InferenceAttachment> sourceAttachments = const [],
  }) async {
    final lessonPlan = await generateLessonPlan(
      title: title,
      subject: subject,
      grade: grade,
      curriculum: curriculum,
      sourceMaterial: sourceMaterial,
      sourceAttachments: sourceAttachments,
    );
    return generateCourseFromLessonPlan(lessonPlan);
  }

  Future<CourseLessonPlan> generateLessonPlan({
    required String title,
    required String subject,
    required String grade,
    required String curriculum,
    required String sourceMaterial,
    List<InferenceAttachment> sourceAttachments = const [],
  }) async {
    final response = await _completeWithTimeout(
      InferenceRequest(
        systemPrompt: PromptTemplates.generateLessonPlan,
        prompt: _lessonPlanPrompt(
          title: title,
          subject: subject,
          grade: grade,
          curriculum: curriculum,
          sourceMaterial: sourceMaterial,
        ),
        expectedSchema: _lessonPlanSchema,
        attachments: sourceAttachments,
        purpose: 'generate_lesson_plan',
        maxOutputTokens: _lessonPlanMaxOutputTokens,
      ),
    );
    try {
      return _lessonPlanFromResponse(
        response,
        title: title,
        subject: subject,
        grade: grade,
        curriculum: curriculum,
      );
    } on CourseGenerationException catch (error, stackTrace) {
      GenerationDebugLog.error(
        '[Parser]',
        'lesson plan response needs repair',
        error,
        stackTrace,
        {
          'structuredShape': _generatedJsonShape(response.structured),
          'rawLength': response.text.length,
        },
      );
      return _repairLessonPlanResponse(
        rawText: response.text,
        structured: response.structured,
        initialFailure: error,
        title: title,
        subject: subject,
        grade: grade,
        curriculum: curriculum,
        sourceMaterial: sourceMaterial,
        sourceAttachments: sourceAttachments,
      );
    }
  }

  Stream<CourseLessonPlanStreamUpdate> streamLessonPlan({
    required String title,
    required String subject,
    required String grade,
    required String curriculum,
    required String sourceMaterial,
    List<InferenceAttachment> sourceAttachments = const [],
  }) async* {
    final prompt = _lessonPlanPrompt(
      title: title,
      subject: subject,
      grade: grade,
      curriculum: curriculum,
      sourceMaterial: sourceMaterial,
    );
    GenerationDebugLog.generation('lesson plan stream start', {
      'phase': 'lessonPlan',
      'title': title,
      'subject': subject,
      'grade': grade,
      'curriculum': curriculum,
      'sourceLength': sourceMaterial.length,
      'attachments': sourceAttachments.length,
      'prompt': 'generateLessonPlan',
      'promptLength': prompt.length,
      'streaming': true,
    });
    CourseLessonPlan? parsedPlan;
    CourseLessonPlan? validatedFinalPlan;
    CourseGenerationException? terminalParseFailure;
    var latestRawText = '';
    Map<String, Object?> latestStructured = const {};
    var chunkCount = 0;
    await for (final chunk in _streamWithTimeout(
      InferenceRequest(
        systemPrompt: PromptTemplates.generateLessonPlan,
        prompt: prompt,
        expectedSchema: _lessonPlanSchema,
        attachments: sourceAttachments,
        purpose: 'generate_lesson_plan',
        maxOutputTokens: _lessonPlanMaxOutputTokens,
      ),
    )) {
      chunkCount++;
      latestRawText = chunk.accumulatedText;
      final structured = chunk.structured;
      if (structured.isNotEmpty) latestStructured = structured;
      final shouldLogStreamEvent = GenerationDebugLog.shouldSampleStreamEvent(
        chunkCount,
        terminal: chunk.done,
        structured: structured.isNotEmpty,
      );
      if (shouldLogStreamEvent) {
        GenerationDebugLog.generation('lesson plan stream chunk', {
          'chunk': chunkCount,
          'route': chunk.route.name,
          'deltaLength': chunk.textDelta.length,
          'totalLength': latestRawText.length,
          'hasStructured': structured.isNotEmpty,
          'done': chunk.done,
        });
      }
      if (structured.isNotEmpty) {
        final structuredShape = _generatedJsonShape(structured);
        GenerationDebugLog.parser('lesson plan structured payload', {
          'shape': structuredShape,
        });
        try {
          final planJson = _lessonPlanJson(
            structured,
            title: title,
            subject: subject,
            grade: grade,
            curriculum: curriculum,
          );
          final plan = CourseLessonPlan(json: planJson);
          _validateLessonPlan(plan);
          parsedPlan = plan;
          validatedFinalPlan = plan;
          terminalParseFailure = null;
          GenerationDebugLog.parser('lesson plan structured parse success', {
            'rawLength': latestRawText.length,
            'submodules': plan.submodules.length,
            'objectives': plan.objectives.length,
            'goals': plan.goals.length,
          });
        } catch (error, stackTrace) {
          terminalParseFailure = error is CourseGenerationException
              ? error
              : CourseGenerationException(
                  'Gemma did not return valid lesson plan JSON: $error',
                );
          GenerationDebugLog.error(
            '[Parser]',
            'lesson plan structured parse failed',
            error,
            stackTrace,
            {'rawLength': latestRawText.length, 'shape': structuredShape},
          );
        }
      } else {
        try {
          final partial = _partialLessonPlan(
            latestRawText,
            title: title,
            subject: subject,
            grade: grade,
            curriculum: curriculum,
          );
          if (shouldLogStreamEvent || partial != null) {
            GenerationDebugLog.parser('lesson plan partial parse attempted', {
              'rawLength': latestRawText.length,
              'success': partial != null,
              'submodules': partial?.submodules.length,
            });
          }
          if (partial != null) parsedPlan = partial;
        } catch (error, stackTrace) {
          GenerationDebugLog.error(
            '[Parser]',
            'lesson plan partial parse failed',
            error,
            stackTrace,
            {'rawLength': latestRawText.length},
          );
        }
      }
      yield CourseLessonPlanStreamUpdate(
        rawText: latestRawText,
        lessonPlan: parsedPlan,
        done:
            chunk.done &&
            validatedFinalPlan != null &&
            terminalParseFailure == null,
      );
    }

    if (validatedFinalPlan == null || terminalParseFailure != null) {
      final rawPreview = _rawResponsePreview(latestRawText);
      final initialFailure =
          terminalParseFailure ??
          CourseGenerationException(
            rawPreview.isEmpty
                ? 'Gemma did not return valid lesson plan JSON.'
                : 'Gemma did not return valid lesson plan JSON. Raw response preview: $rawPreview',
          );
      GenerationDebugLog.parser('lesson plan final response needs repair', {
        'rawLength': latestRawText.length,
        'chunkCount': chunkCount,
        'submodules': parsedPlan?.submodules.length,
        'preview': rawPreview,
      });
      validatedFinalPlan = await _repairLessonPlanResponse(
        rawText: latestRawText,
        structured: latestStructured,
        initialFailure: initialFailure,
        title: title,
        subject: subject,
        grade: grade,
        curriculum: curriculum,
        sourceMaterial: sourceMaterial,
        sourceAttachments: sourceAttachments,
      );
      parsedPlan = validatedFinalPlan;
      yield CourseLessonPlanStreamUpdate(
        rawText: latestRawText,
        lessonPlan: validatedFinalPlan,
        done: true,
      );
    }
    GenerationDebugLog.generation('lesson plan stream end', {
      'chunks': chunkCount,
      'rawLength': latestRawText.length,
      'submodules': validatedFinalPlan.submodules.length,
    });
  }

  CourseLessonPlan _lessonPlanFromResponse(
    InferenceResponse response, {
    required String title,
    required String subject,
    required String grade,
    required String curriculum,
  }) {
    final structured = _requireStructured(response, 'lesson plan');
    final planJson = _lessonPlanJson(
      structured,
      title: title,
      subject: subject,
      grade: grade,
      curriculum: curriculum,
    );
    final plan = CourseLessonPlan(json: planJson);
    _validateLessonPlan(plan);
    return plan;
  }

  Future<CourseLessonPlan> _repairLessonPlanResponse({
    required String rawText,
    required Map<String, Object?> structured,
    required CourseGenerationException initialFailure,
    required String title,
    required String subject,
    required String grade,
    required String curriculum,
    required String sourceMaterial,
    required List<InferenceAttachment> sourceAttachments,
  }) async {
    final candidate = structured.isNotEmpty
        ? _jsonEncoder.convert(structured)
        : rawText;
    final prompt = _lessonPlanRepairPrompt(
      title: title,
      subject: subject,
      grade: grade,
      curriculum: curriculum,
      sourceMaterial: sourceMaterial,
      candidate: candidate,
    );
    GenerationDebugLog.generation('lesson plan repair start', {
      'candidateLength': candidate.length,
      'promptLength': prompt.length,
      'attachments': sourceAttachments.length,
    });
    final response = await _completeWithTimeout(
      InferenceRequest(
        systemPrompt: PromptTemplates.repairLessonPlan,
        prompt: prompt,
        expectedSchema: _lessonPlanSchema,
        attachments: sourceAttachments,
        purpose: 'repair_lesson_plan',
        maxOutputTokens: _lessonPlanMaxOutputTokens,
      ),
    );
    try {
      final plan = _lessonPlanFromResponse(
        response,
        title: title,
        subject: subject,
        grade: grade,
        curriculum: curriculum,
      );
      GenerationDebugLog.generation('lesson plan repair success', {
        'responseLength': response.text.length,
        'submodules': plan.submodules.length,
        'objectives': plan.objectives.length,
      });
      return plan;
    } on CourseGenerationException catch (repairFailure, stackTrace) {
      GenerationDebugLog.error(
        '[Parser]',
        'lesson plan repair failed',
        repairFailure,
        stackTrace,
        {
          'structuredShape': _generatedJsonShape(response.structured),
          'rawLength': response.text.length,
        },
      );
      throw CourseGenerationException(
        '${initialFailure.message} Repair attempt also failed: ${repairFailure.message}',
      );
    }
  }

  Future<LessonDraft> generateSubmodule({
    required String lessonPlanJson,
    required Map<String, dynamic> submoduleJson,
  }) async {
    final title = submoduleJson['title'] as String? ?? 'Untitled submodule';
    final id = submoduleJson['id'] as String? ?? 'unknown-submodule';
    final prompt = _submodulePrompt(
      lessonPlanJson: lessonPlanJson,
      submoduleJson: submoduleJson,
    );
    GenerationDebugLog.submodule('request start', {
      'id': id,
      'title': title,
      'prompt': 'generateSubmodule',
      'promptLength': prompt.length,
      'lessonPlanJsonLength': lessonPlanJson.length,
      'streaming': false,
    });
    final startedAt = DateTime.now();
    try {
      final response = await _completeWithTimeout(_submoduleRequest(prompt));
      GenerationDebugLog.submodule('response received', {
        'id': id,
        'title': title,
        'route': response.route.name,
        'responseLength': response.text.length,
        'structuredKeys': response.structured.keys.join(','),
        'elapsedMs': DateTime.now().difference(startedAt).inMilliseconds,
      });
      LessonDraft lesson;
      try {
        final structured = _requireStructured(response, 'submodule');
        lesson = _lessonFromSubmoduleStructured(structured);
      } on CourseGenerationException catch (initialFailure) {
        lesson = await _repairSubmoduleResponse(
          candidateText: response.text,
          initialFailure: initialFailure,
          lessonPlanJson: lessonPlanJson,
          submoduleJson: submoduleJson,
        );
      }
      GenerationDebugLog.parser('submodule parse success', {
        'id': id,
        'title': title,
        'lessonId': lesson.id,
        'blockCount': lesson.blocks.length,
      });
      return lesson;
    } catch (error, stackTrace) {
      GenerationDebugLog.error(
        '[Submodule]',
        'generation failed',
        error,
        stackTrace,
        {
          'id': id,
          'title': title,
          'elapsedMs': DateTime.now().difference(startedAt).inMilliseconds,
        },
      );
      rethrow;
    }
  }

  Stream<SubmoduleGenerationStreamUpdate> streamSubmodule({
    required String lessonPlanJson,
    required Map<String, dynamic> submoduleJson,
  }) async* {
    final title = submoduleJson['title'] as String? ?? 'Untitled submodule';
    final id = submoduleJson['id'] as String? ?? 'unknown-submodule';
    final prompt = _submodulePrompt(
      lessonPlanJson: lessonPlanJson,
      submoduleJson: submoduleJson,
    );
    final startedAt = DateTime.now();
    GenerationDebugLog.submodule('stream request start', {
      'id': id,
      'title': title,
      'prompt': 'generateSubmodule',
      'promptLength': prompt.length,
      'lessonPlanJsonLength': lessonPlanJson.length,
      'streaming': true,
    });

    LessonDraft? parsedLesson;
    var latestRawText = '';
    var chunkCount = 0;
    try {
      await for (final chunk in _streamWithTimeout(_submoduleRequest(prompt))) {
        chunkCount++;
        latestRawText = chunk.accumulatedText;
        if (chunk.structured.isNotEmpty) {
          parsedLesson = _lessonFromSubmoduleStructured(chunk.structured);
        }
        final previewText = _submodulePreviewText(latestRawText);
        yield SubmoduleGenerationStreamUpdate(
          rawText: latestRawText,
          previewText: previewText,
          stage: _submoduleStage(latestRawText, previewText, parsedLesson),
          generatedItemCount: _submoduleItemCount(latestRawText),
          lesson: parsedLesson,
          done: chunk.done && parsedLesson != null,
        );
      }

      if (parsedLesson == null) {
        final initialFailure = CourseGenerationException(
          'Gemma did not return valid submodule JSON. '
          'Raw response preview: ${_rawResponsePreview(latestRawText)}',
        );
        parsedLesson = await _repairSubmoduleResponse(
          candidateText: latestRawText,
          initialFailure: initialFailure,
          lessonPlanJson: lessonPlanJson,
          submoduleJson: submoduleJson,
        );
        final previewText = _submodulePreviewText(latestRawText);
        yield SubmoduleGenerationStreamUpdate(
          rawText: latestRawText,
          previewText: previewText,
          stage: SubmoduleGenerationStage.complete,
          generatedItemCount: parsedLesson.blocks.length,
          lesson: parsedLesson,
          done: true,
        );
      }
      GenerationDebugLog.submodule('stream response end', {
        'id': id,
        'title': title,
        'chunks': chunkCount,
        'responseLength': latestRawText.length,
        'blockCount': parsedLesson.blocks.length,
        'elapsedMs': DateTime.now().difference(startedAt).inMilliseconds,
      });
    } catch (error, stackTrace) {
      GenerationDebugLog.error(
        '[Submodule]',
        'stream generation failed',
        error,
        stackTrace,
        {
          'id': id,
          'title': title,
          'chunks': chunkCount,
          'elapsedMs': DateTime.now().difference(startedAt).inMilliseconds,
        },
      );
      rethrow;
    }
  }

  Future<LearnPackage> generateCourseFromLessonPlan(
    CourseLessonPlan lessonPlan,
  ) async {
    _validateLessonPlan(lessonPlan);
    GenerationDebugLog.generation('course generation from plan start', {
      'submodules': lessonPlan.submodules.length,
      'mode': 'bounded_parallel',
      'maxConcurrentSubmodules':
          submoduleGenerationPolicy.maxConcurrentSubmodules,
    });
    final lessonPlanJson = _jsonEncoder.convert(lessonPlan.json);
    final lessons = List<LessonDraft?>.filled(
      lessonPlan.submodules.length,
      null,
    );
    await submoduleGenerationPolicy.run(
      taskCount: lessonPlan.submodules.length,
      task: (index) async {
        final submodule = lessonPlan.submodules[index];
        GenerationDebugLog.submodule('course generation submodule start', {
          'index': index,
          'title': submodule['title'],
        });
        lessons[index] = await generateSubmodule(
          lessonPlanJson: lessonPlanJson,
          submoduleJson: submodule,
        );
      },
    );

    final courseId = KaiweIdentifiers.generate();
    final course = lessonPlan.applyToCourse(
      CourseDraft(
        id: courseId,
        title: lessonPlan.title,
        subject: lessonPlan.subject,
        grade: lessonPlan.grade,
        curriculum: lessonPlan.curriculum,
        language: lessonPlan.language,
        overview: lessonPlan.overview,
        objectives: lessonPlan.objectives,
        lessons: const [],
        masteryRule: lessonPlan.masteryRule,
        tutorGoals: lessonPlan.tutorGoals,
      ),
      lessons: lessons.cast<LessonDraft>(),
    );
    final package = CourseIconSelector.applyAutomaticSelection(
      LearnDocument.fromPackage(
        LearnPackage(
          manifest: LearnManifest(
            packageId: courseId,
            version: '1.0.0',
            entrypoint: 'course.json',
            createdBy: 'Kaiwe Studio / Gemma 4',
            assets: const [],
          ),
          course: course,
          assetBytes: const {},
        ),
      ).toLearnPackage(),
    );
    final validation = const LearnValidator().validate(
      package,
      level: LearnValidationLevel.preview,
    );
    if (!validation.isValid) {
      throw CourseGenerationException(
        validation.issues.map((issue) => issue.message).join(' '),
      );
    }
    return package;
  }

  InferenceRequest _submoduleRequest(String prompt) {
    return InferenceRequest(
      systemPrompt: PromptTemplates.generateSubmodule,
      prompt: prompt,
      context: const {'availablePrimitives': _availablePrimitives},
      expectedSchema: _submoduleSchema,
      purpose: 'generate_submodule',
      maxOutputTokens: 2200,
    );
  }

  Future<LessonDraft> _repairSubmoduleResponse({
    required String candidateText,
    required CourseGenerationException initialFailure,
    required String lessonPlanJson,
    required Map<String, dynamic> submoduleJson,
  }) async {
    final recoveredText = _extractJsonStringFields(
      candidateText,
      'content',
      allowPartial: false,
    ).where((value) => value.trim().isNotEmpty).join('\n\n');
    final repairPrompt =
        '''
Repair the candidate into one complete valid Kaiwe submodule JSON object.

Target submodule:
${_jsonEncoder.convert(submoduleJson)}

Lesson context:
${_boundedRepairText(_compactLessonPlanJson(lessonPlanJson), maxLength: 900)}

Malformed candidate recovered lesson text:
${_boundedRepairText(recoveredText, maxLength: 900)}

Required shape:
{
  "id": "stable string id",
  "title": "submodule title",
  "content": [
    {"id": "block-id", "type": "markdown", "content": "## Heading\\n\\nShort lesson text", "config": null},
    {"id": "quiz-id", "type": "quiz", "content": {"questions": [{"id": "q1", "questionType": "singleChoice", "question": "Short question?", "options": [{"id": "a", "text": "A"}, {"id": "b", "text": "B"}, {"id": "c", "text": "C"}, {"id": "d", "text": "D"}], "correctIndex": 0, "hint": "Short hint", "explanations": {"0": "Why A", "1": "Why not B", "2": "Why not C", "3": "Why not D"}}]}, "config": {"mastery": true, "shuffleOptions": false, "feedbackMode": "afterAnswer"}},
    {"id": "reflection-id", "type": "textInput", "content": {"prompt": "Reflection prompt"}, "config": null}
  ]
}

Every id and type must be a quoted string. Use exactly these three content items,
one quiz question, and four quiz options. Keep the markdown under 100 words. Remove
trailing commas. Return JSON only with no markdown fence or explanation.
''';
    GenerationDebugLog.submodule('repair request start', {
      'title': submoduleJson['title'],
      'candidateLength': candidateText.length,
      'promptLength': repairPrompt.length,
    });
    final repaired = await _completeWithTimeout(
      InferenceRequest(
        systemPrompt: PromptTemplates.generateSubmodule,
        prompt: repairPrompt,
        expectedSchema: _submoduleSchema,
        purpose: 'repair_submodule',
        maxOutputTokens: 2200,
      ),
    );
    try {
      return _lessonFromSubmoduleStructured(
        _requireStructured(repaired, 'submodule'),
      );
    } on CourseGenerationException catch (repairFailure) {
      final salvaged = _salvageSubmoduleResponse(
        candidateText: candidateText,
        repairText: repaired.text,
        submoduleJson: submoduleJson,
      );
      if (salvaged != null) {
        GenerationDebugLog.submodule('salvaged truncated response', {
          'title': submoduleJson['title'],
          'blockCount': salvaged.blocks.length,
        });
        return salvaged;
      }
      throw CourseGenerationException(
        '${initialFailure.message} Repair attempt also failed: ${repairFailure.message}',
      );
    }
  }

  LessonDraft? _salvageSubmoduleResponse({
    required String candidateText,
    required String repairText,
    required Map<String, dynamic> submoduleJson,
  }) {
    final recoveredContent = <String>[
      ..._extractJsonStringFields(repairText, 'content', allowPartial: false),
      ..._extractJsonStringFields(
        candidateText,
        'content',
        allowPartial: false,
      ),
    ].where((value) => value.trim().isNotEmpty).toList();
    if (recoveredContent.isEmpty) return null;

    final id = (submoduleJson['id'] as String? ?? 'submodule').trim();
    final title = (submoduleJson['title'] as String? ?? 'Lesson').trim();
    final question = _extractJsonStringField(
      repairText.isNotEmpty ? repairText : candidateText,
      'question',
      allowPartial: false,
    );
    final optionTexts = <String>[
      ..._extractJsonStringFields(repairText, 'text', allowPartial: false),
      ..._extractJsonStringFields(candidateText, 'text', allowPartial: false),
    ].where((value) => value.trim().isNotEmpty).toSet().take(4).toList();
    final content = <Map<String, Object?>>[
      {
        'id': '$id-lesson',
        'type': 'markdown',
        'content': recoveredContent.first,
        'config': null,
      },
      if (question != null &&
          question.trim().isNotEmpty &&
          optionTexts.length >= 2)
        {
          'id': '$id-check',
          'type': 'quiz',
          'content': {
            'questions': [
              {
                'id': '$id-check-question',
                'question': question,
                'options': [
                  for (var index = 0; index < optionTexts.length; index++)
                    {
                      'id': '$id-check-option-${index + 1}',
                      'text': optionTexts[index],
                    },
                ],
                'correctIndex': 0,
                'hint': 'Review the lesson explanation and try again.',
              },
            ],
          },
          'config': null,
        },
      {
        'id': '$id-reflection',
        'type': 'textInput',
        'content': {'prompt': 'What is one key idea you learned about $title?'},
        'config': null,
      },
    ];

    try {
      return LessonDraft.fromJson({
        'id': id,
        'title': title,
        'content': content,
      });
    } catch (_) {
      return null;
    }
  }

  LessonDraft _lessonFromSubmoduleStructured(Map<String, Object?> structured) {
    final nested = structured['submodule'];
    final submodule = nested is Map
        ? Map<String, dynamic>.from(nested)
        : Map<String, dynamic>.from(structured);
    return LessonDraft.fromJson(submodule);
  }

  String _submodulePreviewText(String rawText) {
    return _extractJsonStringFields(
      rawText,
      'content',
      allowPartial: true,
    ).where((text) => text.trim().isNotEmpty).join('\n\n');
  }

  int _submoduleItemCount(String rawText) {
    return _submoduleTypePattern.allMatches(rawText).length;
  }

  SubmoduleGenerationStage _submoduleStage(
    String rawText,
    String previewText,
    LessonDraft? lesson,
  ) {
    if (lesson != null) return SubmoduleGenerationStage.complete;
    if (_reflectionTypePattern.hasMatch(rawText)) {
      return SubmoduleGenerationStage.addingReflection;
    }
    if (_quizTypePattern.hasMatch(rawText)) {
      return SubmoduleGenerationStage.addingPractice;
    }
    if (previewText.trim().isNotEmpty) {
      return SubmoduleGenerationStage.writingLesson;
    }
    if (rawText.trim().isNotEmpty) {
      return SubmoduleGenerationStage.structuring;
    }
    return SubmoduleGenerationStage.connecting;
  }

  static final _submoduleTypePattern = RegExp(
    r'"type"\s*:\s*"(?:markdown|quiz|textInput)"',
  );
  static final _quizTypePattern = RegExp(r'"type"\s*:\s*"quiz"');
  static final _reflectionTypePattern = RegExp(r'"type"\s*:\s*"textInput"');

  Map<String, dynamic> _requireStructured(
    InferenceResponse response,
    String label,
  ) {
    final structured = response.structured;
    if (structured.isEmpty) {
      final rawPreview = _rawResponsePreview(response.text);
      throw CourseGenerationException(
        rawPreview.isEmpty
            ? 'Gemma did not return valid $label JSON.'
            : 'Gemma did not return valid $label JSON. Raw response preview: $rawPreview',
      );
    }
    return Map<String, dynamic>.from(structured);
  }

  Map<String, dynamic> _lessonPlanJson(
    Map<String, Object?> structured, {
    required String title,
    required String subject,
    required String grade,
    required String curriculum,
  }) {
    final nested = structured['lessonPlan'];
    final planJson = nested is Map
        ? Map<String, dynamic>.from(nested)
        : Map<String, dynamic>.from(structured);
    planJson
      ..putIfAbsent('title', () => title)
      ..putIfAbsent('subject', () => subject)
      ..putIfAbsent('grade', () => grade)
      ..putIfAbsent('curriculum', () => curriculum)
      ..putIfAbsent('language', () => 'English');
    if (nested is String) {
      planJson['lessonPlan'] = nested;
    }
    final content = planJson['content'];
    if (content is String && content.trim().isNotEmpty) {
      planJson.putIfAbsent('lessonPlan', () => content);
    }
    return _repairLessonPlanJson(planJson);
  }

  Map<String, dynamic> _repairLessonPlanJson(Map<String, dynamic> planJson) {
    _normalizeStringListField(planJson, 'objectives', [
      'objectives',
      'learningObjectives',
      'learningOutcomes',
      'outcomes',
    ]);
    _normalizeStringListField(planJson, 'goals', [
      'goals',
      'learningGoals',
      'tutorGoals',
    ]);
    _normalizeListField(planJson, 'subModules', [
      'subModules',
      'submodules',
      'sub_modules',
      'modules',
      'lessons',
    ]);

    if (CourseLessonPlan(json: planJson).submodules.isEmpty) {
      final markdown = CourseLessonPlan(json: planJson).lessonPlanMarkdown;
      final derivedTitles = _submoduleTitlesFromMarkdown(markdown);
      planJson['subModules'] = derivedTitles.isEmpty
          ? [(planJson['title'] as String? ?? 'Lesson').trim()]
          : derivedTitles;
    }

    final objectives = _stringListFromRaw(planJson['objectives']).toList();
    final submodules = CourseLessonPlan(json: planJson).submodules;
    final title = (planJson['title'] as String? ?? 'this lesson').trim();
    final subject = (planJson['subject'] as String? ?? 'the subject').trim();
    final firstSubmoduleTitle = submodules.isEmpty
        ? ''
        : (submodules.first['title'] as String? ?? '').trim();
    final secondSubmoduleTitle = submodules.length < 2
        ? ''
        : (submodules[1]['title'] as String? ?? '').trim();

    final derivedObjectives = [
      if (firstSubmoduleTitle.isNotEmpty)
        'Students will be able to explain $firstSubmoduleTitle in the context of $title.',
      if (secondSubmoduleTitle.isNotEmpty)
        'Students will be able to apply ideas from $secondSubmoduleTitle through simple classroom practice.',
      'Students will be able to describe key ideas in $title using age-appropriate $subject examples.',
      'Learners will be able to connect $title to familiar classroom and everyday situations.',
    ];
    for (final objective in derivedObjectives) {
      if (objectives.length >= 2) break;
      _addUniqueString(objectives, objective);
    }
    planJson['objectives'] = objectives;

    final goals = _stringListFromRaw(planJson['goals']).toList();
    if (goals.isEmpty) {
      final goalSource = firstSubmoduleTitle.isEmpty
          ? title
          : firstSubmoduleTitle;
      goals.add(
        'Guide students to understand $goalSource with clear examples and checks for understanding.',
      );
      planJson['goals'] = goals;
    }

    return planJson;
  }

  List<String> _submoduleTitlesFromMarkdown(String markdown) {
    final titles = <String>[];
    const genericHeadings = {
      'assessment',
      'conclusion',
      'objectives',
      'overview',
      'resources',
      'summary',
      'teacher notes',
    };
    final headingPattern = RegExp(r'^##\s+(.+?)\s*$');
    for (final line in markdown.split(RegExp(r'\r?\n'))) {
      final title =
          headingPattern.firstMatch(line.trim())?.group(1)?.trim() ?? '';
      if (title.isEmpty || genericHeadings.contains(title.toLowerCase())) {
        continue;
      }
      _addUniqueString(titles, title);
      if (titles.length == 6) break;
    }
    return titles;
  }

  void _normalizeStringListField(
    Map<String, dynamic> json,
    String canonicalKey,
    List<String> keys,
  ) {
    for (final key in keys) {
      final values = _stringListFromRaw(json[key]);
      if (values.isNotEmpty) {
        json[canonicalKey] = values;
        return;
      }
    }
  }

  void _normalizeListField(
    Map<String, dynamic> json,
    String canonicalKey,
    List<String> keys,
  ) {
    for (final key in keys) {
      final raw = json[key];
      if (raw is List && raw.isNotEmpty) {
        json[canonicalKey] = raw;
        return;
      }
      final values = _stringListFromRaw(raw);
      if (values.isNotEmpty) {
        json[canonicalKey] = values;
        return;
      }
    }
  }

  CourseLessonPlan? _partialLessonPlan(
    String rawText, {
    required String title,
    required String subject,
    required String grade,
    required String curriculum,
  }) {
    final lessonPlan = _extractJsonStringField(
      rawText,
      'lessonPlan',
      allowPartial: true,
    );
    if (lessonPlan == null || lessonPlan.trim().isEmpty) return null;
    return CourseLessonPlan(
      json: {
        'title': title,
        'subject': subject,
        'grade': grade,
        'curriculum': curriculum,
        'language': 'English',
        'lessonPlan': lessonPlan,
        'objectives': _extractJsonStringArray(rawText, 'objectives'),
        'goals': _extractJsonStringArray(rawText, 'goals'),
        'subModules': _extractJsonStringArray(rawText, 'subModules'),
      },
    );
  }

  String? _extractJsonStringField(
    String text,
    String key, {
    required bool allowPartial,
  }) {
    final keyIndex = text.indexOf('"$key"');
    if (keyIndex < 0) return null;
    final colonIndex = text.indexOf(':', keyIndex);
    if (colonIndex < 0) return null;
    final startQuote = text.indexOf('"', colonIndex + 1);
    if (startQuote < 0) return null;
    final buffer = StringBuffer();
    var escaped = false;
    for (var index = startQuote + 1; index < text.length; index++) {
      final char = text[index];
      if (escaped) {
        buffer.write('\\$char');
        escaped = false;
        continue;
      }
      if (char == '\\') {
        escaped = true;
        continue;
      }
      if (char == '"') return _decodeJsonString(buffer.toString());
      buffer.write(char);
    }
    if (!allowPartial || buffer.isEmpty) return null;
    return _decodePartialJsonString(buffer.toString());
  }

  List<String> _extractJsonStringArray(String text, String key) {
    final keyIndex = text.indexOf('"$key"');
    if (keyIndex < 0) return const [];
    final colonIndex = text.indexOf(':', keyIndex);
    if (colonIndex < 0) return const [];
    final arrayStart = text.indexOf('[', colonIndex + 1);
    if (arrayStart < 0) return const [];
    final values = <String>[];
    var index = arrayStart + 1;
    while (index < text.length) {
      if (text[index] == ']') break;
      if (text[index] != '"') {
        index++;
        continue;
      }
      final start = index;
      final buffer = StringBuffer();
      var escaped = false;
      index++;
      var closed = false;
      while (index < text.length) {
        final char = text[index];
        if (escaped) {
          buffer.write('\\$char');
          escaped = false;
        } else if (char == '\\') {
          escaped = true;
        } else if (char == '"') {
          closed = true;
          index++;
          break;
        } else {
          buffer.write(char);
        }
        index++;
      }
      if (!closed) {
        index = start + 1;
        break;
      }
      values.add(_decodeJsonString(buffer.toString()));
    }
    return values;
  }

  List<String> _extractJsonStringFields(
    String text,
    String key, {
    required bool allowPartial,
  }) {
    final values = <String>[];
    final quotedKey = '"$key"';
    var searchStart = 0;

    while (searchStart < text.length) {
      final keyIndex = text.indexOf(quotedKey, searchStart);
      if (keyIndex < 0) break;
      searchStart = keyIndex + quotedKey.length;
      if (keyIndex > 0 && text[keyIndex - 1] == '\\') continue;

      final colonIndex = text.indexOf(':', searchStart);
      if (colonIndex < 0) break;
      var valueStart = colonIndex + 1;
      while (valueStart < text.length &&
          _isJsonWhitespace(text.codeUnitAt(valueStart))) {
        valueStart++;
      }
      if (valueStart >= text.length) break;
      if (text[valueStart] != '"') continue;

      final buffer = StringBuffer();
      var escaped = false;
      var closed = false;
      var index = valueStart + 1;
      for (; index < text.length; index++) {
        final character = text[index];
        if (escaped) {
          buffer.write('\\$character');
          escaped = false;
        } else if (character == '\\') {
          escaped = true;
        } else if (character == '"') {
          closed = true;
          index++;
          break;
        } else {
          buffer.write(character);
        }
      }

      if (closed) {
        values.add(_decodeJsonString(buffer.toString()));
        searchStart = index;
      } else {
        if (allowPartial && buffer.isNotEmpty) {
          values.add(_decodePartialJsonString(buffer.toString()));
        }
        break;
      }
    }
    return values;
  }

  bool _isJsonWhitespace(int character) {
    return character == 0x20 ||
        character == 0x0a ||
        character == 0x0d ||
        character == 0x09;
  }

  String _decodeJsonString(String encodedBody) {
    try {
      return json.decode('"$encodedBody"') as String;
    } catch (_) {
      return _decodePartialJsonString(encodedBody);
    }
  }

  String _decodePartialJsonString(String encodedBody) {
    return encodedBody
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\r', '\r')
        .replaceAll(r'\t', '\t')
        .replaceAll(r'\"', '"')
        .replaceAll(r'\\', '\\');
  }

  String _rawResponsePreview(String text) {
    final trimmed = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.isEmpty) return '';
    if (trimmed.length <= 700) return trimmed;
    return '${trimmed.substring(0, 700)}...';
  }

  void _validateLessonPlan(CourseLessonPlan plan) {
    if (plan.title.trim().isEmpty ||
        plan.subject.trim().isEmpty ||
        plan.grade.trim().isEmpty ||
        plan.curriculum.trim().isEmpty ||
        plan.language.trim().isEmpty) {
      throw const CourseGenerationException(
        'Gemma lesson plan is missing course metadata.',
      );
    }
    if (plan.objectives.length < 2) {
      throw const CourseGenerationException(
        'Gemma lesson plan needs at least two objectives.',
      );
    }
    if (plan.submodules.isEmpty) {
      throw const CourseGenerationException(
        'Gemma lesson plan needs at least one submodule.',
      );
    }
    if (plan.goals.isEmpty && plan.tutorGoals.isEmpty) {
      throw const CourseGenerationException(
        'Gemma lesson plan needs at least one goal.',
      );
    }
  }

  String _lessonPlanPrompt({
    required String title,
    required String subject,
    required String grade,
    required String curriculum,
    required String sourceMaterial,
  }) {
    final material = sourceMaterial.trim().isEmpty
        ? 'No teacher notes were provided. Create lesson notes from the course metadata.'
        : sourceMaterial.trim();
    return '''
Create the full lesson-note and submodule plan for a Kaiwe .learn course.

Course metadata:
- Title: $title
- Subject: $subject
- Grade: $grade
- Curriculum: $curriculum

Teacher/source material:
"""
$material
"""

If source images or audio are attached to this request, inspect the attached media directly. Do not say OCR is pending. Treat attached images/audio as primary lesson source material.

Return only valid JSON with this shape:
{
  "title": "$title",
  "objectives": ["Students will be able to ...", "Students should be able to ...", "Learners will be able to ..."],
  "goals": ["Tutor goal 1", "Tutor goal 2"],
  "subModules": ["Submodule title", "Submodule title", "Submodule title"],
  "content": "Teacher-facing lesson plan body using only the allowed Markdown subset below. Do not start with an H1 or repeat the title. Include topic overview, teaching sequence, examples, checks, and teacher notes."
}

Rules:
- Return JSON only. No markdown fence. No explanation before or after.
- Keep title, objectives, goals, subModules, and content separate, in that order.
- title is the course or lesson title.
- content is a full teacher-editable markdown document, but it must not include the title as an H1.
- Keep content focused enough to fit in 700 to 1200 words and finish the complete JSON object.
- Start content with the actual body content, usually a short overview or an H2 section.
- Allowed Markdown subset for content: ## headings, ### headings, plain paragraphs, - bullets, 1. numbered lists, **bold**, *italic*, and LaTeX math only when the course genuinely requires mathematical notation.
- Do not use # H1 headings, #### headings, ##### headings, tables, blockquotes, footnotes, HTML, escaped markdown, or dollar-prefixed placeholder tokens.
- Use LaTeX only for real formulas, equations, fractions, variables, or scientific notation. Do not wrap ordinary labels, ordinary words, or plain numbers in "\$...\$".
- Normal currency/amount text such as "\$1" must remain plain text and must not be treated as a formula.
- Never emit "\$1", "\\\$1", "#1", "hash one", or placeholder numbering artifacts.
- For lists, write "- item text" or "1. item text" exactly. Do not prefix list text with "\$1".
- Objectives and goals are teacher-editable lists.
- Write objectives in professional teacher-facing language.
- Objectives must be measurable, action-oriented learning outcomes.
- Start objectives with phrases like "Students will be able to", "Students should be able to", or "Learners will be able to".
- Do not write objectives in first person. Avoid "I can", "I will", "We will", and similar student-voice phrasing.
- subModules is only a list of titles. Do not include plans or objects.
- Use 4 to 6 subModules for a full lesson.
- If teacher notes are provided, use them as the source of truth.
- If no notes are provided, create a reasonable lesson from the metadata.
- Ground examples in Nigerian or African student life.
- Do not include audio, image, HTML, CSS, JavaScript, WebView, or unsupported interaction types.
''';
  }

  String _lessonPlanRepairPrompt({
    required String title,
    required String subject,
    required String grade,
    required String curriculum,
    required String sourceMaterial,
    required String candidate,
  }) {
    final boundedSource = _boundedRepairText(
      sourceMaterial.trim().isEmpty
          ? 'No teacher notes were provided.'
          : sourceMaterial.trim(),
      maxLength: 12000,
    );
    final boundedCandidate = _boundedRepairText(candidate, maxLength: 30000);
    return '''
Repair the candidate response into one complete Kaiwe lesson-plan JSON object.

Course metadata:
- Title: $title
- Subject: $subject
- Grade: $grade
- Curriculum: $curriculum

Teacher/source material:
"""
$boundedSource
"""

Malformed or incomplete candidate response:
"""
$boundedCandidate
"""

Required output fields:
- title: "$title"
- objectives: at least two measurable teacher-facing objectives
- goals: at least one tutoring goal
- subModules: one or more concise submodule title strings
- content: full teacher-facing markdown lesson body

Preserve useful candidate content and source facts. Fill missing fields from the
metadata and source material. Return JSON only, with no markdown fence or
explanation.
''';
  }

  String _boundedRepairText(String text, {required int maxLength}) {
    if (text.length <= maxLength) return text;
    return '${text.substring(0, maxLength)}\n[truncated]';
  }

  String _submodulePrompt({
    required String lessonPlanJson,
    required Map<String, dynamic> submoduleJson,
  }) {
    return '''
Generate the complete renderable Kaiwe content for this one submodule.

Relevant lesson plan JSON:
${_compactLessonPlanJson(lessonPlanJson)}

Target submodule JSON:
${_jsonEncoder.convert(submoduleJson)}

Available Kaiwe primitives:
${_jsonEncoder.convert(_availablePrimitives)}

Allowed Markdown subset inside markdown content:
- ## Heading
- ### Subheading
- Plain paragraphs
- - Bullet item
- 1. Numbered item
- **bold** and *italic*
- LaTeX math only for actual formulas/equations/notation

Custom block syntax allowed in markdown content:
- ::highlight ... ::
- ::summary ... ::
- ::description ... ::

Forbidden markdown/content:
- No # H1 headings.
- No #### or ##### headings.
- No "\$1", "\\\$1", "#1", "hash one", tables, HTML, footnotes, or escaped markdown.
- Use LaTeX only for real mathematical or scientific notation. Do not use "\$...\$" for ordinary words, labels, or placeholder values. Normal currency/amount text such as "\$1" must be plain text.
- Do not use ::: triple-colon blocks. Use :: double-colon blocks only.
- Do not put internal ids, JSON, block ids, or metadata inside markdown content.

Return only valid JSON matching LessonDraft:
{
  "id": "same stable id from target submodule",
  "title": "same title from target submodule",
  "content": [
    {"id": "block-id", "type": "markdown", "content": "## Heading\\n\\nShort spoken explanation. Do not repeat the submodule title as the first heading.", "config": null},
    {"id": "highlight-id", "type": "markdown", "content": "::highlight\\nImportant idea\\n::", "config": {"component": "highlight"}},
    {"id": "quiz-id", "type": "quiz", "content": {"questions": [{"id": "question-id", "questionType": "singleChoice", "question": "Question with one correct answer?", "options": [{"id": "option-a", "text": "A"}, {"id": "option-b", "text": "B"}, {"id": "option-c", "text": "C"}, {"id": "option-d", "text": "D"}], "correctIndex": 0, "hint": "Helpful hint", "explanations": {"0": "Why this is correct", "1": "Why this is not correct", "2": "Why this is not correct", "3": "Why this is not correct"}}, {"id": "question-id-2", "questionType": "multipleChoice", "question": "Question with more than one correct answer?", "options": [{"id": "option-2-a", "text": "A"}, {"id": "option-2-b", "text": "B"}, {"id": "option-2-c", "text": "C"}, {"id": "option-2-d", "text": "D"}], "correctIndex": 0, "correctIndexes": [0, 2], "hint": "Helpful hint", "explanations": {"0": "Why this is correct", "1": "Why this is not correct", "2": "Why this is correct", "3": "Why this is not correct"}}]}, "config": {"mastery": true, "shuffleOptions": false, "feedbackMode": "afterAnswer"}},
    {"id": "reflection-id", "type": "textInput", "content": {"prompt": "Short reflection prompt"}, "config": null}
  ]
}

Teaching rules:
- Speak directly to the student as "you".
- Keep narration warm, short, and spoken. Avoid textbook walls of text.
- Start with a concrete Nigerian/African example before abstraction.
- Use only markdown, quiz, and textInput content items.
- Do not repeat the target submodule title inside the first markdown block.
- Include one or two quiz content items where appropriate.
- A single quiz content item may contain multiple questions.
- Vary quiz questions inside the same quiz: use singleChoice for one-correct-answer questions and multipleChoice for select-all-that-apply questions.
- For singleChoice, set questionType to "singleChoice" and use correctIndex.
- For multipleChoice, set questionType to "multipleChoice", set correctIndexes to every correct option index, and also set correctIndex to the first correct option for compatibility.
- Include one textInput reflection.
- Do not generate audioResponse, imageResponse, HTML, CSS, or JavaScript.
''';
  }

  String _compactLessonPlanJson(String lessonPlanJson) {
    try {
      final decoded = json.decode(lessonPlanJson);
      if (decoded is! Map) {
        return _boundedRepairText(lessonPlanJson, maxLength: 2500);
      }
      final source = Map<String, dynamic>.from(decoded);
      final compact = <String, Object?>{
        for (final key in const [
          'title',
          'subject',
          'grade',
          'curriculum',
          'language',
          'objectives',
          'goals',
        ])
          if (source[key] != null) key: source[key],
      };
      final body = source['content'] ?? source['lessonPlan'];
      if (body is String && body.trim().isNotEmpty) {
        compact['planExcerpt'] = _boundedRepairText(body, maxLength: 1800);
      }
      return _jsonEncoder.convert(compact);
    } catch (_) {
      return _boundedRepairText(lessonPlanJson, maxLength: 2500);
    }
  }

  static const _availablePrimitives = [
    {
      'type': 'markdown',
      'rendersAs': ['heading', 'paragraph', 'bulletList', 'numberedList'],
      'notes':
          r'Strict subset only: ##, ###, paragraphs, - bullets, 1. numbered lists, **bold**, *italic*, and LaTeX only for real formulas. No H1, no H4/H5, no tables, no HTML, no escaped markdown, no $1 placeholder tokens.',
    },
    {
      'type': 'markdown',
      'config': {'component': 'highlight'},
      'notes': 'Use ::highlight blocks for key ideas.',
    },
    {
      'type': 'markdown',
      'config': {'component': 'definitions'},
      'notes': 'Use ## Key Definitions followed by - **Term** - meaning.',
    },
    {
      'type': 'quiz',
      'notes':
          'Use quiz content with a questions array. Mix singleChoice and multipleChoice questions inside the same quiz. singleChoice uses correctIndex. multipleChoice uses correctIndexes and a compatibility correctIndex.',
    },
    {
      'type': 'textInput',
      'notes': 'Use for short open reflection or practice prompts.',
    },
  ];

  static const _submoduleSchema = {
    'name': 'kaiwe_submodule',
    'strict': true,
    'schema': {
      'type': 'object',
      'additionalProperties': false,
      'properties': {
        'id': {'type': 'string'},
        'title': {'type': 'string'},
        'content': {
          'type': 'array',
          'minItems': 3,
          'items': {
            'anyOf': [
              {
                'type': 'object',
                'additionalProperties': false,
                'properties': {
                  'id': {'type': 'string'},
                  'type': {'const': 'markdown'},
                  'content': {'type': 'string'},
                  'config': {
                    'anyOf': [
                      {'type': 'null'},
                      {
                        'type': 'object',
                        'additionalProperties': false,
                        'properties': {
                          'component': {
                            'type': 'string',
                            'enum': ['highlight', 'definitions'],
                          },
                        },
                        'required': ['component'],
                      },
                    ],
                  },
                },
                'required': ['id', 'type', 'content', 'config'],
              },
              {
                'type': 'object',
                'additionalProperties': false,
                'properties': {
                  'id': {'type': 'string'},
                  'type': {'const': 'quiz'},
                  'content': {
                    'type': 'object',
                    'additionalProperties': false,
                    'properties': {
                      'questions': {
                        'type': 'array',
                        'minItems': 1,
                        'items': {
                          'anyOf': [
                            {
                              'type': 'object',
                              'additionalProperties': false,
                              'properties': {
                                'id': {'type': 'string'},
                                'questionType': {'const': 'singleChoice'},
                                'question': {'type': 'string'},
                                'options': _quizOptionsSchema,
                                'correctIndex': {'type': 'integer'},
                                'hint': {'type': 'string'},
                                'explanations': _quizExplanationsSchema,
                              },
                              'required': [
                                'id',
                                'questionType',
                                'question',
                                'options',
                                'correctIndex',
                                'hint',
                                'explanations',
                              ],
                            },
                            {
                              'type': 'object',
                              'additionalProperties': false,
                              'properties': {
                                'id': {'type': 'string'},
                                'questionType': {'const': 'multipleChoice'},
                                'question': {'type': 'string'},
                                'options': _quizOptionsSchema,
                                'correctIndex': {'type': 'integer'},
                                'correctIndexes': {
                                  'type': 'array',
                                  'minItems': 2,
                                  'items': {'type': 'integer'},
                                },
                                'hint': {'type': 'string'},
                                'explanations': _quizExplanationsSchema,
                              },
                              'required': [
                                'id',
                                'questionType',
                                'question',
                                'options',
                                'correctIndex',
                                'correctIndexes',
                                'hint',
                                'explanations',
                              ],
                            },
                          ],
                        },
                      },
                    },
                    'required': ['questions'],
                  },
                  'config': {
                    'type': 'object',
                    'additionalProperties': false,
                    'properties': {
                      'mastery': {'type': 'boolean'},
                      'shuffleOptions': {'type': 'boolean'},
                      'feedbackMode': {'const': 'afterAnswer'},
                    },
                    'required': ['mastery', 'shuffleOptions', 'feedbackMode'],
                  },
                },
                'required': ['id', 'type', 'content', 'config'],
              },
              {
                'type': 'object',
                'additionalProperties': false,
                'properties': {
                  'id': {'type': 'string'},
                  'type': {'const': 'textInput'},
                  'content': {
                    'type': 'object',
                    'additionalProperties': false,
                    'properties': {
                      'prompt': {'type': 'string'},
                    },
                    'required': ['prompt'],
                  },
                  'config': {'type': 'null'},
                },
                'required': ['id', 'type', 'content', 'config'],
              },
            ],
          },
        },
      },
      'required': ['id', 'title', 'content'],
    },
  };

  static const _quizOptionsSchema = {
    'type': 'array',
    'minItems': 4,
    'maxItems': 4,
    'items': {
      'type': 'object',
      'additionalProperties': false,
      'properties': {
        'id': {'type': 'string'},
        'text': {'type': 'string'},
      },
      'required': ['id', 'text'],
    },
  };

  static const _quizExplanationsSchema = {
    'type': 'object',
    'additionalProperties': false,
    'properties': {
      '0': {'type': 'string'},
      '1': {'type': 'string'},
      '2': {'type': 'string'},
      '3': {'type': 'string'},
    },
    'required': ['0', '1', '2', '3'],
  };

  static const _lessonPlanSchema = {
    'name': 'kaiwe_lesson_plan',
    'strict': true,
    'schema': {
      'type': 'object',
      'additionalProperties': false,
      'properties': {
        'title': {
          'type': 'string',
          'description': 'Course or lesson title rendered by the UI.',
        },
        'content': {
          'type': 'string',
          'description':
              'Full teacher-facing lesson plan body in markdown. Must not repeat the title as an H1.',
        },
        'objectives': {
          'type': 'array',
          'items': {'type': 'string'},
          'minItems': 2,
        },
        'goals': {
          'type': 'array',
          'items': {'type': 'string'},
          'minItems': 1,
        },
        'subModules': {
          'type': 'array',
          'items': {'type': 'string'},
          'minItems': 1,
        },
      },
      'required': ['title', 'objectives', 'goals', 'subModules', 'content'],
    },
  };
}
