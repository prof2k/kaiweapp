import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/sample/default_sample_course_assets.dart';
import 'package:kaiwe/domain/sample/flagship_sample_packages.dart';
import 'package:kaiwe/domain/services/learn_bundle_codec.dart';
import 'package:kaiwe/domain/services/learn_validator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('flagship sample catalog contains three broad, in-depth packages', () {
    final packages = flagshipSamplePackages;

    expect(packages, hasLength(3));
    expect(
      packages.map((package) => package.manifest.packageId).toSet(),
      hasLength(3),
    );
    expect(
      packages.map((package) => package.course.subject).toSet(),
      hasLength(3),
    );

    for (final package in packages) {
      expect(package.manifest.status, LearnPackageStatus.sample);
      expect(package.manifest.createdBy, 'Kaiwe Sample Library');
      expect(package.manifest.version, '2.0.0');
      expect(package.course.title.trim(), isNotEmpty);
      expect(package.course.subject.trim(), isNotEmpty);
      expect(package.course.grade, startsWith('Ages '));
      expect(package.course.curriculum, 'Kaiwe Open Learning');
      expect(package.course.iconAssetPath, startsWith('assets/course_icons/'));
      expect(package.course.accentColorHex, isNotNull);
      expect(package.course.darkAccentColorHex, isNotNull);
      expect(package.course.objectives.length, greaterThanOrEqualTo(6));
      expect(package.course.lessons.length, greaterThanOrEqualTo(6));
      expect(package.course.tutorGoals.length, greaterThanOrEqualTo(3));
      expect(
        const LearnValidator()
            .validate(package, level: LearnValidationLevel.export)
            .isValid,
        isTrue,
      );

      final quizzes = package.course.lessons
          .expand((lesson) => lesson.blocks)
          .where((block) => block.type == LessonBlockType.multipleChoice)
          .toList();
      expect(quizzes.length, greaterThanOrEqualTo(6));
      for (final lesson in package.course.lessons) {
        expect(lesson.blocks.length, greaterThanOrEqualTo(5));
        final contentBlocks = lesson.blocks
            .where((block) => block.type != LessonBlockType.multipleChoice)
            .toList();
        if (contentBlocks.isEmpty) continue;
        final firstContentTitle =
            (contentBlocks.first.title ?? contentBlocks.first.text ?? '')
                .trim();
        expect(firstContentTitle, isNot(equals(lesson.title.trim())));
      }
      for (final quiz in quizzes) {
        final question = quiz.question!;
        expect(question.options.length, greaterThanOrEqualTo(4));
        expect(question.hint.trim(), isNotEmpty);
        expect(question.explanations.length, question.options.length);
      }

      final courseWords = package.course.lessons
          .expand((lesson) => lesson.blocks)
          .expand((block) sync* {
            yield block.title ?? '';
            yield block.text ?? '';
            yield* block.items.keys;
            yield* block.items.values;
            final question = block.question;
            if (question != null) {
              yield question.question;
              yield question.hint;
              yield* question.options;
              yield* question.explanations.values;
            }
          })
          .join(' ')
          .trim()
          .split(RegExp(r'\s+'))
          .length;
      expect(courseWords, greaterThanOrEqualTo(1200));
    }
  });

  test('flagship samples encode as real .learn bundles', () {
    const codec = LearnBundleCodec();

    for (final package in flagshipSamplePackages) {
      final decoded = codec.decode(codec.encode(package));

      expect(decoded.manifest.status, LearnPackageStatus.sample);
      expect(decoded.course.title, package.course.title);
      expect(decoded.course.lessons, hasLength(package.course.lessons.length));
    }
  });

  test('bundled sample assets load as sample packages', () async {
    final packages = await DefaultSampleCourseAssets.load();

    expect(packages, hasLength(3));
    expect(packages.map((package) => package.manifest.status).toSet(), {
      LearnPackageStatus.sample,
    });
    expect(packages.map((package) => package.course.title), [
      'The Living Earth: A Field Guide to Our Planet',
      'Data Sense: How Numbers Help Us Decide',
      'How Information Travels: From Conversation to the Internet',
    ]);
  });
}
