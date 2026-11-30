import '../../domain/models/lesson_block.dart';
import '../inference/inference_client.dart';
import '../inference/inference_router.dart';
import '../prompts/prompt_templates.dart';

class TutorFeedback {
  const TutorFeedback({
    required this.message,
    required this.correct,
    required this.route,
  });

  final String message;
  final bool correct;
  final InferenceRoute route;
}

class TutorService {
  const TutorService({required InferenceRouter router}) : _router = router;

  final InferenceRouter _router;

  Future<TutorFeedback> evaluate({
    required LessonBlock block,
    String? textAnswer,
    int? selectedIndex,
    Set<int>? selectedIndexes,
    String? audioAssetPath,
    String? imageAssetPath,
    List<InferenceAttachment> attachments = const [],
    Map<String, Object?> assessmentContext = const {},
    InferenceCancellationToken? cancellationToken,
    void Function(InferenceProgress)? onProgress,
  }) async {
    final question = block.question;
    final assessmentPrompt = _assessmentPrompt(block);
    final sortedSelectedIndexes = selectedIndexes == null
        ? null
        : ([...selectedIndexes]..sort());
    final correctIndexes = question == null
        ? const <int>[]
        : question.correctIndexes.isNotEmpty
        ? ([...question.correctIndexes]..sort())
        : [question.correctIndex];
    final context = <String, Object?>{
      ...assessmentContext,
      'blockId': block.id,
      'assessmentType': block.type.name,
      'assessmentPrompt': assessmentPrompt,
      'studentAnswer': ?textAnswer,
      'selectedIndex': ?selectedIndex,
      'selectedIndexes': ?sortedSelectedIndexes,
      if (question != null) 'question': question.toJson(),
      'rubric': {
        'decisionRule':
            'Mark correct only when the response accurately answers the original assessment prompt using the supplied lesson context. A non-empty or on-topic response is not automatically correct.',
        'criteria': const [
          'Directly addresses the original prompt or question.',
          'Is factually consistent with the lesson context.',
          'Demonstrates the understanding requested by the assessment.',
        ],
        if (question != null) 'correctIndexes': correctIndexes,
        if (question != null && question.hint.trim().isNotEmpty)
          'hint': question.hint,
        if (question != null && question.explanations.isNotEmpty)
          'optionExplanations': question.explanations.map(
            (index, explanation) => MapEntry('$index', explanation),
          ),
      },
    };
    final request = InferenceRequest(
      systemPrompt: PromptTemplates.tutor,
      prompt: _evaluationPrompt(
        assessmentPrompt: assessmentPrompt,
        textAnswer: textAnswer,
        selectedIndex: selectedIndex,
        selectedIndexes: sortedSelectedIndexes,
      ),
      audioAssetPath: audioAssetPath,
      imageAssetPath: imageAssetPath,
      attachments: attachments,
      context: context,
      expectedSchema: _feedbackSchema,
      validateStructured: (value) {
        final message = value['message'];
        return value['correct'] is bool &&
            message is String &&
            message.trim().isNotEmpty;
      },
      purpose: 'tutor_assessment',
      cancellationToken: cancellationToken,
      maxOutputTokens: 300,
    );
    final response = onProgress == null
        ? await _router.complete(request)
        : await _router.completeWithProgress(
            request,
            onProgress,
            field: 'message',
          );
    final structuredMessage = response.structured['message'];
    return TutorFeedback(
      message:
          structuredMessage is String && structuredMessage.trim().isNotEmpty
          ? structuredMessage.trim()
          : response.text,
      correct: response.structured['correct'] == true,
      route: response.route,
    );
  }

  static const Map<String, Object?> _feedbackSchema = {
    'name': 'tutor_feedback',
    'strict': true,
    'schema': {
      'type': 'object',
      'properties': {
        'message': {'type': 'string'},
        'correct': {'type': 'boolean'},
      },
      'required': ['message', 'correct'],
      'additionalProperties': false,
    },
  };

  String _assessmentPrompt(LessonBlock block) {
    final candidates = [
      block.question?.question,
      block.prompt,
      block.title,
      block.text,
    ];
    for (final candidate in candidates) {
      final value = candidate?.trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return 'Evaluate the student response for this lesson check.';
  }

  String _evaluationPrompt({
    required String assessmentPrompt,
    String? textAnswer,
    int? selectedIndex,
    List<int>? selectedIndexes,
  }) {
    final response = switch ((textAnswer, selectedIndexes, selectedIndex)) {
      (final String answer, _, _) => answer,
      (_, final List<int> indexes, _) => indexes.join(', '),
      (_, _, final int index) => '$index',
      _ => 'Use the attached student media response.',
    };
    return '''Evaluate the student's response against the original assessment, rubric, and lesson context.

Original prompt/question:
$assessmentPrompt

Student response:
$response

Return JSON only. Set "correct" to true only when the response satisfies the rubric. Put short, student-friendly feedback in "message".''';
  }
}
