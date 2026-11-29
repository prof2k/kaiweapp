import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/debug/generation_debug_log.dart';

void main() {
  test(
    'stream diagnostics sample startup, checkpoints, and terminal events',
    () {
      expect(GenerationDebugLog.shouldSampleStreamEvent(1), isTrue);
      expect(GenerationDebugLog.shouldSampleStreamEvent(3), isTrue);
      expect(GenerationDebugLog.shouldSampleStreamEvent(4), isFalse);
      expect(GenerationDebugLog.shouldSampleStreamEvent(50), isTrue);
      expect(
        GenerationDebugLog.shouldSampleStreamEvent(51, terminal: true),
        isTrue,
      );
      expect(
        GenerationDebugLog.shouldSampleStreamEvent(51, structured: true),
        isTrue,
      );
    },
  );
}
