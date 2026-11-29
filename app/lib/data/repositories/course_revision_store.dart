import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/course_revision.dart';

abstract interface class CourseRevisionStore {
  List<CourseRevision> loadRevisions();

  Future<void> saveRevisions(List<CourseRevision> revisions);
}

class SharedPreferencesCourseRevisionStore implements CourseRevisionStore {
  const SharedPreferencesCourseRevisionStore(this._preferences);

  static const storageKey = 'kaiwe.course.revisions.v1';
  static const _schemaVersion = 1;

  final SharedPreferences _preferences;

  @override
  List<CourseRevision> loadRevisions() {
    final source = _preferences.getString(storageKey);
    if (source == null || source.isEmpty) return const [];

    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map || decoded['schemaVersion'] != _schemaVersion) {
        throw const FormatException('Unsupported revision store schema.');
      }
      final items = decoded['revisions'];
      if (items is! List) {
        throw const FormatException('Revision store entries are missing.');
      }

      final revisions = <CourseRevision>[];
      var repaired = false;
      for (final item in items) {
        try {
          if (item is! Map) throw const FormatException();
          revisions.add(
            CourseRevision.fromJson(Map<String, dynamic>.from(item)),
          );
        } catch (_) {
          repaired = true;
        }
      }
      if (repaired) unawaited(saveRevisions(revisions));
      return revisions;
    } catch (_) {
      unawaited(_preferences.remove(storageKey));
      return const [];
    }
  }

  @override
  Future<void> saveRevisions(List<CourseRevision> revisions) async {
    final encoded = jsonEncode({
      'schemaVersion': _schemaVersion,
      'revisions': revisions.map((revision) => revision.toJson()).toList(),
    });
    await _preferences.setString(storageKey, encoded);
  }
}

class MemoryCourseRevisionStore implements CourseRevisionStore {
  MemoryCourseRevisionStore([List<CourseRevision> revisions = const []])
    : _revisions = List.of(revisions);

  final List<CourseRevision> _revisions;

  @override
  List<CourseRevision> loadRevisions() => List.of(_revisions);

  @override
  Future<void> saveRevisions(List<CourseRevision> revisions) async {
    _revisions
      ..clear()
      ..addAll(revisions);
  }
}
