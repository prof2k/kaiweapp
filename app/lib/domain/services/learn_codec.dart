import 'dart:convert';

import '../models/course_draft.dart';
import '../models/learn_package.dart';

class LearnCodec {
  const LearnCodec();

  String encodeCourse(CourseDraft course) {
    return const JsonEncoder.withIndent('  ').convert(course.toJson());
  }

  CourseDraft decodeCourse(String source) {
    return CourseDraft.fromJson(jsonDecode(source) as Map<String, dynamic>);
  }

  String encodeManifest(LearnManifest manifest) {
    return const JsonEncoder.withIndent('  ').convert(manifest.toJson());
  }

  LearnManifest decodeManifest(String source) {
    return LearnManifest.fromJson(jsonDecode(source) as Map<String, dynamic>);
  }
}
