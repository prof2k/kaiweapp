import 'lesson_block.dart';
import 'mastery_rule.dart';
import 'tutor_goal.dart';

class CourseDraft {
  const CourseDraft({
    required this.id,
    required this.title,
    required this.subject,
    required this.grade,
    required this.curriculum,
    required this.language,
    required this.overview,
    this.iconId,
    this.iconAssetPath,
    this.accentColorHex,
    this.darkAccentColorHex,
    this.iconManualOverride = false,
    this.sourceMaterials = const [],
    required this.objectives,
    required this.lessons,
    required this.masteryRule,
    required this.tutorGoals,
  });

  final String id;
  final String title;
  final String subject;
  final String grade;
  final String curriculum;
  final String language;
  final String overview;
  final String? iconId;
  final String? iconAssetPath;
  final String? accentColorHex;
  final String? darkAccentColorHex;
  final bool iconManualOverride;
  final List<SourceMaterial> sourceMaterials;
  final List<String> objectives;
  final List<LessonDraft> lessons;
  final MasteryRule masteryRule;
  final List<TutorGoal> tutorGoals;

  CourseDraft copyWith({
    String? id,
    String? title,
    String? subject,
    String? grade,
    String? curriculum,
    String? language,
    String? overview,
    String? iconId,
    String? iconAssetPath,
    String? accentColorHex,
    String? darkAccentColorHex,
    bool? iconManualOverride,
    List<SourceMaterial>? sourceMaterials,
    List<String>? objectives,
    List<LessonDraft>? lessons,
    MasteryRule? masteryRule,
    List<TutorGoal>? tutorGoals,
  }) {
    return CourseDraft(
      id: id ?? this.id,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      grade: grade ?? this.grade,
      curriculum: curriculum ?? this.curriculum,
      language: language ?? this.language,
      overview: overview ?? this.overview,
      iconId: iconId ?? this.iconId,
      iconAssetPath: iconAssetPath ?? this.iconAssetPath,
      accentColorHex: accentColorHex ?? this.accentColorHex,
      darkAccentColorHex: darkAccentColorHex ?? this.darkAccentColorHex,
      iconManualOverride: iconManualOverride ?? this.iconManualOverride,
      sourceMaterials: sourceMaterials ?? this.sourceMaterials,
      objectives: objectives ?? this.objectives,
      lessons: lessons ?? this.lessons,
      masteryRule: masteryRule ?? this.masteryRule,
      tutorGoals: tutorGoals ?? this.tutorGoals,
    );
  }

  factory CourseDraft.fromJson(Map<String, dynamic> json) {
    return CourseDraft(
      id: json['id'] as String,
      title: json['title'] as String,
      subject: json['subject'] as String,
      grade: json['grade'] as String,
      curriculum: json['curriculum'] as String,
      language: json['language'] as String,
      overview: json['overview'] as String,
      iconId: json['iconId'] as String?,
      iconAssetPath: json['iconAssetPath'] as String?,
      accentColorHex: json['accentColorHex'] as String?,
      darkAccentColorHex: json['darkAccentColorHex'] as String?,
      iconManualOverride: json['iconManualOverride'] as bool? ?? false,
      sourceMaterials: (json['sourceMaterials'] as List<dynamic>? ?? const [])
          .map((item) => SourceMaterial.fromJson(item as Map<String, dynamic>))
          .toList(),
      objectives: (json['objectives'] as List<dynamic>).cast<String>(),
      lessons: (json['lessons'] as List<dynamic>)
          .map((item) => LessonDraft.fromJson(item as Map<String, dynamic>))
          .toList(),
      masteryRule: MasteryRule.fromJson(
        json['masteryRule'] as Map<String, dynamic>,
      ),
      tutorGoals: (json['tutorGoals'] as List<dynamic>)
          .map((item) => TutorGoal.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'subject': subject,
      'grade': grade,
      'curriculum': curriculum,
      'language': language,
      'overview': overview,
      if (iconId != null) 'iconId': iconId,
      if (iconAssetPath != null) 'iconAssetPath': iconAssetPath,
      if (accentColorHex != null) 'accentColorHex': accentColorHex,
      if (darkAccentColorHex != null) 'darkAccentColorHex': darkAccentColorHex,
      'iconManualOverride': iconManualOverride,
      'sourceMaterials': sourceMaterials
          .map((source) => source.toJson())
          .toList(),
      'objectives': objectives,
      'lessons': lessons.map((lesson) => lesson.toJson()).toList(),
      'masteryRule': masteryRule.toJson(),
      'tutorGoals': tutorGoals.map((goal) => goal.toJson()).toList(),
    };
  }
}

enum SourceMaterialKind { text, file, image, audio }

class SourceMaterial {
  const SourceMaterial({
    required this.id,
    required this.kind,
    required this.name,
    this.assetPath,
    this.extractedText,
    this.text,
  });

  final String id;
  final SourceMaterialKind kind;
  final String name;
  final String? assetPath;
  final String? extractedText;
  final String? text;

  String get reviewText {
    final value = (text ?? extractedText ?? '').trim();
    if (value.isNotEmpty) return value;
    return switch (kind) {
      SourceMaterialKind.image =>
        'Image source "$name" attached for Gemini vision understanding.',
      SourceMaterialKind.audio =>
        'Audio source "$name" attached for Gemini audio understanding.',
      SourceMaterialKind.file => name,
      SourceMaterialKind.text => name,
    };
  }

  SourceMaterial copyWith({
    String? id,
    SourceMaterialKind? kind,
    String? name,
    String? assetPath,
    String? extractedText,
    String? text,
  }) {
    return SourceMaterial(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      assetPath: assetPath ?? this.assetPath,
      extractedText: extractedText ?? this.extractedText,
      text: text ?? this.text,
    );
  }

  factory SourceMaterial.fromJson(Map<String, dynamic> json) {
    return SourceMaterial(
      id: json['id'] as String,
      kind: _kindFromJson(json['kind'] as String),
      name: json['name'] as String,
      assetPath: json['assetPath'] as String?,
      extractedText: json['extractedText'] as String?,
      text: json['text'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'kind': kind.name,
      'name': name,
      if (assetPath != null) 'assetPath': assetPath,
      if (extractedText != null) 'extractedText': extractedText,
      if (text != null) 'text': text,
    };
  }

  static SourceMaterialKind _kindFromJson(String value) {
    return SourceMaterialKind.values.byName(value);
  }
}

class LessonDraft {
  const LessonDraft({
    required this.id,
    required this.title,
    required this.blocks,
    this.summary,
  });

  final String id;
  final String title;
  final List<LessonBlock> blocks;
  final String? summary;

  LessonDraft copyWith({
    String? id,
    String? title,
    List<LessonBlock>? blocks,
    String? summary,
  }) {
    return LessonDraft(
      id: id ?? this.id,
      title: title ?? this.title,
      blocks: blocks ?? this.blocks,
      summary: summary ?? this.summary,
    );
  }

  factory LessonDraft.fromJson(Map<String, dynamic> json) {
    final blockItems = json['blocks'] as List<dynamic>?;
    return LessonDraft(
      id: json['id'] as String,
      title: json['title'] as String,
      summary: json['summary'] as String?,
      blocks: (blockItems ?? _blocksFromContent(json['content']))
          .map((item) => LessonBlock.fromJson(item as Map<String, dynamic>))
          .toList(),
    ).withUniqueBlockIds();
  }

  LessonDraft withUniqueBlockIds() {
    final usedIds = <String>{};
    final uniqueBlocks = <LessonBlock>[];
    for (var index = 0; index < blocks.length; index++) {
      final block = blocks[index];
      final baseId = block.id.trim().isEmpty
          ? 'block-${index + 1}'
          : block.id.trim();
      var nextId = baseId;
      var suffix = 2;
      while (!usedIds.add(nextId)) {
        nextId = '$baseId-${suffix++}';
      }
      final question = block.question;
      uniqueBlocks.add(
        block.copyWith(
          id: nextId,
          question: question != null && question.id == block.id
              ? question.copyWith(id: nextId)
              : question,
        ),
      );
    }
    return copyWith(blocks: uniqueBlocks);
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      if (summary != null) 'summary': summary,
      'content': _contentFromBlocks(blocks),
    };
  }

  static List<Map<String, dynamic>> _contentFromBlocks(
    List<LessonBlock> blocks,
  ) {
    final content = <Map<String, dynamic>>[];

    for (final block in blocks) {
      switch (block.type) {
        case LessonBlockType.heading:
          final title = (block.title ?? block.text ?? '').trim();
          if (title.isNotEmpty) {
            content.add(_markdownContent(block.id, '# $title'));
          }
        case LessonBlockType.heading2:
          final title = (block.title ?? block.text ?? '').trim();
          if (title.isNotEmpty) {
            content.add(_markdownContent(block.id, '## $title'));
          }
        case LessonBlockType.heading3:
          final title = (block.title ?? block.text ?? '').trim();
          if (title.isNotEmpty) {
            content.add(_markdownContent(block.id, '### $title'));
          }
        case LessonBlockType.paragraph:
          final title = block.title?.trim();
          final buffer = StringBuffer();
          final text = block.text?.trim();
          if (title != null && title.isNotEmpty) buffer.writeln('## $title');
          if (text != null && text.isNotEmpty) buffer.write(text);
          final value = buffer.toString().trim();
          if (value.isNotEmpty) content.add(_markdownContent(block.id, value));
        case LessonBlockType.highlight:
          final title = (block.title ?? 'Highlight').trim();
          final text = (block.text ?? '').trim();
          content.add(
            _markdownContent(
              block.id,
              ':::highlight $title\n$text\n:::',
              config: {'component': 'highlight'},
            ),
          );
        case LessonBlockType.definitions:
          final title = (block.title ?? 'Key Definitions').trim();
          final buffer = StringBuffer('## $title');
          for (final entry in block.items.entries) {
            buffer
              ..writeln()
              ..writeln('- **${entry.key}** - ${entry.value}');
          }
          content.add(
            _markdownContent(
              block.id,
              buffer.toString().trim(),
              config: {'component': 'definitions'},
            ),
          );
        case LessonBlockType.multipleChoice:
          if (block.question != null) {
            content.add({
              'id': block.id,
              'type': 'quiz',
              'content': {
                'questions': [block.question!.toJson()],
              },
              'config': {
                'mastery': true,
                'shuffleOptions': false,
                'feedbackMode': 'afterAnswer',
              },
            });
          }
        case LessonBlockType.bulletList:
          final text = (block.text ?? '').trim();
          if (text.isNotEmpty) {
            final items = text
                .split(RegExp(r'\r?\n'))
                .where((line) => line.trim().isNotEmpty)
                .map((line) => '- ${line.trim()}')
                .join('\n');
            content.add(_markdownContent(block.id, items));
          }
        case LessonBlockType.numberedList:
          final text = (block.text ?? '').trim();
          if (text.isNotEmpty) {
            final lines = text
                .split(RegExp(r'\r?\n'))
                .where((line) => line.trim().isNotEmpty)
                .toList();
            final items = [
              for (var i = 0; i < lines.length; i++)
                '${i + 1}. ${lines[i].trim()}',
            ].join('\n');
            content.add(_markdownContent(block.id, items));
          }
        case LessonBlockType.textInput:
        case LessonBlockType.audioResponse:
        case LessonBlockType.imageResponse:
          content.add({
            'id': block.id,
            'type': block.type.name,
            'content': {'prompt': block.prompt ?? ''},
            'config': null,
          });
      }
    }
    return content;
  }

  static Map<String, dynamic> _markdownContent(
    String id,
    String value, {
    Map<String, dynamic>? config,
  }) {
    return {'id': id, 'type': 'markdown', 'content': value, 'config': config};
  }

  static List<Map<String, dynamic>> _blocksFromContent(dynamic source) {
    if (source is! List) return const [];
    final blocks = <Map<String, dynamic>>[];
    for (final item in source) {
      if (item is! Map<String, dynamic>) continue;
      final type = item['type'] as String?;
      if (type == 'markdown') {
        final id = item['id'] as String? ?? 'markdown-${blocks.length + 1}';
        final text = (item['content'] as String? ?? '').trim();
        final config = item['config'] as Map<String, dynamic>?;
        if (text.isEmpty) continue;
        _parseMarkdownBlocks(id, text, config, blocks);
      } else if (type == 'quiz') {
        final content = item['content'];
        final questions = content is Map<String, dynamic>
            ? content['questions']
            : null;
        if (questions is List) {
          for (var index = 0; index < questions.length; index++) {
            final question = questions[index];
            if (question is Map<String, dynamic>) {
              blocks.add({
                'id':
                    item['id'] ??
                    question['id'] ??
                    'quiz-${blocks.length + 1}-${index + 1}',
                'type': 'multipleChoice',
                'question': question,
              });
            }
          }
        }
      } else if (type == 'exercise' ||
          type == 'textInput' ||
          type == 'audioResponse' ||
          type == 'imageResponse') {
        final content = item['content'];
        if (content is Map<String, dynamic>) {
          final responseType = type == 'exercise'
              ? content['responseType'] as String? ?? 'textInput'
              : type;
          blocks.add({
            'id':
                item['id'] ?? content['id'] ?? 'exercise-${blocks.length + 1}',
            'type': responseType,
            'prompt': content['prompt'] ?? '',
          });
        }
      }
    }
    return blocks;
  }

  static void _parseMarkdownBlocks(
    String baseId,
    String text,
    Map<String, dynamic>? config,
    List<Map<String, dynamic>> blocks,
  ) {
    final component = config?['component'] as String?;

    if (component == 'highlight') {
      final match = RegExp(
        r'^:::highlight\s+(.*?)\n([\s\S]*?)\n?:::$',
      ).firstMatch(text);
      if (match != null) {
        blocks.add({
          'id': baseId,
          'type': 'highlight',
          'title': match.group(1)!.trim(),
          'text': match.group(2)!.trim(),
        });
        return;
      }
    }

    if (component == 'definitions') {
      final lines = text.split(RegExp(r'\r?\n'));
      String title = 'Key Definitions';
      final items = <String, String>{};
      for (final line in lines) {
        final headingMatch = RegExp(r'^##\s+(.+)$').firstMatch(line);
        if (headingMatch != null) {
          title = headingMatch.group(1)!.trim();
          continue;
        }
        final defMatch = RegExp(
          r'^-\s+\*\*(.+?)\*\*\s*[-–]\s*(.+)$',
        ).firstMatch(line);
        if (defMatch != null) {
          items[defMatch.group(1)!.trim()] = defMatch.group(2)!.trim();
        }
      }
      blocks.add({
        'id': baseId,
        'type': 'definitions',
        'title': title,
        'items': items,
      });
      return;
    }

    final lines = text.split(RegExp(r'\r?\n'));
    var lineIndex = 0;
    var subId = 0;

    String nextId() => subId == 0 ? baseId : '$baseId-$subId';

    while (lineIndex < lines.length) {
      final line = lines[lineIndex];

      if (line.trim().isEmpty) {
        lineIndex++;
        continue;
      }

      // :::highlight blocks
      final highlightStart = RegExp(
        r'^:::highlight(?:\s+(.*))?\s*$',
      ).firstMatch(line);
      if (highlightStart != null) {
        final title = (highlightStart.group(1) ?? '').trim();
        final bodyLines = <String>[];
        lineIndex++;
        while (lineIndex < lines.length && lines[lineIndex].trim() != ':::') {
          bodyLines.add(lines[lineIndex]);
          lineIndex++;
        }
        if (lineIndex < lines.length) lineIndex++; // skip closing :::
        blocks.add({
          'id': nextId(),
          'type': 'highlight',
          'title': title.isEmpty ? 'Highlight' : title,
          'text': bodyLines.join('\n').trim(),
        });
        subId++;
        continue;
      }

      // ::highlight (alternative without triple colon)
      final altHighlight = RegExp(
        r'^::highlight(?:\s+(.*))?\s*$',
      ).firstMatch(line);
      if (altHighlight != null) {
        final title = (altHighlight.group(1) ?? '').trim();
        final bodyLines = <String>[];
        lineIndex++;
        while (lineIndex < lines.length &&
            lines[lineIndex].trim() != '::' &&
            lines[lineIndex].trim() != ':::') {
          bodyLines.add(lines[lineIndex]);
          lineIndex++;
        }
        if (lineIndex < lines.length) lineIndex++;
        blocks.add({
          'id': nextId(),
          'type': 'highlight',
          'title': title.isEmpty ? 'Highlight' : title,
          'text': bodyLines.join('\n').trim(),
        });
        subId++;
        continue;
      }

      // Headings
      final h1 = RegExp(r'^#\s+(.+)$').firstMatch(line);
      if (h1 != null) {
        blocks.add({
          'id': nextId(),
          'type': 'heading',
          'title': h1.group(1)!.trim(),
          'text': h1.group(1)!.trim(),
        });
        subId++;
        lineIndex++;
        continue;
      }

      final h2 = RegExp(r'^##\s+(.+)$').firstMatch(line);
      if (h2 != null) {
        final title = h2.group(1)!.trim();
        // Check if this is a definitions block: ## Title followed by - **Term** lines
        if (_looksLikeDefinitions(lines, lineIndex + 1)) {
          final items = <String, String>{};
          lineIndex++;
          while (lineIndex < lines.length) {
            final defMatch = RegExp(
              r'^-\s+\*\*(.+?)\*\*\s*[-–]\s*(.+)$',
            ).firstMatch(lines[lineIndex]);
            if (defMatch != null) {
              items[defMatch.group(1)!.trim()] = defMatch.group(2)!.trim();
              lineIndex++;
            } else if (lines[lineIndex].trim().isEmpty) {
              lineIndex++;
            } else {
              break;
            }
          }
          blocks.add({
            'id': nextId(),
            'type': 'definitions',
            'title': title,
            'items': items,
          });
          subId++;
          continue;
        }
        // Check if followed by plain text — treat as titled paragraph
        if (_hasFollowingParagraphText(lines, lineIndex + 1)) {
          lineIndex++;
          while (lineIndex < lines.length && lines[lineIndex].trim().isEmpty) {
            lineIndex++;
          }
          final paraLines = <String>[];
          while (lineIndex < lines.length) {
            final l = lines[lineIndex];
            if (l.trim().isEmpty ||
                RegExp(r'^#{1,3}\s+').hasMatch(l) ||
                RegExp(r'^[-*]\s+').hasMatch(l) ||
                RegExp(r'^\d+\.\s+').hasMatch(l) ||
                l.startsWith(':::') ||
                l.startsWith('::')) {
              break;
            }
            paraLines.add(l);
            lineIndex++;
          }
          blocks.add({
            'id': nextId(),
            'type': 'paragraph',
            'title': title,
            'text': paraLines.join('\n').trim(),
          });
          subId++;
          continue;
        }
        blocks.add({
          'id': nextId(),
          'type': 'heading2',
          'title': title,
          'text': title,
        });
        subId++;
        lineIndex++;
        continue;
      }

      final h3 = RegExp(r'^###\s+(.+)$').firstMatch(line);
      if (h3 != null) {
        blocks.add({
          'id': nextId(),
          'type': 'heading3',
          'title': h3.group(1)!.trim(),
          'text': h3.group(1)!.trim(),
        });
        subId++;
        lineIndex++;
        continue;
      }

      // Bullet list
      if (RegExp(r'^[-*]\s+').hasMatch(line)) {
        final items = <String>[];
        while (lineIndex < lines.length &&
            RegExp(r'^[-*]\s+').hasMatch(lines[lineIndex])) {
          items.add(
            lines[lineIndex].replaceFirst(RegExp(r'^[-*]\s+'), '').trim(),
          );
          lineIndex++;
        }
        blocks.add({
          'id': nextId(),
          'type': 'bulletList',
          'text': items.join('\n'),
        });
        subId++;
        continue;
      }

      // Numbered list
      if (RegExp(r'^\d+\.\s+').hasMatch(line)) {
        final items = <String>[];
        while (lineIndex < lines.length &&
            RegExp(r'^\d+\.\s+').hasMatch(lines[lineIndex])) {
          items.add(
            lines[lineIndex].replaceFirst(RegExp(r'^\d+\.\s+'), '').trim(),
          );
          lineIndex++;
        }
        blocks.add({
          'id': nextId(),
          'type': 'numberedList',
          'text': items.join('\n'),
        });
        subId++;
        continue;
      }

      // Plain paragraph — collect consecutive non-empty, non-special lines
      final paraLines = <String>[];
      while (lineIndex < lines.length) {
        final l = lines[lineIndex];
        if (l.trim().isEmpty ||
            RegExp(r'^#{1,3}\s+').hasMatch(l) ||
            RegExp(r'^[-*]\s+').hasMatch(l) ||
            RegExp(r'^\d+\.\s+').hasMatch(l) ||
            l.startsWith(':::') ||
            l.startsWith('::')) {
          break;
        }
        paraLines.add(l);
        lineIndex++;
      }
      if (paraLines.isNotEmpty) {
        blocks.add({
          'id': nextId(),
          'type': 'paragraph',
          'text': paraLines.join('\n').trim(),
        });
        subId++;
      } else {
        // Always make progress when generated markdown contains an unsupported
        // custom marker instead of spinning on the same line forever.
        lineIndex++;
      }
    }
  }

  static bool _looksLikeDefinitions(List<String> lines, int startIndex) {
    for (var i = startIndex; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      if (RegExp(r'^-\s+\*\*(.+?)\*\*\s*[-–]\s*').hasMatch(line)) return true;
      return false;
    }
    return false;
  }

  static bool _hasFollowingParagraphText(List<String> lines, int startIndex) {
    for (var i = startIndex; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      if (RegExp(r'^#{1,3}\s+').hasMatch(line) ||
          RegExp(r'^[-*]\s+').hasMatch(line) ||
          RegExp(r'^\d+\.\s+').hasMatch(line) ||
          line.startsWith(':::') ||
          line.startsWith('::')) {
        return false;
      }
      return true;
    }
    return false;
  }
}
