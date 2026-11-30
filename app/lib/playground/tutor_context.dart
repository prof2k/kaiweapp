import '../ai/inference/inference_client.dart';
import '../ai/inference/inference_policy.dart';
import '../domain/models/course_draft.dart';

/// The lesson's readable text, one block per line. Questions keep their
/// wording and options but never their answers.
String lessonPlainText(LessonDraft lesson) => [
  for (final block in lesson.blocks)
    [
      block.title,
      block.text,
      block.prompt,
      block.question?.question,
      ...?block.question?.options,
      for (final entry in block.items.entries) '${entry.key}: ${entry.value}',
    ].whereType<String>().where((part) => part.trim().isNotEmpty).join('\n'),
].where((text) => text.isNotEmpty).join('\n\n');

/// Builds a request whose input fits the on-device budget by trimming the end
/// of [lessonText]. The question and instructions are never trimmed.
InferenceRequest fitTutorRequestOnDevice({
  required String lessonText,
  required InferenceRequest Function(String lessonText) build,
}) {
  var text = lessonText;
  var request = build(text);
  while (text.isNotEmpty) {
    final overflow = onDeviceInputBytes(request) - onDeviceInputLimitBytes;
    if (overflow <= 0) break;
    // Escaping and multi-byte characters make bytes exceed characters, so
    // cutting by the byte overflow (plus a margin) always makes progress.
    final keep = text.length - overflow - 32;
    text = keep > 0 ? '${text.substring(0, keep).trimRight()}…' : '';
    request = build(text);
  }
  return request;
}
