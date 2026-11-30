import 'dart:math';

import '../models/learn_package.dart';
import '../models/lesson_block.dart';
import '../models/tutor_goal.dart';

class LearnIdNormalizer {
  const LearnIdNormalizer();

  LearnPackage normalize(
    LearnPackage package, {
    bool preserveExistingIds = false,
  }) {
    final allocator = LearnEditIdAllocator.seededFrom(package);
    final seen = <String>{};

    String stable(String id, String prefix) {
      final trimmed = id.trim();
      if (trimmed.isEmpty ||
          seen.contains(trimmed) ||
          (!preserveExistingIds &&
              !LearnEditIdAllocator.isTrustedEditId(trimmed))) {
        final next = allocator.next(prefix);
        seen.add(next);
        return next;
      }
      seen.add(trimmed);
      return trimmed;
    }

    final course = package.course;
    final lessons = [
      for (final lesson in course.lessons)
        lesson.copyWith(
          id: stable(lesson.id, LearnEditIdAllocator.sectionPrefix),
          blocks: [
            for (final block in lesson.blocks)
              _normalizeBlock(block, stable, preserveBlockId: true),
          ],
        ),
    ];

    final sourceMaterials = [
      for (final source in course.sourceMaterials)
        source.copyWith(
          id: stable(source.id, LearnEditIdAllocator.sourcePrefix),
        ),
    ];

    final tutorGoals = [
      for (final goal in course.tutorGoals)
        TutorGoal(
          id: stable(goal.id, LearnEditIdAllocator.goalPrefix),
          description: goal.description,
          successCriteria: goal.successCriteria,
        ),
    ];

    final nextCourse = course.copyWith(
      sourceMaterials: sourceMaterials,
      lessons: lessons,
      tutorGoals: tutorGoals,
    );

    return package.copyWith(course: nextCourse);
  }

  LessonBlock assignFreshBlockIds(LessonBlock block, LearnPackage package) {
    final allocator = LearnEditIdAllocator.seededFrom(package);
    return _freshBlock(block, allocator);
  }

  List<LessonBlock> assignFreshBlockListIds(
    List<LessonBlock> blocks,
    LearnPackage package,
  ) {
    final allocator = LearnEditIdAllocator.seededFrom(package);
    return [for (final block in blocks) _freshBlock(block, allocator)];
  }

  LessonBlock _freshBlock(LessonBlock block, LearnEditIdAllocator allocator) {
    final blockId = allocator.next(_prefixForBlock(block.type));
    return block.copyWith(
      id: blockId,
      question: block.question == null
          ? null
          : _freshQuestion(block.question!, allocator, blockId),
    );
  }

  LessonBlock _normalizeBlock(
    LessonBlock block,
    String Function(String id, String prefix) stable, {
    required bool preserveBlockId,
  }) {
    final blockId = preserveBlockId
        ? stable(block.id, _prefixForBlock(block.type))
        : stable('', _prefixForBlock(block.type));
    return block.copyWith(
      id: blockId,
      question: block.question == null
          ? null
          : _normalizeQuestion(block.question!, stable, blockId),
    );
  }

  QuestionBlock _normalizeQuestion(
    QuestionBlock question,
    String Function(String id, String prefix) stable,
    String fallbackBlockId,
  ) {
    final questionId = stable(
      question.id.trim().isEmpty ? '$fallbackBlockId-question' : question.id,
      LearnEditIdAllocator.questionPrefix,
    );
    return question.copyWith(
      id: questionId,
      optionIds: [
        for (var i = 0; i < question.options.length; i++)
          stable(
            i < question.optionIds.length
                ? question.optionIds[i]
                : '$questionId-option-${i + 1}',
            LearnEditIdAllocator.optionPrefix,
          ),
      ],
    );
  }

  QuestionBlock _freshQuestion(
    QuestionBlock question,
    LearnEditIdAllocator allocator,
    String blockId,
  ) {
    final questionId = allocator.next(LearnEditIdAllocator.questionPrefix);
    return question.copyWith(
      id: questionId,
      optionIds: [
        for (var i = 0; i < question.options.length; i++)
          allocator.next(LearnEditIdAllocator.optionPrefix),
      ],
    );
  }

  String _prefixForBlock(LessonBlockType type) {
    return switch (type) {
      LessonBlockType.heading ||
      LessonBlockType.heading2 ||
      LessonBlockType.heading3 => LearnEditIdAllocator.headingPrefix,
      LessonBlockType.paragraph => LearnEditIdAllocator.paragraphPrefix,
      LessonBlockType.bulletList ||
      LessonBlockType.numberedList => LearnEditIdAllocator.listPrefix,
      LessonBlockType.definitions => LearnEditIdAllocator.definitionPrefix,
      LessonBlockType.highlight => LearnEditIdAllocator.calloutPrefix,
      LessonBlockType.multipleChoice => LearnEditIdAllocator.quizPrefix,
      LessonBlockType.textInput => LearnEditIdAllocator.textInputPrefix,
      LessonBlockType.audioResponse => LearnEditIdAllocator.audioInputPrefix,
      LessonBlockType.imageResponse => LearnEditIdAllocator.imageInputPrefix,
    };
  }
}

class LearnEditIdAllocator {
  LearnEditIdAllocator({
    Set<String>? reservedIds,
    Map<String, int>? issuedByPrefix,
    Map<String, int>? tokenLengths,
    Random? random,
  }) : _reservedIds = {...?reservedIds},
       _issuedByPrefix = Map.of(issuedByPrefix ?? const {}),
       _tokenLengths = Map.of(tokenLengths ?? const {}),
       _random = random ?? Random();

  static const coursePrefix = 'c';
  static const sectionPrefix = 's';
  static const headingPrefix = 'h';
  static const paragraphPrefix = 'p';
  static const listPrefix = 'l';
  static const listItemPrefix = 'i';
  static const definitionPrefix = 'd';
  static const calloutPrefix = 'k';
  static const quizPrefix = 'q';
  static const questionPrefix = 'x';
  static const optionPrefix = 'o';
  static const textInputPrefix = 't';
  static const audioInputPrefix = 'a';
  static const imageInputPrefix = 'm';
  static const notePrefix = 'n';
  static const goalPrefix = 'g';
  static const sourcePrefix = 'r';

  static const alphabet =
      '23456789abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ';
  static const initialTokenLength = 2;
  static const maxLoadFactorDenominator = 3;

  final Set<String> _reservedIds;
  final Map<String, int> _issuedByPrefix;
  final Map<String, int> _tokenLengths;
  final Random _random;

  static final _compactPattern = RegExp(r'^([a-z])-([A-Za-z0-9]+)$');

  factory LearnEditIdAllocator.seededFrom(
    LearnPackage package, {
    Random? random,
  }) {
    final reservedIds = <String>{};
    final issuedByPrefix = <String, int>{};
    final tokenLengths = <String, int>{};

    void seed(String id) {
      final trimmed = id.trim();
      if (trimmed.isEmpty) return;
      reservedIds.add(trimmed);
      final match = _compactPattern.firstMatch(trimmed);
      if (match == null) return;
      final prefix = match.group(1)!;
      final token = match.group(2)!;
      if (!_isKnownPrefix(prefix) || !_isAlphabetToken(token)) return;
      issuedByPrefix[prefix] = (issuedByPrefix[prefix] ?? 0) + 1;
      final currentLength = tokenLengths[prefix] ?? initialTokenLength;
      if (token.length > currentLength) tokenLengths[prefix] = token.length;
    }

    seed(package.course.id);
    for (final source in package.course.sourceMaterials) {
      seed(source.id);
    }
    for (final lesson in package.course.lessons) {
      seed(lesson.id);
      for (final block in lesson.blocks) {
        seed(block.id);
        final question = block.question;
        if (question != null) {
          seed(question.id);
          for (final optionId in question.optionIds) {
            seed(optionId);
          }
        }
      }
    }
    for (final goal in package.course.tutorGoals) {
      seed(goal.id);
    }
    return LearnEditIdAllocator(
      reservedIds: reservedIds,
      issuedByPrefix: issuedByPrefix,
      tokenLengths: tokenLengths,
      random: random,
    );
  }

  String next(String prefix) {
    final compactPrefix = _compactPrefix(prefix);
    var tokenLength = _tokenLengthFor(compactPrefix);
    var used = _issuedByPrefix[compactPrefix] ?? 0;
    if (_isAtLoadLimit(compactPrefix, tokenLength, used)) {
      tokenLength += 1;
      _tokenLengths[compactPrefix] = tokenLength;
      used = 0;
      _issuedByPrefix[compactPrefix] = 0;
    }

    var attempts = 0;
    while (attempts < _capacityFor(tokenLength)) {
      final token = _randomToken(tokenLength);
      final id = '$compactPrefix-$token';
      if (!_reservedIds.contains(id)) {
        _reservedIds.add(id);
        _issuedByPrefix[compactPrefix] = used + 1;
        return id;
      }
      attempts += 1;
    }

    _tokenLengths[compactPrefix] = tokenLength + 1;
    _issuedByPrefix[compactPrefix] = 0;
    return next(compactPrefix);
  }

  int tokenLengthFor(String prefix) => _tokenLengthFor(_compactPrefix(prefix));

  int issuedCountFor(String prefix) =>
      _issuedByPrefix[_compactPrefix(prefix)] ?? 0;

  int loadLimitFor(String prefix, [int? tokenLength]) {
    return _capacityFor(
          tokenLength ?? _tokenLengthFor(_compactPrefix(prefix)),
        ) ~/
        maxLoadFactorDenominator;
  }

  bool isReserved(String id) => _reservedIds.contains(id);

  void reserve(String id) {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return;
    _reservedIds.add(trimmed);
    final match = _compactPattern.firstMatch(trimmed);
    if (match == null) return;
    final prefix = match.group(1)!;
    final token = match.group(2)!;
    if (!_isKnownPrefix(prefix) || !_isAlphabetToken(token)) return;
    _issuedByPrefix[prefix] = (_issuedByPrefix[prefix] ?? 0) + 1;
    final currentLength = _tokenLengths[prefix] ?? initialTokenLength;
    if (token.length > currentLength) _tokenLengths[prefix] = token.length;
  }

  int _tokenLengthFor(String prefix) {
    final length = _tokenLengths[prefix] ?? initialTokenLength;
    final used = _issuedByPrefix[prefix] ?? 0;
    if (_isAtLoadLimit(prefix, length, used)) return length + 1;
    return length;
  }

  bool _isAtLoadLimit(String prefix, int tokenLength, int used) {
    return used >= loadLimitFor(prefix, tokenLength);
  }

  String _randomToken(int length) {
    return String.fromCharCodes([
      for (var i = 0; i < length; i++)
        alphabet.codeUnitAt(_random.nextInt(alphabet.length)),
    ]);
  }

  static bool isTrustedEditId(String id) {
    final match = _compactPattern.firstMatch(id.trim());
    if (match == null) return false;
    return _isKnownPrefix(match.group(1)!) && _isAlphabetToken(match.group(2)!);
  }

  static bool _isKnownPrefix(String prefix) {
    return const {
      coursePrefix,
      sectionPrefix,
      headingPrefix,
      paragraphPrefix,
      listPrefix,
      listItemPrefix,
      definitionPrefix,
      calloutPrefix,
      quizPrefix,
      questionPrefix,
      optionPrefix,
      textInputPrefix,
      audioInputPrefix,
      imageInputPrefix,
      notePrefix,
      goalPrefix,
      sourcePrefix,
    }.contains(prefix);
  }

  static bool _isAlphabetToken(String token) {
    return token.split('').every(alphabet.contains);
  }

  static int _capacityFor(int tokenLength) {
    var capacity = 1;
    for (var i = 0; i < tokenLength; i++) {
      capacity *= alphabet.length;
    }
    return capacity;
  }

  static String _compactPrefix(String prefix) {
    return switch (prefix) {
      'course' => coursePrefix,
      'section' || 'lesson' => sectionPrefix,
      'heading' => headingPrefix,
      'paragraph' || 'block' => paragraphPrefix,
      'list' => listPrefix,
      'list-item' => listItemPrefix,
      'definition' || 'definitions' => definitionPrefix,
      'callout' || 'highlight' => calloutPrefix,
      'quiz' => quizPrefix,
      'question' => questionPrefix,
      'option' => optionPrefix,
      'text-input' => textInputPrefix,
      'audio-input' => audioInputPrefix,
      'image-input' => imageInputPrefix,
      'note' => notePrefix,
      'goal' => goalPrefix,
      'source' || 'reference' => sourcePrefix,
      _ when _isKnownPrefix(prefix) => prefix,
      _ => notePrefix,
    };
  }
}

typedef LearnIdAllocator = LearnEditIdAllocator;
