import '../models/learn_package.dart';
import '../models/lesson_block.dart';

enum LearnValidationLevel { draft, preview, export }

class LearnValidationIssue {
  const LearnValidationIssue({
    required this.message,
    required this.level,
    this.id,
  });

  final String message;
  final LearnValidationLevel level;
  final String? id;
}

class LearnValidationResult {
  const LearnValidationResult(this.issues);

  final List<LearnValidationIssue> issues;

  bool get isValid => issues.isEmpty;
}

class LearnValidator {
  const LearnValidator();

  static bool isSafeRelativeBundlePath(
    String path, {
    bool allowDirectory = false,
  }) {
    if (path.isEmpty ||
        path.startsWith('/') ||
        path.contains('\\') ||
        path.contains(':') ||
        path.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
      return false;
    }

    final isDirectory = path.endsWith('/');
    if (isDirectory && !allowDirectory) return false;
    final candidate = isDirectory ? path.substring(0, path.length - 1) : path;
    if (candidate.isEmpty) return false;

    return candidate
        .split('/')
        .every(
          (segment) => segment.isNotEmpty && segment != '.' && segment != '..',
        );
  }

  static bool isSafeAssetPath(String path) {
    return path.startsWith('assets/') &&
        isSafeRelativeBundlePath(path) &&
        path.length > 'assets/'.length;
  }

  LearnValidationResult validate(
    LearnPackage package, {
    LearnValidationLevel level = LearnValidationLevel.draft,
  }) {
    final issues = <LearnValidationIssue>[];
    final seenIds = <String>{};

    void requireId(String id, String label) {
      if (id.trim().isEmpty) {
        issues.add(
          LearnValidationIssue(
            message: '$label is missing an id.',
            level: level,
          ),
        );
        return;
      }
      if (!seenIds.add(id)) {
        issues.add(
          LearnValidationIssue(
            message: 'Duplicate id found: $id.',
            level: level,
            id: id,
          ),
        );
      }
    }

    requireId(package.course.id, 'Course');
    if (level != LearnValidationLevel.draft && package.course.lessons.isEmpty) {
      issues.add(
        LearnValidationIssue(
          message: 'Course needs at least one lesson.',
          level: level,
          id: package.course.id,
        ),
      );
    }
    for (final source in package.course.sourceMaterials) {
      requireId(source.id, 'Source material');
    }
    for (final lesson in package.course.lessons) {
      requireId(lesson.id, 'Lesson');
      if (level != LearnValidationLevel.draft && lesson.title.trim().isEmpty) {
        issues.add(
          LearnValidationIssue(
            message: 'Lesson ${lesson.id} needs a title.',
            level: level,
            id: lesson.id,
          ),
        );
      }
      if (level != LearnValidationLevel.draft && lesson.blocks.isEmpty) {
        issues.add(
          LearnValidationIssue(
            message: 'Lesson ${lesson.id} needs at least one block.',
            level: level,
            id: lesson.id,
          ),
        );
      }
      for (final block in lesson.blocks) {
        requireId(block.id, 'Block');
        _validateBlock(block, level, issues, requireId);
      }
    }
    for (final goal in package.course.tutorGoals) {
      requireId(goal.id, 'Tutor goal');
    }

    if (level == LearnValidationLevel.export) {
      final seenAssetPaths = <String>{};
      for (final asset in package.manifest.assets) {
        if (!isSafeAssetPath(asset.path)) {
          issues.add(
            LearnValidationIssue(
              message:
                  'Asset path is unsafe or outside assets/: ${asset.path}.',
              level: level,
            ),
          );
        }
        if (!seenAssetPaths.add(asset.path)) {
          issues.add(
            LearnValidationIssue(
              message: 'Duplicate asset path: ${asset.path}.',
              level: level,
            ),
          );
        }
        if (!package.assetBytes.containsKey(asset.path)) {
          issues.add(
            LearnValidationIssue(
              message: 'Declared asset is missing bytes: ${asset.path}.',
              level: level,
            ),
          );
        }
      }
      for (final source in package.course.sourceMaterials) {
        final assetPath = source.assetPath?.trim();
        if (assetPath == null || assetPath.isEmpty) continue;
        if (!isSafeAssetPath(assetPath)) {
          issues.add(
            LearnValidationIssue(
              message:
                  'Source material asset path is unsafe or outside assets/: $assetPath.',
              level: level,
              id: source.id,
            ),
          );
        } else if (!seenAssetPaths.contains(assetPath)) {
          issues.add(
            LearnValidationIssue(
              message:
                  'Source material references an undeclared asset: $assetPath.',
              level: level,
              id: source.id,
            ),
          );
        }
      }
      if (package.manifest.entrypoint != 'course.json') {
        issues.add(
          LearnValidationIssue(
            message: 'manifest.json entrypoint must be course.json.',
            level: level,
          ),
        );
      }
    }

    return LearnValidationResult(issues);
  }

  void _validateBlock(
    LessonBlock block,
    LearnValidationLevel level,
    List<LearnValidationIssue> issues,
    void Function(String id, String label) requireId,
  ) {
    if (level == LearnValidationLevel.draft) {
      if (block.question != null) {
        if (block.question!.id != block.id) {
          requireId(block.question!.id, 'Question');
        }
        for (final optionId in block.question!.optionIds) {
          requireId(optionId, 'Quiz option');
        }
      }
      return;
    }

    final hasRenderableContent = switch (block.type) {
      LessonBlockType.heading ||
      LessonBlockType.heading2 ||
      LessonBlockType.heading3 =>
        (block.title ?? block.text ?? '').trim().isNotEmpty,
      LessonBlockType.paragraph ||
      LessonBlockType.bulletList ||
      LessonBlockType.numberedList ||
      LessonBlockType.highlight => (block.text ?? '').trim().isNotEmpty,
      LessonBlockType.definitions => block.items.isNotEmpty,
      LessonBlockType.textInput ||
      LessonBlockType.audioResponse ||
      LessonBlockType.imageResponse => (block.prompt ?? '').trim().isNotEmpty,
      LessonBlockType.multipleChoice => block.question != null,
    };
    if (!hasRenderableContent) {
      issues.add(
        LearnValidationIssue(
          message: 'Block ${block.id} is incomplete for $level.',
          level: level,
          id: block.id,
        ),
      );
    }

    final question = block.question;
    if (question == null) return;
    if (question.id != block.id) {
      requireId(question.id, 'Question');
    }
    if (question.options.length < 2) {
      issues.add(
        LearnValidationIssue(
          message: 'Quiz ${block.id} needs at least two options.',
          level: level,
          id: block.id,
        ),
      );
    }
    final correctIndexes = question.correctIndexes.isEmpty
        ? [question.correctIndex]
        : question.correctIndexes;
    if (correctIndexes.any(
      (index) => index < 0 || index >= question.options.length,
    )) {
      issues.add(
        LearnValidationIssue(
          message: 'Quiz ${block.id} has an invalid correct answer.',
          level: level,
          id: block.id,
        ),
      );
    }
    for (var i = 0; i < question.options.length; i++) {
      if (i < question.optionIds.length) {
        requireId(question.optionIds[i], 'Quiz option');
      }
      if (level == LearnValidationLevel.export &&
          question.options[i].trim().isEmpty) {
        issues.add(
          LearnValidationIssue(
            message: 'Quiz ${block.id} option ${i + 1} is empty.',
            level: level,
            id: block.id,
          ),
        );
      }
    }
  }
}
