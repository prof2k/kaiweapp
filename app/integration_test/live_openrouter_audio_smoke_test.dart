import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/openrouter_gemma_client.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _runLive = bool.fromEnvironment('KAIWE_RUN_LIVE_OPENROUTER_AUDIO');
const _audioPath = String.fromEnvironment('KAIWE_AUDIO_SMOKE_PATH');
const _definedApiKey = String.fromEnvironment('OPENROUTER_API_KEY');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'OpenRouter transcribes a real audio attachment before Gemma reasoning',
    (_) async {
      final apiKey = await _loadApiKey();
      expect(
        apiKey,
        isNotEmpty,
        reason: 'Save an OpenRouter key in Kaiwe Settings before this smoke.',
      );
      expect(
        _audioPath,
        isNotEmpty,
        reason: 'Pass KAIWE_AUDIO_SMOKE_PATH with a short WAV fixture.',
      );
      final audioFile = File(_audioPath);
      expect(audioFile.existsSync(), isTrue);

      final response = await OpenRouterGemmaClient(apiKeyOverride: apiKey)
          .complete(
            InferenceRequest(
              systemPrompt:
                  'Read the supplied audio transcript and report the spoken '
                  'passphrase exactly. Do not invent missing words.',
              prompt:
                  'Return JSON with one string field named heard containing only '
                  'the spoken passphrase.',
              attachments: [
                InferenceAttachment(
                  name: audioFile.uri.pathSegments.last,
                  mimeType: 'audio/wav',
                  bytes: await audioFile.readAsBytes(),
                ),
              ],
              expectedSchema: const {
                'name': 'kaiwe_audio_smoke',
                'strict': true,
                'schema': {
                  'type': 'object',
                  'additionalProperties': false,
                  'properties': {
                    'heard': {'type': 'string'},
                  },
                  'required': ['heard'],
                },
              },
              purpose: 'live_audio_smoke',
              maxOutputTokens: 80,
            ),
          );

      final heard =
          response.structured['heard']?.toString().toLowerCase() ?? '';
      expect(heard, contains('blue'));
      expect(heard, contains('lantern'));
      expect(heard, contains('seven'));
    },
    skip: !_runLive,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

Future<String> _loadApiKey() async {
  final defined = _definedApiKey.trim();
  if (defined.isNotEmpty) return defined;
  final preferences = await SharedPreferences.getInstance();
  final store = await SharedPreferencesModelRuntimeSettingsStore.load(
    preferences,
  );
  return store.loadSettings().openRouterApiKey.trim();
}
