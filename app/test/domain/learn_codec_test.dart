import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/domain/services/learn_codec.dart';
import 'package:kaiwe/domain/services/learn_document.dart';

void main() {
  test('LearnCodec round trips course json', () {
    const codec = LearnCodec();
    final package = buildSampleFractionsPackage();

    final encoded = codec.encodeCourse(package.course);
    final decoded = codec.decodeCourse(encoded);

    expect(decoded.id, package.course.id);
    expect(decoded.title, package.course.title);
    expect(decoded.lessons.length, package.course.lessons.length);
    expect(
      decoded.lessons.last.blocks.length,
      package.course.lessons.last.blocks.length,
    );
    expect(decoded.masteryRule.threshold, package.course.masteryRule.threshold);
  });

  test('LearnCodec round trips manifest publish status', () {
    const codec = LearnCodec();
    final package = buildSampleFractionsPackage();
    final manifest = package.manifest.copyWith(
      status: LearnPackageStatus.published,
    );

    final decoded = codec.decodeManifest(codec.encodeManifest(manifest));

    expect(decoded.status, LearnPackageStatus.published);
  });

  test('LearnCodec round trips manifest sample status', () {
    const codec = LearnCodec();
    final package = buildSampleFractionsPackage();
    final manifest = package.manifest.copyWith(
      status: LearnPackageStatus.sample,
    );

    final decoded = codec.decodeManifest(codec.encodeManifest(manifest));

    expect(decoded.status, LearnPackageStatus.sample);
  });

  test('LearnCodec exposes submodule content list for authoring blocks', () {
    const codec = LearnCodec();
    final package = buildSampleFractionsPackage();

    final encoded = codec.encodeCourse(package.course);

    expect(encoded, contains('"content"'));
    expect(encoded, isNot(contains('"blocks"')));
    expect(encoded, contains('"type": "markdown"'));
    expect(encoded, contains('"type": "quiz"'));
    expect(encoded, contains('"type": "textInput"'));
    expect(encoded, contains('"questions"'));
    expect(encoded, contains('"id": "fraction-story"'));
    expect(
      encoded,
      contains('"id": "question-fraction-meaning-prompt-option-1"'),
    );
    expect(
      RegExp(
        r'"type": "markdown"[\s\S]*"type": "quiz"[\s\S]*"type": "textInput"',
      ).hasMatch(encoded),
      isTrue,
    );
  });

  test('LearnCodec decodes a titleless generated highlight block', () {
    const codec = LearnCodec();
    const courseJson = '''
{
  "id": "highlight-course",
  "title": "Highlights",
  "subject": "Science",
  "grade": "Primary 4",
  "curriculum": "UBE",
  "language": "English",
  "overview": "Generated content",
  "objectives": ["Notice key ideas"],
  "lessons": [
    {
      "id": "lesson-1",
      "title": "Plant needs",
      "content": [
        {
          "id": "highlight-1",
          "type": "markdown",
          "content": "::highlight\\nPlants need sunlight and water.\\n::",
          "config": {"component": "highlight"}
        }
      ]
    }
  ],
  "masteryRule": {"threshold": 0.8, "requiredCorrectAnswers": 1},
  "tutorGoals": []
}
''';

    final course = codec.decodeCourse(courseJson);
    final block = course.lessons.single.blocks.single;

    expect(block.type, LessonBlockType.highlight);
    expect(block.title, 'Highlight');
    expect(block.text, 'Plants need sunlight and water.');
  });

  test('LearnCodec round trips persistent source materials', () {
    const codec = LearnCodec();
    final package = buildSampleFractionsPackage();
    final course = package.course.copyWith(
      sourceMaterials: const [
        SourceMaterial(
          id: 'source-1',
          kind: SourceMaterialKind.file,
          name: 'teacher-notes.pdf',
          assetPath: 'assets/sources/source-1-teacher-notes.pdf',
          extractedText: 'Fractions are equal shares.',
        ),
        SourceMaterial(
          id: 'source-2',
          kind: SourceMaterialKind.text,
          name: 'Typed notes',
          text: 'Use oranges as the classroom example.',
        ),
      ],
    );

    final decoded = codec.decodeCourse(codec.encodeCourse(course));

    expect(decoded.sourceMaterials, hasLength(2));
    expect(decoded.sourceMaterials.first.assetPath, contains('teacher-notes'));
    expect(decoded.sourceMaterials.last.reviewText, contains('oranges'));
  });

  test('LearnCodec round trips course visual metadata', () {
    const codec = LearnCodec();
    final package = buildSampleFractionsPackage();
    final course = package.course.copyWith(
      iconId: 'science_microscope',
      iconAssetPath: 'assets/course_icons/science_microscope.svg',
      accentColorHex: '#35A7C8',
      darkAccentColorHex: '#256173',
      iconManualOverride: true,
    );

    final decoded = codec.decodeCourse(codec.encodeCourse(course));

    expect(decoded.iconId, 'science_microscope');
    expect(decoded.iconAssetPath, contains('science_microscope.svg'));
    expect(decoded.accentColorHex, '#35A7C8');
    expect(decoded.darkAccentColorHex, '#256173');
    expect(decoded.iconManualOverride, isTrue);
  });

  test('LearnDocument preserves course visual metadata', () {
    final package = buildSampleFractionsPackage().copyWith(
      course: buildSampleFractionsPackage().course.copyWith(
        iconId: 'ict_programming',
        iconAssetPath: 'assets/course_icons/ict_programming.svg',
        accentColorHex: '#4A90E2',
        darkAccentColorHex: '#24527D',
        iconManualOverride: true,
      ),
    );

    final normalized = LearnDocument.fromPackage(package).toLearnPackage();

    expect(normalized.course.iconId, 'ict_programming');
    expect(normalized.course.iconManualOverride, isTrue);
    expect(normalized.course.darkAccentColorHex, '#24527D');
  });

  test('LearnCodec decodes legacy block-based courses', () {
    const codec = LearnCodec();
    final legacyJson = '''
{
  "id": "legacy-course",
  "title": "Legacy",
  "subject": "Math",
  "grade": "Primary 3",
  "curriculum": "Custom",
  "language": "English",
  "overview": "Old shape",
  "objectives": ["Learn"],
  "lessons": [
    {
      "id": "lesson-1",
      "title": "Old lesson",
      "blocks": [
        {"id": "legacy-paragraph", "type": "paragraph", "text": "Old text"}
      ]
    }
  ],
  "masteryRule": {"threshold": 0.8, "requiredCorrectAnswers": 1},
  "tutorGoals": [{"id": "goal-1", "description": "Help", "successCriteria": "Understands"}]
}
''';

    final decoded = codec.decodeCourse(legacyJson);

    expect(decoded.sourceMaterials, isEmpty);
    expect(decoded.lessons.single.blocks.single.id, 'legacy-paragraph');
    expect(decoded.lessons.single.blocks.single.text, 'Old text');
  });
}
