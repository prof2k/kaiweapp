import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/kaiwe_app.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/app/model_runtime/model_runtime_settings.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile_store.dart';
import 'package:kaiwe/data/repositories/draft_editor_progress_store.dart';
import 'package:kaiwe/data/repositories/learn_package_store.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('cloud fallback defaults on and honors a saved opt-out', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final store = await SharedPreferencesModelRuntimeSettingsStore.load(
      preferences,
    );
    expect(store.loadSettings().allowFirebaseCloudInference, isTrue);
    await store.saveSettings(
      const ModelRuntimeSettings(allowFirebaseCloudInference: false),
    );
    final reloaded = await SharedPreferencesModelRuntimeSettingsStore.load(
      preferences,
    );
    expect(reloaded.loadSettings().allowFirebaseCloudInference, isFalse);
  });

  testWidgets('settings discloses inference boundaries and confirms deletion', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final source = buildSampleFractionsPackage();
    final userPackage = source.copyWith(
      manifest: source.manifest.copyWith(
        packageId: 'private-course',
        status: LearnPackageStatus.draft,
      ),
      course: source.course.copyWith(id: 'private-course'),
    );
    final services = KaiweServices(
      userProfileStore: MemoryUserProfileStore(
        const KaiweUserProfile(
          firstName: 'Nene',
          lastName: 'Ade',
          role: KaiweUserRole.teacher,
        ),
      ),
      learnPackageStore: MemoryLearnPackageStore([userPackage]),
      draftEditorProgressStore: MemoryDraftEditorProgressStore({
        userPackage.manifest.packageId: DraftEditorProgress(
          packageId: userPackage.manifest.packageId,
          currentStep: 2,
          maxUnlockedStep: 2,
          completedSteps: const {1},
        ),
      }),
      modelRuntimeSettingsStore: MemoryModelRuntimeSettingsStore(
        const ModelRuntimeSettings(allowFirebaseCloudInference: true),
      ),
    );

    await tester.pumpWidget(KaiweApp(services: services));
    await tester.tap(find.byKey(const ValueKey('header:settings')));
    await tester.pumpAndSettle();

    expect(find.text('Allow cloud fallback'), findsOneWidget);
    expect(
      find.textContaining('Firebase receives the text and attachments'),
      findsOneWidget,
    );
    final cloudSwitch = find.byKey(const ValueKey('settings:allow-cloud'));
    expect(tester.widget<SwitchListTile>(cloudSwitch).value, isTrue);
    await tester.tap(cloudSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(cloudSwitch).value, isFalse);
    await tester.tap(cloudSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(cloudSwitch).value, isTrue);

    final deleteControl = find.byKey(
      const ValueKey('settings:delete-local-data'),
    );
    final settingsScrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    settingsScrollable.position.jumpTo(
      settingsScrollable.position.maxScrollExtent,
    );
    await tester.pumpAndSettle();
    await tester.tap(deleteControl);
    await tester.pumpAndSettle();

    expect(find.text('Delete local app data?'), findsOneWidget);
    expect(
      find.textContaining('Exported .learn or PDF files are not deleted'),
      findsOneWidget,
    );
    expect(
      find.textContaining('cannot delete text or media already sent'),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(services.repository.userPackages, hasLength(1));

    await tester.tap(deleteControl);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('settings:confirm-delete-local-data')),
    );
    await tester.pumpAndSettle();

    expect(services.repository.userPackages, isEmpty);
    expect(
      services.draftEditorProgressStore
          .loadProgress(userPackage.manifest.packageId)
          .currentStep,
      1,
    );
    expect(
      services
          .modelRuntimeSettingsRepository
          .settings
          .allowFirebaseCloudInference,
      isTrue,
    );
    expect(services.userProfileRepository.profile?.displayName, 'Nene Ade');
    expect(find.textContaining('Local app data deleted.'), findsOneWidget);
  });
}
