import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/app/kaiwe_app.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile_store.dart';

void main() {
  testWidgets('native Firebase hides the saved legacy provider controls', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final services = KaiweServices(
      useNativeFirebase: true,
      userProfileStore: MemoryUserProfileStore(
        const KaiweUserProfile(
          firstName: 'Nene',
          lastName: 'Ade',
          role: KaiweUserRole.teacher,
        ),
      ),
      modelRuntimeSettingsStore: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          allowNonLocalModels: true,
          cloudProvider: CloudModelProvider.cerebras,
          cerebrasApiKey: 'saved-test-key',
        ),
      ),
    );

    await tester.pumpWidget(KaiweApp(services: services));
    await tester.tap(find.byKey(const ValueKey('header:settings')));
    await tester.pumpAndSettle();

    expect(find.text('Firebase AI Logic'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings:cerebras-api-key')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('settings:openrouter-api-key')),
      findsNothing,
    );
    final control = tester.widget<SwitchListTile>(
      find.byKey(const ValueKey('settings:firebase-cloud-fallback')),
    );
    expect(control.value, isFalse);
    expect(
      services.modelRuntimeSettingsRepository.settings.cerebrasApiKey,
      'saved-test-key',
    );
  });

  testWidgets('typing an OpenRouter key autosaves and restores it', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final services = KaiweServices(
      userProfileStore: MemoryUserProfileStore(
        const KaiweUserProfile(
          firstName: 'Nene',
          lastName: 'Ade',
          role: KaiweUserRole.teacher,
        ),
      ),
      modelRuntimeSettingsStore: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          provider: ModelProvider.auto,
          allowNonLocalModels: true,
        ),
      ),
    );

    await tester.pumpWidget(KaiweApp(services: services));
    await tester.tap(find.byKey(const ValueKey('header:settings')));
    await tester.pumpAndSettle();

    expect(find.text('Not saved'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('settings:openrouter-api-key')),
      'sk-or-session-value',
    );
    await tester.pump();

    expect(
      services.modelRuntimeSettingsRepository.settings.openRouterApiKey,
      'sk-or-session-value',
    );
    expect(find.text('Saved locally'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('header:settings')));
    await tester.pumpAndSettle();

    final restoredField = tester.widget<TextField>(
      find.byKey(const ValueKey('settings:openrouter-api-key')),
    );
    expect(restoredField.controller?.text, 'sk-or-session-value');
    expect(find.text('Saved locally'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear key'));
    await tester.pump();
    expect(
      services.modelRuntimeSettingsRepository.settings.openRouterApiKey,
      isEmpty,
    );
  });

  testWidgets('Studio only shows teacher online models', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final services = KaiweServices(
      userProfileStore: MemoryUserProfileStore(
        const KaiweUserProfile(
          firstName: 'Nene',
          lastName: 'Ade',
          role: KaiweUserRole.teacher,
        ),
      ),
      modelRuntimeSettingsStore: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          allowNonLocalModels: true,
          cloudProvider: CloudModelProvider.openRouter,
          studioActiveModelId: KaiweModelIds.openRouterStudio,
        ),
      ),
    );

    await tester.pumpWidget(KaiweApp(services: services));
    await tester.tap(find.byKey(const ValueKey('header:settings')));
    await tester.pumpAndSettle();

    expect(find.text('OpenRouter · GPT-5.6 Sol'), findsOneWidget);
    expect(find.text('OpenRouter · GPT-5.6 Luna'), findsNothing);
    expect(find.text('Cerebras · Gemma 4 31B'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('settings:cloud-provider-cerebras')),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('settings:cerebras-api-key')),
      'csk-session-value',
    );
    await tester.pump();

    expect(find.text('Cerebras · Gemma 4 31B'), findsOneWidget);
    expect(find.text('OpenRouter · GPT-5.6 Sol'), findsNothing);
    final settings = services.modelRuntimeSettingsRepository.settings;
    expect(settings.cerebrasApiKey, 'csk-session-value');
    expect(settings.provider, ModelProvider.cerebras);
    expect(settings.allowNonLocalModels, isTrue);
    expect(
      settings.activeModelIdFor(KaiweModelAudience.studio),
      KaiweModelIds.cerebrasGemma4,
    );
    expect(
      settings.routeForPurpose('generate_lesson_plan'),
      InferenceRoute.cerebras,
    );
  });

  testWidgets('Playground only shows student online models', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final services = KaiweServices(
      userProfileStore: MemoryUserProfileStore(
        const KaiweUserProfile(
          firstName: 'Tomi',
          lastName: 'Ade',
          role: KaiweUserRole.pupil,
        ),
      ),
      modelRuntimeSettingsStore: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(
          allowNonLocalModels: true,
          cloudProvider: CloudModelProvider.openRouter,
          playgroundActiveModelId: KaiweModelIds.openRouterPlayground,
        ),
      ),
    );

    await tester.pumpWidget(KaiweApp(services: services));
    await tester.tap(find.byKey(const ValueKey('header:settings')));
    await tester.pumpAndSettle();

    expect(find.text('OpenRouter · GPT-5.6 Luna'), findsOneWidget);
    expect(find.text('OpenRouter · GPT-5.6 Sol'), findsNothing);
  });
}
