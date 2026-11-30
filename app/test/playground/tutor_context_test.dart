import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_policy.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/lesson_block.dart';
import 'package:kaiwe/playground/tutor_context.dart';

void main() {
  InferenceRequest build(String lessonText) => InferenceRequest(
    systemPrompt: 'You are Fyre.',
    purpose: 'student_tutor',
    maxOutputTokens: 480,
    prompt: 'Explain indirect speech for me.',
    context: {
      'currentLessonTitle': 'Indirect speech',
      'lessonText': lessonText,
    },
  );

  test('a long lesson is trimmed until Fyre can run on device', () {
    final longText = List.filled(
      400,
      'He said, "I am going to the market now."',
    ).join(' ');
    expect(canRunOnDevice(build(longText)), isFalse);

    final request = fitTutorRequestOnDevice(lessonText: longText, build: build);

    expect(canRunOnDevice(request), isTrue);
    final kept = request.context['lessonText']! as String;
    expect(kept, startsWith('He said'));
    expect(kept.length, greaterThan(5000));
  });

  test('a short lesson is sent unchanged', () {
    final request = fitTutorRequestOnDevice(lessonText: 'Short.', build: build);
    expect(request.context['lessonText'], 'Short.');
  });

  test('lesson text keeps questions but not answers', () {
    const lesson = LessonDraft(
      id: 'l1',
      title: 'Indirect speech',
      blocks: [
        LessonBlock(
          id: 'b1',
          type: LessonBlockType.paragraph,
          text: 'Reported speech drops the quotes.',
        ),
      ],
    );
    expect(lessonPlainText(lesson), 'Reported speech drops the quotes.');
  });
}
