import '../../domain/models/course_draft.dart';
import '../../domain/models/course_revision.dart';
import '../../domain/models/learn_package.dart';
import 'course_revision_store.dart';

typedef CourseRevisionClock = DateTime Function();

class CourseRevisionRepository {
  CourseRevisionRepository({
    CourseRevisionStore? store,
    CourseRevisionClock? clock,
    this.maxRevisionsPerCourse = 20,
    this.maxTotalRevisions = 100,
  }) : assert(maxRevisionsPerCourse >= 2),
       assert(maxTotalRevisions >= maxRevisionsPerCourse),
       _store = store ?? MemoryCourseRevisionStore(),
       _clock = clock ?? DateTime.now {
    try {
      _revisions.addAll(_store.loadRevisions());
      _sortRevisions();
      _prune();
    } catch (_) {
      _revisions.clear();
    }
  }

  final CourseRevisionStore _store;
  final CourseRevisionClock _clock;
  final int maxRevisionsPerCourse;
  final int maxTotalRevisions;
  final List<CourseRevision> _revisions = [];

  List<CourseRevision> historyFor({
    required String packageId,
    required String courseId,
  }) {
    final matches = _revisions
        .where(
          (revision) =>
              revision.packageId == packageId && revision.courseId == courseId,
        )
        .toList(growable: false);
    return List.unmodifiable(matches.reversed);
  }

  Future<CourseRevision?> recordMutation({
    required LearnPackage previous,
    required LearnPackage next,
    String? summary,
  }) async {
    if (_isSample(previous) || _isSample(next)) return null;
    _requireMatchingIdentity(previous, next);
    if (_samePackage(previous, next)) return null;

    final before = List<CourseRevision>.of(_revisions);
    try {
      final createdAt = _clock().toUtc();
      final existing = historyFor(
        packageId: previous.manifest.packageId,
        courseId: previous.course.id,
      );
      if (existing.isEmpty) {
        _revisions.add(
          _capture(
            package: previous,
            createdAt: createdAt.subtract(const Duration(microseconds: 1)),
            summary: 'Initial saved version',
          ),
        );
      }

      final revision = _capture(
        package: next,
        createdAt: createdAt,
        summary: summary?.trim().isNotEmpty == true
            ? summary!.trim()
            : summarizeMutation(previous.course, next.course),
      );
      _revisions.add(revision);
      _sortRevisions();
      _prune();
      await _store.saveRevisions(List.unmodifiable(_revisions));
      return revision;
    } catch (_) {
      _revisions
        ..clear()
        ..addAll(before);
      rethrow;
    }
  }

  LearnPackage buildRestoredPackage({
    required LearnPackage current,
    required CourseRevision revision,
  }) {
    if (_isSample(current)) {
      throw StateError('Sample courses cannot be restored.');
    }
    if (revision.packageId != current.manifest.packageId ||
        revision.courseId != current.course.id) {
      throw ArgumentError('Revision does not belong to this course.');
    }
    if (!revision.hasCompletePackageSnapshot) {
      return current.copyWith(course: revision.course);
    }
    return LearnPackage(
      manifest: revision.manifest!,
      course: revision.course,
      assetBytes: revision.assetBytes,
    );
  }

  bool isCurrentRevision(LearnPackage package, CourseRevision revision) {
    return revision.packageId == package.manifest.packageId &&
        revision.courseId == package.course.id &&
        (revision.hasCompletePackageSnapshot
            ? CourseRevision.canonicalPackage(package) ==
                  CourseRevision.canonicalPackage(
                    LearnPackage(
                      manifest: revision.manifest!,
                      course: revision.course,
                      assetBytes: revision.assetBytes,
                    ),
                  )
            : _sameCourse(package.course, revision.course));
  }

  Future<void> deleteHistory({
    required String packageId,
    required String courseId,
  }) async {
    final before = List<CourseRevision>.of(_revisions);
    try {
      _revisions.removeWhere(
        (revision) =>
            revision.packageId == packageId && revision.courseId == courseId,
      );
      await _store.saveRevisions(List.unmodifiable(_revisions));
    } catch (_) {
      _revisions
        ..clear()
        ..addAll(before);
      rethrow;
    }
  }

  Future<void> clearAllHistory() async {
    final before = List<CourseRevision>.of(_revisions);
    try {
      _revisions.clear();
      await _store.saveRevisions(const []);
    } catch (_) {
      _revisions
        ..clear()
        ..addAll(before);
      rethrow;
    }
  }

  static String summarizeMutation(CourseDraft previous, CourseDraft next) {
    if (previous.title != next.title &&
        _sameExcept(previous, next, const {'title'})) {
      return 'Renamed course to "${next.title}"';
    }

    final changes = <String>[];
    if (!_sameValues(
      [
        previous.title,
        previous.subject,
        previous.grade,
        previous.curriculum,
        previous.overview,
      ],
      [next.title, next.subject, next.grade, next.curriculum, next.overview],
    )) {
      changes.add('course details');
    }
    if (!_sameJson(previous.sourceMaterials, next.sourceMaterials)) {
      changes.add('source material');
    }
    if (!_sameJson(previous.objectives, next.objectives) ||
        !_sameJson(previous.tutorGoals, next.tutorGoals)) {
      changes.add('objectives and goals');
    }
    if (!_sameJson(previous.lessons, next.lessons)) {
      changes.add('modules');
    }
    if (!_sameJson(previous.masteryRule, next.masteryRule) ||
        previous.language != next.language) {
      changes.add('course settings');
    }
    if (!_sameValues(
      [
        previous.iconId,
        previous.iconAssetPath,
        previous.accentColorHex,
        previous.darkAccentColorHex,
        previous.iconManualOverride,
      ],
      [
        next.iconId,
        next.iconAssetPath,
        next.accentColorHex,
        next.darkAccentColorHex,
        next.iconManualOverride,
      ],
    )) {
      changes.add('course icon');
    }
    return changes.isEmpty ? 'Updated course' : 'Updated ${changes.join(', ')}';
  }

  CourseRevision _capture({
    required LearnPackage package,
    required DateTime createdAt,
    required String summary,
  }) {
    final fingerprint = CourseRevision.packageFingerprint(package);
    final baseId =
        '${package.manifest.packageId}:${createdAt.microsecondsSinceEpoch}:$fingerprint';
    var id = baseId;
    var suffix = 2;
    while (_revisions.any((revision) => revision.id == id)) {
      id = '$baseId:$suffix';
      suffix++;
    }
    return CourseRevision(
      id: id,
      packageId: package.manifest.packageId,
      courseId: package.course.id,
      createdAt: createdAt,
      summary: summary,
      course: package.course,
      manifest: package.manifest,
      assetBytes: package.assetBytes,
    );
  }

  void _prune() {
    final retained = <CourseRevision>[];
    final counts = <String, int>{};
    for (final revision in _revisions.reversed) {
      final identity = '${revision.packageId}\u0000${revision.courseId}';
      final count = counts[identity] ?? 0;
      if (count >= maxRevisionsPerCourse) continue;
      counts[identity] = count + 1;
      retained.add(revision);
      if (retained.length >= maxTotalRevisions) break;
    }
    _revisions
      ..clear()
      ..addAll(retained.reversed);
  }

  void _sortRevisions() {
    _revisions.sort((left, right) {
      final byTime = left.createdAt.compareTo(right.createdAt);
      return byTime != 0 ? byTime : left.id.compareTo(right.id);
    });
  }

  static void _requireMatchingIdentity(
    LearnPackage previous,
    LearnPackage next,
  ) {
    if (previous.manifest.packageId != next.manifest.packageId ||
        previous.course.id != next.course.id) {
      throw ArgumentError('Course mutations must preserve package identity.');
    }
  }

  static bool _isSample(LearnPackage package) {
    return package.manifest.status == LearnPackageStatus.sample;
  }

  static bool _sameCourse(CourseDraft left, CourseDraft right) {
    return CourseRevision.canonicalCourse(left) ==
        CourseRevision.canonicalCourse(right);
  }

  static bool _samePackage(LearnPackage left, LearnPackage right) {
    return CourseRevision.canonicalPackage(left) ==
        CourseRevision.canonicalPackage(right);
  }

  static bool _sameExcept(
    CourseDraft left,
    CourseDraft right,
    Set<String> excludedKeys,
  ) {
    final leftJson = Map<String, dynamic>.from(left.toJson())
      ..removeWhere((key, _) => excludedKeys.contains(key));
    final rightJson = Map<String, dynamic>.from(right.toJson())
      ..removeWhere((key, _) => excludedKeys.contains(key));
    return CourseRevision.canonicalJson(leftJson) ==
        CourseRevision.canonicalJson(rightJson);
  }

  static bool _sameJson(Object? left, Object? right) {
    Object? encodeValue(Object? value) {
      if (value is Iterable) {
        return value
            .map((item) {
              final dynamic candidate = item;
              try {
                return candidate.toJson();
              } catch (_) {
                return item;
              }
            })
            .toList(growable: false);
      }
      final dynamic candidate = value;
      try {
        return candidate.toJson();
      } catch (_) {
        return value;
      }
    }

    return CourseRevision.canonicalJson(encodeValue(left)) ==
        CourseRevision.canonicalJson(encodeValue(right));
  }

  static bool _sameValues(List<Object?> left, List<Object?> right) {
    return CourseRevision.canonicalJson(left) ==
        CourseRevision.canonicalJson(right);
  }
}
