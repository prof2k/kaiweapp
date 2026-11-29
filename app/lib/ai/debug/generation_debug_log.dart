import 'package:flutter/foundation.dart';

class GenerationDebugLog {
  const GenerationDebugLog._();

  static const enabled = bool.fromEnvironment(
    'KAIWE_GENERATION_LOGS',
    defaultValue: !kReleaseMode,
  );

  static bool shouldSampleStreamEvent(
    int eventCount, {
    bool terminal = false,
    bool structured = false,
  }) {
    return eventCount <= 3 || eventCount % 50 == 0 || terminal || structured;
  }

  static void generation(
    String message, [
    Map<String, Object?> data = const {},
  ]) {
    _write('[Generation]', message, data);
  }

  static void gemma(String message, [Map<String, Object?> data = const {}]) {
    _write('[Gemma]', message, data);
  }

  static void parser(String message, [Map<String, Object?> data = const {}]) {
    _write('[Parser]', message, data);
  }

  static void submodule(
    String message, [
    Map<String, Object?> data = const {},
  ]) {
    _write('[Submodule]', message, data);
  }

  static void state(String message, [Map<String, Object?> data = const {}]) {
    _write('[State]', message, data);
  }

  static void markdown(String message, [Map<String, Object?> data = const {}]) {
    _write('[Markdown]', message, data);
  }

  static void error(
    String prefix,
    String message,
    Object error, [
    StackTrace? stackTrace,
    Map<String, Object?> data = const {},
  ]) {
    _write(prefix, message, {...data, 'error': error.toString()});
    if (stackTrace != null) {
      debugPrint('$prefix stackTrace=$stackTrace');
    }
  }

  static String snippet(String text, {int? offset, int radius = 180}) {
    final source = text.replaceAll('\n', r'\n');
    if (source.isEmpty) return '';
    final center = (offset ?? 0).clamp(0, source.length);
    final start = (center - radius).clamp(0, source.length);
    final end = (center + radius).clamp(0, source.length);
    return source.substring(start, end);
  }

  static void _write(String prefix, String message, Map<String, Object?> data) {
    if (!enabled) return;
    final timestamp = DateTime.now().toIso8601String();
    final fields = data.entries
        .where((entry) => entry.value != null)
        .map((entry) => '${entry.key}=${entry.value}')
        .join(' ');
    debugPrint(
      fields.isEmpty
          ? '$prefix $timestamp $message'
          : '$prefix $timestamp $message $fields',
    );
  }
}
