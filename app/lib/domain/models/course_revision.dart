import 'dart:convert';

import 'course_draft.dart';
import 'learn_package.dart';
import 'lesson_block.dart';

class CourseRevision {
  CourseRevision({
    required this.id,
    required this.packageId,
    required this.courseId,
    required DateTime createdAt,
    required this.summary,
    required CourseDraft course,
    LearnManifest? manifest,
    Map<String, List<int>> assetBytes = const {},
  }) : createdAt = createdAt.toUtc(),
       course = _copyCourse(course),
       manifest = manifest == null ? null : _copyManifest(manifest),
       assetBytes = _copyAssetBytes(assetBytes) {
    if (id.trim().isEmpty ||
        packageId.trim().isEmpty ||
        courseId.trim().isEmpty ||
        summary.trim().isEmpty) {
      throw const FormatException('Revision metadata cannot be empty.');
    }
    if (this.course.id != courseId) {
      throw const FormatException('Revision course identity does not match.');
    }
    if (this.manifest != null && this.manifest!.packageId != packageId) {
      throw const FormatException('Revision package identity does not match.');
    }
  }

  static const schemaVersion = 2;

  final String id;
  final String packageId;
  final String courseId;
  final DateTime createdAt;
  final String summary;
  final CourseDraft course;
  final LearnManifest? manifest;
  final Map<String, List<int>> assetBytes;

  bool get hasCompletePackageSnapshot => manifest != null;

  factory CourseRevision.fromJson(Map<String, dynamic> json) {
    final version = json['schemaVersion'];
    if (version != 1 && version != schemaVersion) {
      throw const FormatException('Unsupported course revision schema.');
    }
    final courseJson = json['course'];
    if (courseJson is! Map) {
      throw const FormatException('Revision course snapshot is missing.');
    }
    final manifestJson = json['manifest'];
    final encodedAssets = json['assetBytes'];
    final assetBytes = <String, List<int>>{};
    if (version == schemaVersion && encodedAssets != null) {
      if (encodedAssets is! Map) {
        throw const FormatException('Revision asset snapshot is invalid.');
      }
      for (final entry in encodedAssets.entries) {
        if (entry.key is! String || entry.value is! String) {
          throw const FormatException('Revision asset snapshot is invalid.');
        }
        assetBytes[entry.key as String] = base64Decode(entry.value as String);
      }
    }
    return CourseRevision(
      id: json['id'] as String,
      packageId: json['packageId'] as String,
      courseId: json['courseId'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      summary: json['summary'] as String,
      course: CourseDraft.fromJson(Map<String, dynamic>.from(courseJson)),
      manifest: manifestJson is Map
          ? LearnManifest.fromJson(Map<String, dynamic>.from(manifestJson))
          : null,
      assetBytes: assetBytes,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'schemaVersion': schemaVersion,
      'id': id,
      'packageId': packageId,
      'courseId': courseId,
      'createdAt': createdAt.toIso8601String(),
      'summary': summary,
      'course': course.toJson(),
      if (manifest != null) 'manifest': manifest!.toJson(),
      if (manifest != null)
        'assetBytes': {
          for (final entry in assetBytes.entries)
            entry.key: base64Encode(entry.value),
        },
    };
  }

  String get canonicalCourseJson => canonicalCourse(course);

  static String canonicalCourse(CourseDraft course) {
    return canonicalJson(course.toJson());
  }

  static String canonicalPackage(LearnPackage package) {
    return canonicalJson({
      'manifest': package.manifest.toJson(),
      'course': package.course.toJson(),
      'assetBytes': {
        for (final entry in package.assetBytes.entries)
          entry.key: base64Encode(entry.value),
      },
    });
  }

  static String packageFingerprint(LearnPackage package) {
    return stableFingerprint(canonicalPackage(package));
  }

  static String stableFingerprint(String source) {
    var high = 0x811c;
    var low = 0x9dc5;
    for (final byte in utf8.encode(source)) {
      low ^= byte;
      final lowProduct = low * 0x0193;
      final carry = lowProduct ~/ 0x10000;
      final highProduct = high * 0x0193 + low * 0x0100 + carry;
      low = lowProduct & 0xffff;
      high = highProduct & 0xffff;
    }
    return '${high.toRadixString(16).padLeft(4, '0')}'
        '${low.toRadixString(16).padLeft(4, '0')}';
  }

  static String canonicalJson(Object? value) {
    return jsonEncode(_canonicalize(value));
  }

  static Object? _canonicalize(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return <String, Object?>{
        for (final key in keys) key: _canonicalize(value[key]),
      };
    }
    if (value is Iterable) {
      return value.map(_canonicalize).toList(growable: false);
    }
    return value;
  }

  static CourseDraft _copyCourse(CourseDraft course) {
    return course.copyWith(
      sourceMaterials: List.unmodifiable([
        for (final source in course.sourceMaterials)
          SourceMaterial(
            id: source.id,
            kind: source.kind,
            name: source.name,
            assetPath: source.assetPath,
            extractedText: source.extractedText,
            text: source.text,
          ),
      ]),
      objectives: List<String>.unmodifiable(course.objectives),
      lessons: List.unmodifiable([
        for (final lesson in course.lessons)
          LessonDraft(
            id: lesson.id,
            title: lesson.title,
            summary: lesson.summary,
            blocks: List.unmodifiable([
              for (final block in lesson.blocks) _copyBlock(block),
            ]),
          ),
      ]),
      tutorGoals: List.unmodifiable(course.tutorGoals),
    );
  }

  static LessonBlock _copyBlock(LessonBlock block) {
    final question = block.question;
    return LessonBlock(
      id: block.id,
      type: block.type,
      title: block.title,
      text: block.text,
      items: Map.unmodifiable(block.items),
      question: question == null
          ? null
          : QuestionBlock(
              id: question.id,
              question: question.question,
              options: List<String>.unmodifiable(question.options),
              correctIndex: question.correctIndex,
              hint: question.hint,
              questionType: question.questionType,
              correctIndexes: List<int>.unmodifiable(question.correctIndexes),
              optionIds: List<String>.unmodifiable(question.optionIds),
              explanations: Map<int, String>.unmodifiable(
                question.explanations,
              ),
            ),
      prompt: block.prompt,
    );
  }

  static LearnManifest _copyManifest(LearnManifest manifest) {
    return LearnManifest.fromJson(
      jsonDecode(canonicalJson(manifest.toJson())) as Map<String, dynamic>,
    );
  }

  static Map<String, List<int>> _copyAssetBytes(
    Map<String, List<int>> assetBytes,
  ) {
    return Map.unmodifiable({
      for (final entry in assetBytes.entries)
        entry.key: List<int>.unmodifiable(entry.value),
    });
  }
}
