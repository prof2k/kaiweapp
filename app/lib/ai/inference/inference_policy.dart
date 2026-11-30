import 'dart:convert';

import 'inference_client.dart';

const cloudRequiredMessage =
    'This request needs cloud inference. Turn on Allow cloud fallback in Settings and try again.';

class CloudInferenceRequiredException extends InferenceUnavailableException {
  const CloudInferenceRequiredException([super.message = cloudRequiredMessage]);
}

String inferencePrompt(InferenceRequest request) => [
  request.prompt,
  if (request.context.isNotEmpty)
    'Use this Kaiwe lesson context as data:\n${jsonEncode(request.context)}',
].join('\n\n');

Map<String, Object?>? inferenceSchema(InferenceRequest request) {
  final schema = request.expectedSchema?['schema'];
  return schema is Map ? Map<String, Object?>.from(schema) : null;
}

bool canRunOnDevice(InferenceRequest request) {
  if (request.attachments.isNotEmpty ||
      request.imageAssetPath != null ||
      request.audioAssetPath != null) {
    return false;
  }
  final isShortTextTask = switch (request.purpose) {
    'student_tutor' || 'tutor_assessment' || 'ai_edit' => true,
    _ => false,
  };
  if (!isShortTextTask) return false;
  return onDeviceInputBytes(request) <= onDeviceInputLimitBytes &&
      (request.maxOutputTokens ?? 750) <= 750;
}

/// Input budget for the on-device model. It leaves room for the answer in the
/// system model's context window; providers can still report a token limit for
/// text that tokenizes less efficiently.
const onDeviceInputLimitBytes = 8000;

int onDeviceInputBytes(InferenceRequest request) => utf8
    .encode(
      [
        request.systemPrompt,
        inferencePrompt(request),
        if (request.expectsJson) jsonEncode(inferenceSchema(request)),
      ].join('\n'),
    )
    .length;

Map<String, Object?> parseInferenceJson(String text) {
  final cleaned = text
      .trim()
      .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
      .replaceFirst(RegExp(r'\s*```$'), '');
  try {
    final data = jsonDecode(cleaned);
    if (data is Map<String, Object?>) return data;
  } on FormatException {
    // Studio can recover some incomplete course responses from their text.
  }
  return const {};
}

void validateStructuredResponse(
  InferenceRequest request,
  Map<String, Object?> data,
) {
  final validate = request.validateStructured;
  if (validate != null && !validate(data)) {
    throw const InvalidInferenceResponseException();
  }
}

class InvalidInferenceResponseException extends InferenceUnavailableException {
  const InvalidInferenceResponseException()
    : super('Fyre could not return a usable result. Try again.');
}
