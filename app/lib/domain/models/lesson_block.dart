enum LessonBlockType {
  heading,
  heading2,
  heading3,
  paragraph,
  bulletList,
  numberedList,
  highlight,
  definitions,
  multipleChoice,
  textInput,
  audioResponse,
  imageResponse,
}

class LessonBlock {
  const LessonBlock({
    required this.id,
    required this.type,
    this.title,
    this.text,
    this.items = const {},
    this.question,
    this.prompt,
  });

  final String id;
  final LessonBlockType type;
  final String? title;
  final String? text;
  final Map<String, String> items;
  final QuestionBlock? question;
  final String? prompt;

  LessonBlock copyWith({
    String? id,
    LessonBlockType? type,
    String? title,
    String? text,
    Map<String, String>? items,
    QuestionBlock? question,
    String? prompt,
  }) {
    return LessonBlock(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      text: text ?? this.text,
      items: items ?? this.items,
      question: question ?? this.question,
      prompt: prompt ?? this.prompt,
    );
  }

  static LessonBlockType _parseType(String name) {
    for (final value in LessonBlockType.values) {
      if (value.name == name) return value;
    }
    return LessonBlockType.paragraph;
  }

  factory LessonBlock.fromJson(Map<String, dynamic> json) {
    return LessonBlock(
      id: json['id'] as String,
      type: _parseType(json['type'] as String),
      title: json['title'] as String?,
      text: json['text'] as String?,
      items: (json['items'] as Map<String, dynamic>? ?? const {}).map(
        (key, value) => MapEntry(key, value as String),
      ),
      question: json['question'] == null
          ? null
          : QuestionBlock.fromJson(json['question'] as Map<String, dynamic>),
      prompt: json['prompt'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.name,
      if (title != null) 'title': title,
      if (text != null) 'text': text,
      if (items.isNotEmpty) 'items': items,
      if (question != null) 'question': question!.toJson(),
      if (prompt != null) 'prompt': prompt,
    };
  }
}

class QuestionBlock {
  const QuestionBlock({
    required this.id,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.hint,
    this.questionType = 'singleChoice',
    this.correctIndexes = const [],
    this.optionIds = const [],
    this.explanations = const {},
  });

  final String id;
  final String question;
  final List<String> options;
  final List<String> optionIds;
  final int correctIndex;
  final String questionType;
  final List<int> correctIndexes;
  final String hint;
  final Map<int, String> explanations;

  QuestionBlock copyWith({
    String? id,
    String? question,
    List<String>? options,
    List<String>? optionIds,
    int? correctIndex,
    String? questionType,
    List<int>? correctIndexes,
    String? hint,
    Map<int, String>? explanations,
  }) {
    return QuestionBlock(
      id: id ?? this.id,
      question: question ?? this.question,
      options: options ?? this.options,
      optionIds: optionIds ?? this.optionIds,
      correctIndex: correctIndex ?? this.correctIndex,
      questionType: questionType ?? this.questionType,
      correctIndexes: correctIndexes ?? this.correctIndexes,
      hint: hint ?? this.hint,
      explanations: explanations ?? this.explanations,
    );
  }

  factory QuestionBlock.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'] as List<dynamic>;
    final options = <String>[];
    final optionIds = <String>[];
    for (var index = 0; index < rawOptions.length; index++) {
      final option = rawOptions[index];
      if (option is Map<String, dynamic>) {
        options.add(option['text'] as String? ?? '');
        optionIds.add(
          option['id'] as String? ?? '${json['id']}-option-${index + 1}',
        );
      } else {
        options.add(option as String);
        optionIds.add('${json['id']}-option-${index + 1}');
      }
    }
    final rawCorrectIndexes = json['correctIndexes'];
    final correctIndex = json['correctIndex'] as int? ?? 0;
    return QuestionBlock(
      id: json['id'] as String,
      question: json['question'] as String,
      options: options,
      optionIds: optionIds,
      correctIndex: correctIndex,
      questionType:
          json['questionType'] as String? ??
          json['type'] as String? ??
          'singleChoice',
      correctIndexes: rawCorrectIndexes is List
          ? [
              for (final item in rawCorrectIndexes)
                if (item is int) item,
            ]
          : const [],
      hint: json['hint'] as String,
      explanations: (json['explanations'] as Map<String, dynamic>? ?? const {})
          .map((key, value) => MapEntry(int.parse(key), value as String)),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'question': question,
      'options': [
        for (var index = 0; index < options.length; index++)
          {
            'id': _optionId(index),
            'text': options[index],
            if (explanations[index]?.isNotEmpty ?? false)
              'feedback': explanations[index],
          },
      ],
      'correctIndex': correctIndex,
      'questionType': questionType,
      if (correctIndexes.isNotEmpty) 'correctIndexes': correctIndexes,
      'hint': hint,
      if (explanations.isNotEmpty)
        'explanations': explanations.map(
          (key, value) => MapEntry(key.toString(), value),
        ),
    };
  }

  String _optionId(int index) {
    if (index < optionIds.length && optionIds[index].trim().isNotEmpty) {
      return optionIds[index];
    }
    return '$id-option-${index + 1}';
  }
}
