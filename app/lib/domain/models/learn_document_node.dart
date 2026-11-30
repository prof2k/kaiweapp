import 'course_draft.dart';
import 'lesson_block.dart';
import 'tutor_goal.dart';

enum LearnNodeKind {
  heading,
  paragraph,
  list,
  listItem,
  definition,
  callout,
  quiz,
  question,
  option,
  textInput,
  audioInput,
  imageInput,
  teacherNote,
  goal,
  source,
}

sealed class LearnNode {
  const LearnNode({required this.id, required this.kind});

  final String id;
  final LearnNodeKind kind;
}

final class LearnSection {
  const LearnSection({
    required this.id,
    required this.title,
    required this.nodes,
    this.summary,
  });

  final String id;
  final String title;
  final List<LearnNode> nodes;
  final String? summary;

  LearnSection copyWith({String? id, String? title, List<LearnNode>? nodes}) {
    return LearnSection(
      id: id ?? this.id,
      title: title ?? this.title,
      nodes: nodes ?? this.nodes,
      summary: summary,
    );
  }
}

final class HeadingNode extends LearnNode {
  const HeadingNode({
    required super.id,
    required this.level,
    required this.text,
  }) : super(kind: LearnNodeKind.heading);

  final int level;
  final String text;

  HeadingNode copyWith({String? id, int? level, String? text}) {
    return HeadingNode(
      id: id ?? this.id,
      level: level ?? this.level,
      text: text ?? this.text,
    );
  }
}

final class ParagraphNode extends LearnNode {
  const ParagraphNode({required super.id, this.title, required this.text})
    : super(kind: LearnNodeKind.paragraph);

  final String? title;
  final String text;

  ParagraphNode copyWith({String? id, String? title, String? text}) {
    return ParagraphNode(
      id: id ?? this.id,
      title: title ?? this.title,
      text: text ?? this.text,
    );
  }
}

final class ListNode extends LearnNode {
  const ListNode({
    required super.id,
    required this.ordered,
    required this.items,
  }) : super(kind: LearnNodeKind.list);

  final bool ordered;
  final List<ListItemNode> items;

  ListNode copyWith({String? id, bool? ordered, List<ListItemNode>? items}) {
    return ListNode(
      id: id ?? this.id,
      ordered: ordered ?? this.ordered,
      items: items ?? this.items,
    );
  }
}

final class ListItemNode extends LearnNode {
  const ListItemNode({required super.id, required this.text})
    : super(kind: LearnNodeKind.listItem);

  final String text;
}

final class DefinitionNode extends LearnNode {
  const DefinitionNode({
    required super.id,
    required this.term,
    required this.definition,
  }) : super(kind: LearnNodeKind.definition);

  final String term;
  final String definition;
}

final class DefinitionsNode extends LearnNode {
  const DefinitionsNode({
    required super.id,
    required this.title,
    required this.entries,
  }) : super(kind: LearnNodeKind.definition);

  final String title;
  final List<DefinitionNode> entries;
}

final class CalloutNode extends LearnNode {
  const CalloutNode({
    required super.id,
    required this.title,
    required this.text,
  }) : super(kind: LearnNodeKind.callout);

  final String title;
  final String text;
}

final class QuizNode extends LearnNode {
  const QuizNode({required super.id, required this.question})
    : super(kind: LearnNodeKind.quiz);

  final QuestionNode question;

  QuizNode copyWith({String? id, QuestionNode? question}) {
    return QuizNode(id: id ?? this.id, question: question ?? this.question);
  }
}

final class QuestionNode extends LearnNode {
  const QuestionNode({
    required super.id,
    required this.text,
    required this.options,
    required this.correctIndex,
    required this.hint,
    this.questionType = 'singleChoice',
    this.correctIndexes = const [],
  }) : super(kind: LearnNodeKind.question);

  final String text;
  final List<OptionNode> options;
  final int correctIndex;
  final String hint;
  final String questionType;
  final List<int> correctIndexes;

  QuestionNode copyWith({
    String? id,
    String? text,
    List<OptionNode>? options,
    int? correctIndex,
    String? hint,
    String? questionType,
    List<int>? correctIndexes,
  }) {
    return QuestionNode(
      id: id ?? this.id,
      text: text ?? this.text,
      options: options ?? this.options,
      correctIndex: correctIndex ?? this.correctIndex,
      hint: hint ?? this.hint,
      questionType: questionType ?? this.questionType,
      correctIndexes: correctIndexes ?? this.correctIndexes,
    );
  }
}

final class OptionNode extends LearnNode {
  const OptionNode({
    required super.id,
    required this.text,
    required this.feedback,
  }) : super(kind: LearnNodeKind.option);

  final String text;
  final String feedback;

  OptionNode copyWith({String? id, String? text, String? feedback}) {
    return OptionNode(
      id: id ?? this.id,
      text: text ?? this.text,
      feedback: feedback ?? this.feedback,
    );
  }
}

sealed class ResponseNode extends LearnNode {
  const ResponseNode({
    required super.id,
    required super.kind,
    required this.prompt,
  });

  final String prompt;
}

final class TextInputNode extends ResponseNode {
  const TextInputNode({required super.id, required super.prompt})
    : super(kind: LearnNodeKind.textInput);
}

final class AudioInputNode extends ResponseNode {
  const AudioInputNode({required super.id, required super.prompt})
    : super(kind: LearnNodeKind.audioInput);
}

final class ImageInputNode extends ResponseNode {
  const ImageInputNode({required super.id, required super.prompt})
    : super(kind: LearnNodeKind.imageInput);
}

final class TeacherNoteNode extends LearnNode {
  const TeacherNoteNode({required super.id, required this.text})
    : super(kind: LearnNodeKind.teacherNote);

  final String text;
}

final class GoalNode extends LearnNode {
  const GoalNode({
    required super.id,
    required this.description,
    required this.successCriteria,
  }) : super(kind: LearnNodeKind.goal);

  final String description;
  final String successCriteria;

  TutorGoal toTutorGoal() {
    return TutorGoal(
      id: id,
      description: description,
      successCriteria: successCriteria,
    );
  }
}

final class SourceNode extends LearnNode {
  const SourceNode({
    required super.id,
    required this.sourceKind,
    required this.name,
    this.assetPath,
    this.extractedText,
    this.text,
  }) : super(kind: LearnNodeKind.source);

  final SourceMaterialKind sourceKind;
  final String name;
  final String? assetPath;
  final String? extractedText;
  final String? text;

  SourceMaterial toSourceMaterial() {
    return SourceMaterial(
      id: id,
      kind: sourceKind,
      name: name,
      assetPath: assetPath,
      extractedText: extractedText,
      text: text,
    );
  }
}

extension LearnNodeBlockProjection on LearnNode {
  LessonBlock? toLessonBlock() {
    final node = this;
    return switch (node) {
      HeadingNode() => LessonBlock(
        id: node.id,
        type: switch (node.level) {
          1 => LessonBlockType.heading,
          2 => LessonBlockType.heading2,
          _ => LessonBlockType.heading3,
        },
        title: node.text,
        text: node.text,
      ),
      ParagraphNode() => LessonBlock(
        id: node.id,
        type: LessonBlockType.paragraph,
        title: node.title,
        text: node.text,
      ),
      ListNode() => LessonBlock(
        id: node.id,
        type: node.ordered
            ? LessonBlockType.numberedList
            : LessonBlockType.bulletList,
        text: node.items.map((item) => item.text).join('\n'),
      ),
      DefinitionsNode() => LessonBlock(
        id: node.id,
        type: LessonBlockType.definitions,
        title: node.title,
        items: {for (final entry in node.entries) entry.term: entry.definition},
      ),
      CalloutNode() => LessonBlock(
        id: node.id,
        type: LessonBlockType.highlight,
        title: node.title,
        text: node.text,
      ),
      QuizNode() => LessonBlock(
        id: node.id,
        type: LessonBlockType.multipleChoice,
        question: QuestionBlock(
          id: node.question.id,
          question: node.question.text,
          options: [for (final option in node.question.options) option.text],
          optionIds: [for (final option in node.question.options) option.id],
          correctIndex: node.question.correctIndex,
          questionType: node.question.questionType,
          correctIndexes: node.question.correctIndexes,
          hint: node.question.hint,
          explanations: {
            for (var index = 0; index < node.question.options.length; index++)
              if (node.question.options[index].feedback.isNotEmpty)
                index: node.question.options[index].feedback,
          },
        ),
      ),
      TextInputNode() => LessonBlock(
        id: node.id,
        type: LessonBlockType.textInput,
        prompt: node.prompt,
      ),
      AudioInputNode() => LessonBlock(
        id: node.id,
        type: LessonBlockType.audioResponse,
        prompt: node.prompt,
      ),
      ImageInputNode() => LessonBlock(
        id: node.id,
        type: LessonBlockType.imageResponse,
        prompt: node.prompt,
      ),
      ListItemNode() ||
      DefinitionNode() ||
      QuestionNode() ||
      OptionNode() ||
      TeacherNoteNode() ||
      GoalNode() ||
      SourceNode() => null,
    };
  }
}
