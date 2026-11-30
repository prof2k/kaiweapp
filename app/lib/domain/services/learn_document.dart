import 'dart:math';

import '../models/course_draft.dart';
import '../models/learn_document_node.dart';
import '../models/learn_package.dart';
import '../models/learn_patch.dart';
import '../models/lesson_block.dart';
import '../models/mastery_rule.dart';
import 'learn_id_normalizer.dart';
import 'learn_patch_applier.dart';
import 'learn_validator.dart';

class LearnDocument {
  LearnDocument._({
    required this.manifest,
    required this.assetBytes,
    required this.courseId,
    required this.title,
    required this.subject,
    required this.grade,
    required this.curriculum,
    required this.language,
    required this.overview,
    required this.iconId,
    required this.iconAssetPath,
    required this.accentColorHex,
    required this.darkAccentColorHex,
    required this.iconManualOverride,
    required this.objectives,
    required this.sections,
    required this.masteryRule,
    required this.goals,
    required this.sources,
    required LearnEditIdAllocator allocator,
    required Set<String> deletedIds,
  }) : _allocator = allocator,
       _deletedIds = Set.unmodifiable(deletedIds),
       _index = _LearnDocumentIndex.build(
         courseId: courseId,
         sources: sources,
         sections: sections,
         goals: goals,
       );

  factory LearnDocument.fromPackage(
    LearnPackage package, {
    bool normalizeIds = true,
    Random? idRandom,
  }) {
    return LearnDocument.fromLearnPackage(
      package,
      normalizeIds: normalizeIds,
      idRandom: idRandom,
    );
  }

  factory LearnDocument.fromLearnPackage(
    LearnPackage package, {
    bool normalizeIds = true,
    Random? idRandom,
  }) {
    final allocator = LearnEditIdAllocator(random: idRandom);
    final rawCourse = package.course;

    String idFor(String rawId, String prefix) {
      final trimmed = rawId.trim();
      if (normalizeIds &&
          _isTrustedEditId(trimmed) &&
          !allocator.isReserved(trimmed)) {
        allocator.reserve(trimmed);
        return trimmed;
      }
      return allocator.next(prefix);
    }

    final courseId = idFor(rawCourse.id, LearnEditIdAllocator.coursePrefix);
    final sources = [
      for (final source in rawCourse.sourceMaterials)
        SourceNode(
          id: idFor(source.id, LearnEditIdAllocator.sourcePrefix),
          sourceKind: source.kind,
          name: source.name,
          assetPath: source.assetPath,
          extractedText: source.extractedText,
          text: source.text,
        ),
    ];
    final sections = [
      for (final lesson in rawCourse.lessons)
        LearnSection(
          id: idFor(lesson.id, LearnEditIdAllocator.sectionPrefix),
          title: lesson.title,
          summary: lesson.summary,
          nodes: [
            for (final block in lesson.blocks)
              _nodeFromBlock(block, allocator, idFor),
          ],
        ),
    ];
    final goals = [
      for (final goal in rawCourse.tutorGoals)
        GoalNode(
          id: idFor(goal.id, LearnEditIdAllocator.goalPrefix),
          description: goal.description,
          successCriteria: goal.successCriteria,
        ),
    ];

    return LearnDocument._(
      manifest: package.manifest,
      assetBytes: package.assetBytes,
      courseId: courseId,
      title: rawCourse.title,
      subject: rawCourse.subject,
      grade: rawCourse.grade,
      curriculum: rawCourse.curriculum,
      language: rawCourse.language,
      overview: rawCourse.overview,
      iconId: rawCourse.iconId,
      iconAssetPath: rawCourse.iconAssetPath,
      accentColorHex: rawCourse.accentColorHex,
      darkAccentColorHex: rawCourse.darkAccentColorHex,
      iconManualOverride: rawCourse.iconManualOverride,
      objectives: rawCourse.objectives,
      sections: sections,
      masteryRule: rawCourse.masteryRule,
      goals: goals,
      sources: sources,
      allocator: allocator,
      deletedIds: const {},
    );
  }

  final LearnManifest manifest;
  final Map<String, List<int>> assetBytes;
  final String courseId;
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
  final List<String> objectives;
  final List<LearnSection> sections;
  final MasteryRule masteryRule;
  final List<GoalNode> goals;
  final List<SourceNode> sources;
  final LearnEditIdAllocator _allocator;
  final Set<String> _deletedIds;
  final _LearnDocumentIndex _index;

  LearnPackage get package => toLearnPackage();

  LearnPackage toLearnPackage() {
    final course = CourseDraft(
      id: courseId,
      title: title,
      subject: subject,
      grade: grade,
      curriculum: curriculum,
      language: language,
      overview: overview,
      iconId: iconId,
      iconAssetPath: iconAssetPath,
      accentColorHex: accentColorHex,
      darkAccentColorHex: darkAccentColorHex,
      iconManualOverride: iconManualOverride,
      sourceMaterials: [
        for (final source in sources) source.toSourceMaterial(),
      ],
      objectives: objectives,
      lessons: [
        for (final section in sections)
          LessonDraft(
            id: section.id,
            title: section.title,
            summary: section.summary,
            blocks: [
              for (final node in section.nodes)
                if (node.toLessonBlock() != null) node.toLessonBlock()!,
            ],
          ),
      ],
      masteryRule: masteryRule,
      tutorGoals: [for (final goal in goals) goal.toTutorGoal()],
    );
    return LearnPackage(
      manifest: manifest,
      course: course,
      assetBytes: assetBytes,
    );
  }

  LessonBlock? findBlockById(String id) => _index.blocks[id]?.toLessonBlock();

  LearnNode? findNodeById(String id) => _index.nodes[id];

  bool containsId(String id) => _index.ids.contains(id);

  LearnDocument applyPatch(Object patch) {
    if (patch is LearnDocumentPatch) return _applyDocumentPatch(patch);
    if (patch is LearnPatch) {
      final nextPackage = const LearnPatchApplier().apply(
        toLearnPackage(),
        patch,
      );
      return LearnDocument.fromLearnPackage(nextPackage);
    }
    throw ArgumentError.value(patch, 'patch', 'Unsupported learn patch type');
  }

  LearnValidationResult validate({
    LearnValidationLevel level = LearnValidationLevel.draft,
  }) {
    return const LearnValidator().validate(toLearnPackage(), level: level);
  }

  LearnDocument _applyDocumentPatch(LearnDocumentPatch patch) {
    return switch (patch) {
      InsertNodePatch() => _insertNode(patch),
      ReplaceNodePatch() => _replaceNode(patch),
      MoveNodePatch() => _moveNode(patch),
      DeleteNodePatch() => _deleteNode(patch),
      SetNodeTextPatch() => _setNodeText(patch),
      SetQuizAnswerPatch() => _setQuizAnswer(patch),
      PopulateSectionPatch() => _populateSection(patch),
    };
  }

  LearnDocument _copyWith({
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
    List<String>? objectives,
    List<LearnSection>? sections,
    List<GoalNode>? goals,
    List<SourceNode>? sources,
    Set<String>? deletedIds,
  }) {
    return LearnDocument._(
      manifest: manifest,
      assetBytes: assetBytes,
      courseId: courseId,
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
      objectives: objectives ?? this.objectives,
      sections: sections ?? this.sections,
      masteryRule: masteryRule,
      goals: goals ?? this.goals,
      sources: sources ?? this.sources,
      allocator: _allocator,
      deletedIds: deletedIds ?? _deletedIds,
    );
  }

  LearnDocument _insertNode(InsertNodePatch patch) {
    final freshNode = _freshNodeTree(patch.node);
    return _copyWith(
      sections: [
        for (final section in sections)
          if (section.id == patch.sectionId)
            section.copyWith(
              nodes: [...section.nodes]
                ..insert(_insertIndex(section.nodes, patch), freshNode),
            )
          else
            section,
      ],
    );
  }

  LearnDocument _replaceNode(ReplaceNodePatch patch) {
    final freshNode = _freshNodeTree(patch.node);
    return _copyWith(
      sections: [
        for (final section in sections)
          section.copyWith(
            nodes: [
              for (final node in section.nodes)
                if (node.id == patch.targetId) freshNode else node,
            ],
          ),
      ],
      deletedIds: {..._deletedIds, patch.targetId},
    );
  }

  LearnDocument _moveNode(MoveNodePatch patch) {
    LearnNode? moving;
    final withoutMoving = <LearnSection>[];
    for (final section in sections) {
      final nodes = <LearnNode>[];
      for (final node in section.nodes) {
        if (node.id == patch.targetId && moving == null) {
          moving = node;
        } else {
          nodes.add(node);
        }
      }
      withoutMoving.add(section.copyWith(nodes: nodes));
    }
    if (moving == null) return this;
    return _copyWith(
      sections: [
        for (final section in withoutMoving)
          if (section.id == patch.sectionId)
            section.copyWith(
              nodes: [...section.nodes]
                ..insert(_insertIndex(section.nodes, patch), moving),
            )
          else
            section,
      ],
    );
  }

  LearnDocument _deleteNode(DeleteNodePatch patch) {
    return _copyWith(
      sections: [
        for (final section in sections)
          section.copyWith(
            nodes: section.nodes
                .where((node) => node.id != patch.targetId)
                .toList(growable: false),
          ),
      ],
      deletedIds: {..._deletedIds, patch.targetId},
    );
  }

  LearnDocument _setNodeText(SetNodeTextPatch patch) {
    LearnNode update(LearnNode node) {
      if (node.id == patch.targetId) {
        return switch (node) {
          HeadingNode() => node.copyWith(text: patch.value),
          ParagraphNode() =>
            patch.field == 'title'
                ? node.copyWith(title: patch.value)
                : node.copyWith(text: patch.value),
          CalloutNode() =>
            patch.field == 'title'
                ? CalloutNode(id: node.id, title: patch.value, text: node.text)
                : CalloutNode(
                    id: node.id,
                    title: node.title,
                    text: patch.value,
                  ),
          TextInputNode() => TextInputNode(id: node.id, prompt: patch.value),
          AudioInputNode() => AudioInputNode(id: node.id, prompt: patch.value),
          ImageInputNode() => ImageInputNode(id: node.id, prompt: patch.value),
          TeacherNoteNode() => TeacherNoteNode(id: node.id, text: patch.value),
          OptionNode() => node.copyWith(text: patch.value),
          QuestionNode() => node.copyWith(text: patch.value),
          _ => node,
        };
      }
      if (node is QuizNode) {
        return node.copyWith(
          question: _updateQuestionNode(node.question, update),
        );
      }
      return node;
    }

    return _copyWith(
      sections: [
        for (final section in sections)
          section.copyWith(nodes: section.nodes.map(update).toList()),
      ],
    );
  }

  LearnDocument _setQuizAnswer(SetQuizAnswerPatch patch) {
    return _copyWith(
      sections: [
        for (final section in sections)
          section.copyWith(
            nodes: [
              for (final node in section.nodes)
                if (node is QuizNode && node.id == patch.quizId)
                  node.copyWith(
                    question: node.question.copyWith(
                      correctIndex:
                          patch.correctIndex ?? node.question.correctIndex,
                      options: [
                        for (
                          var index = 0;
                          index < node.question.options.length;
                          index++
                        )
                          if (index == patch.optionIndex)
                            node.question.options[index].copyWith(
                              text: patch.value,
                              feedback: patch.feedback,
                            )
                          else
                            node.question.options[index],
                      ],
                    ),
                  )
                else
                  node,
            ],
          ),
      ],
    );
  }

  LearnDocument _populateSection(PopulateSectionPatch patch) {
    return _copyWith(
      sections: [
        for (final section in sections)
          if (section.id == patch.sectionId)
            section.copyWith(
              nodes: [for (final node in patch.nodes) _freshNodeTree(node)],
            )
          else
            section,
      ],
    );
  }

  QuestionNode _updateQuestionNode(
    QuestionNode question,
    LearnNode Function(LearnNode node) update,
  ) {
    final updated = update(question);
    final nextQuestion = updated is QuestionNode ? updated : question;
    return nextQuestion.copyWith(
      options: [
        for (final option in nextQuestion.options)
          switch (update(option)) {
            OptionNode changed => changed,
            _ => option,
          },
      ],
    );
  }

  int _insertIndex(List<LearnNode> nodes, Object patch) {
    if (patch is InsertNodePatch &&
        patch.position == LearnPatchPosition.atIndex &&
        patch.index != null) {
      return patch.index!.clamp(0, nodes.length);
    }
    if (patch is MoveNodePatch &&
        patch.position == LearnPatchPosition.atIndex &&
        patch.index != null) {
      return patch.index!.clamp(0, nodes.length);
    }
    final position = switch (patch) {
      InsertNodePatch() => patch.position,
      MoveNodePatch() => patch.position,
      _ => LearnPatchPosition.end,
    };
    final referenceId = switch (patch) {
      InsertNodePatch() => patch.targetId,
      MoveNodePatch() => patch.referenceId,
      _ => null,
    };
    final referenceIndex = referenceId == null
        ? -1
        : nodes.indexWhere((node) => node.id == referenceId);
    if (referenceIndex == -1) return nodes.length;
    return switch (position) {
      LearnPatchPosition.before => referenceIndex,
      LearnPatchPosition.after => referenceIndex + 1,
      LearnPatchPosition.atIndex => nodes.length,
      LearnPatchPosition.end => nodes.length,
    };
  }

  LearnNode _freshNodeTree(LearnNode node) {
    return switch (node) {
      HeadingNode() => node.copyWith(
        id: _allocator.next(LearnEditIdAllocator.headingPrefix),
      ),
      ParagraphNode() => node.copyWith(
        id: _allocator.next(LearnEditIdAllocator.paragraphPrefix),
      ),
      ListNode() => node.copyWith(
        id: _allocator.next(LearnEditIdAllocator.listPrefix),
        items: [
          for (final item in node.items)
            ListItemNode(
              id: _allocator.next(LearnEditIdAllocator.listItemPrefix),
              text: item.text,
            ),
        ],
      ),
      DefinitionsNode() => DefinitionsNode(
        id: _allocator.next(LearnEditIdAllocator.definitionPrefix),
        title: node.title,
        entries: [
          for (final entry in node.entries)
            DefinitionNode(
              id: _allocator.next(LearnEditIdAllocator.definitionPrefix),
              term: entry.term,
              definition: entry.definition,
            ),
        ],
      ),
      CalloutNode() => CalloutNode(
        id: _allocator.next(LearnEditIdAllocator.calloutPrefix),
        title: node.title,
        text: node.text,
      ),
      QuizNode() => QuizNode(
        id: _allocator.next(LearnEditIdAllocator.quizPrefix),
        question: QuestionNode(
          id: _allocator.next(LearnEditIdAllocator.questionPrefix),
          text: node.question.text,
          options: [
            for (final option in node.question.options)
              OptionNode(
                id: _allocator.next(LearnEditIdAllocator.optionPrefix),
                text: option.text,
                feedback: option.feedback,
              ),
          ],
          correctIndex: node.question.correctIndex,
          hint: node.question.hint,
          questionType: node.question.questionType,
          correctIndexes: node.question.correctIndexes,
        ),
      ),
      TextInputNode() => TextInputNode(
        id: _allocator.next(LearnEditIdAllocator.textInputPrefix),
        prompt: node.prompt,
      ),
      AudioInputNode() => AudioInputNode(
        id: _allocator.next(LearnEditIdAllocator.audioInputPrefix),
        prompt: node.prompt,
      ),
      ImageInputNode() => ImageInputNode(
        id: _allocator.next(LearnEditIdAllocator.imageInputPrefix),
        prompt: node.prompt,
      ),
      TeacherNoteNode() => TeacherNoteNode(
        id: _allocator.next(LearnEditIdAllocator.notePrefix),
        text: node.text,
      ),
      GoalNode() => GoalNode(
        id: _allocator.next(LearnEditIdAllocator.goalPrefix),
        description: node.description,
        successCriteria: node.successCriteria,
      ),
      SourceNode() => SourceNode(
        id: _allocator.next(LearnEditIdAllocator.sourcePrefix),
        sourceKind: node.sourceKind,
        name: node.name,
        assetPath: node.assetPath,
        extractedText: node.extractedText,
        text: node.text,
      ),
      ListItemNode() ||
      DefinitionNode() ||
      QuestionNode() ||
      OptionNode() => node,
    };
  }

  static LearnNode _nodeFromBlock(
    LessonBlock block,
    LearnEditIdAllocator allocator,
    String Function(String rawId, String prefix) idFor,
  ) {
    return switch (block.type) {
      LessonBlockType.heading => HeadingNode(
        id: idFor(block.id, LearnEditIdAllocator.headingPrefix),
        level: 1,
        text: block.title ?? block.text ?? '',
      ),
      LessonBlockType.heading2 => HeadingNode(
        id: idFor(block.id, LearnEditIdAllocator.headingPrefix),
        level: 2,
        text: block.title ?? block.text ?? '',
      ),
      LessonBlockType.heading3 => HeadingNode(
        id: idFor(block.id, LearnEditIdAllocator.headingPrefix),
        level: 3,
        text: block.title ?? block.text ?? '',
      ),
      LessonBlockType.paragraph => ParagraphNode(
        id: idFor(block.id, LearnEditIdAllocator.paragraphPrefix),
        title: block.title,
        text: block.text ?? '',
      ),
      LessonBlockType.bulletList || LessonBlockType.numberedList => ListNode(
        id: idFor(block.id, LearnEditIdAllocator.listPrefix),
        ordered: block.type == LessonBlockType.numberedList,
        items: [
          for (final item in (block.text ?? '').split(RegExp(r'\r?\n')))
            if (item.trim().isNotEmpty)
              ListItemNode(
                id: allocator.next(LearnEditIdAllocator.listItemPrefix),
                text: item.trim(),
              ),
        ],
      ),
      LessonBlockType.definitions => DefinitionsNode(
        id: idFor(block.id, LearnEditIdAllocator.definitionPrefix),
        title: block.title ?? 'Key Definitions',
        entries: [
          for (final entry in block.items.entries)
            DefinitionNode(
              id: allocator.next(LearnEditIdAllocator.definitionPrefix),
              term: entry.key,
              definition: entry.value,
            ),
        ],
      ),
      LessonBlockType.highlight => CalloutNode(
        id: idFor(block.id, LearnEditIdAllocator.calloutPrefix),
        title: block.title ?? 'Highlight',
        text: block.text ?? '',
      ),
      LessonBlockType.multipleChoice => _quizNodeFromBlock(
        block,
        allocator,
        idFor,
      ),
      LessonBlockType.textInput => TextInputNode(
        id: idFor(block.id, LearnEditIdAllocator.textInputPrefix),
        prompt: block.prompt ?? '',
      ),
      LessonBlockType.audioResponse => AudioInputNode(
        id: idFor(block.id, LearnEditIdAllocator.audioInputPrefix),
        prompt: block.prompt ?? '',
      ),
      LessonBlockType.imageResponse => ImageInputNode(
        id: idFor(block.id, LearnEditIdAllocator.imageInputPrefix),
        prompt: block.prompt ?? '',
      ),
    };
  }

  static QuizNode _quizNodeFromBlock(
    LessonBlock block,
    LearnEditIdAllocator allocator,
    String Function(String rawId, String prefix) idFor,
  ) {
    final question = block.question;
    return QuizNode(
      id: idFor(block.id, LearnEditIdAllocator.quizPrefix),
      question: QuestionNode(
        id: idFor(question?.id ?? '', LearnEditIdAllocator.questionPrefix),
        text: question?.question ?? '',
        options: [
          for (var index = 0; index < (question?.options.length ?? 0); index++)
            OptionNode(
              id: idFor(
                index < (question?.optionIds.length ?? 0)
                    ? question!.optionIds[index]
                    : '',
                LearnEditIdAllocator.optionPrefix,
              ),
              text: question!.options[index],
              feedback: question.explanations[index] ?? '',
            ),
        ],
        correctIndex: question?.correctIndex ?? 0,
        hint: question?.hint ?? '',
        questionType: question?.questionType ?? 'singleChoice',
        correctIndexes: question?.correctIndexes ?? const [],
      ),
    );
  }

  static bool _isTrustedEditId(String id) {
    if (!RegExp(r'^[a-z]-[A-Za-z0-9]{2,}$').hasMatch(id)) return false;
    return const {
      LearnEditIdAllocator.coursePrefix,
      LearnEditIdAllocator.sectionPrefix,
      LearnEditIdAllocator.headingPrefix,
      LearnEditIdAllocator.paragraphPrefix,
      LearnEditIdAllocator.listPrefix,
      LearnEditIdAllocator.listItemPrefix,
      LearnEditIdAllocator.definitionPrefix,
      LearnEditIdAllocator.calloutPrefix,
      LearnEditIdAllocator.quizPrefix,
      LearnEditIdAllocator.questionPrefix,
      LearnEditIdAllocator.optionPrefix,
      LearnEditIdAllocator.textInputPrefix,
      LearnEditIdAllocator.audioInputPrefix,
      LearnEditIdAllocator.imageInputPrefix,
      LearnEditIdAllocator.notePrefix,
      LearnEditIdAllocator.goalPrefix,
      LearnEditIdAllocator.sourcePrefix,
    }.contains(id.substring(0, 1));
  }
}

class _LearnDocumentIndex {
  const _LearnDocumentIndex({
    required this.ids,
    required this.nodes,
    required this.blocks,
  });

  final Set<String> ids;
  final Map<String, LearnNode> nodes;
  final Map<String, LearnNode> blocks;

  factory _LearnDocumentIndex.build({
    required String courseId,
    required List<SourceNode> sources,
    required List<LearnSection> sections,
    required List<GoalNode> goals,
  }) {
    final ids = <String>{courseId};
    final nodes = <String, LearnNode>{};
    final blocks = <String, LearnNode>{};

    void addNode(LearnNode node, {bool block = false}) {
      ids.add(node.id);
      nodes[node.id] = node;
      if (block) blocks[node.id] = node;
      switch (node) {
        case ListNode():
          for (final item in node.items) {
            addNode(item);
          }
        case DefinitionsNode():
          for (final entry in node.entries) {
            addNode(entry);
          }
        case QuizNode():
          addNode(node.question);
        case QuestionNode():
          for (final option in node.options) {
            addNode(option);
          }
        default:
          break;
      }
    }

    for (final source in sources) {
      addNode(source);
    }
    for (final section in sections) {
      ids.add(section.id);
      for (final node in section.nodes) {
        addNode(node, block: true);
      }
    }
    for (final goal in goals) {
      addNode(goal);
    }
    return _LearnDocumentIndex(ids: ids, nodes: nodes, blocks: blocks);
  }
}
