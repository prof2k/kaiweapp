import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaiwe/app/kaiwe_app.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/app/theme/kaiwe_colors.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile_store.dart';
import 'package:kaiwe/ai/inference/inference_client.dart';
import 'package:kaiwe/ai/inference/inference_router.dart';
import 'package:kaiwe/data/repositories/draft_editor_progress_store.dart';
import 'package:kaiwe/data/repositories/learn_package_store.dart';
import 'package:kaiwe/domain/models/course_draft.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/sample/flagship_sample_packages.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/shared/widgets/course_hero_header.dart';
import 'package:kaiwe/shared/widgets/kaiwe_grid_background.dart';
import 'package:kaiwe/studio/models/draft_source_item.dart';
import 'package:kaiwe/studio/models/studio_course.dart';
import 'package:kaiwe/studio/screens/draft_editor_screen.dart';

void main() {
  testWidgets('Kaiwe app renders onboarding', (WidgetTester tester) async {
    await tester.pumpWidget(KaiweApp());

    expect(find.text('Welcome to Kaìwé'), findsOneWidget);
    expect(find.text('What’s your name?'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('onboarding requires role selection', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(KaiweApp());

    await tester.enterText(find.widgetWithText(TextField, 'Firstname'), 'Ayo');
    await tester.enterText(find.widgetWithText(TextField, 'Lastname'), 'Bello');
    final nextButton = find.byKey(const ValueKey('onboarding-next-button'));
    await tester.ensureVisible(nextButton);
    await tester.tap(nextButton);
    await tester.pumpAndSettle();

    expect(find.text('Choose student or teacher to continue.'), findsOneWidget);
    expect(find.text('Welcome to Kaìwé'), findsOneWidget);
  });

  testWidgets('student onboarding opens playground', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(KaiweApp());

    await tester.enterText(find.widgetWithText(TextField, 'Firstname'), 'Ayo');
    await tester.enterText(find.widgetWithText(TextField, 'Lastname'), 'Bello');
    await tester.tap(find.text('Student'));
    final firstStepNextButton = find.byKey(
      const ValueKey('onboarding-next-button'),
    );
    await tester.ensureVisible(firstStepNextButton);
    await tester.tap(firstStepNextButton);
    await tester.pumpAndSettle();

    expect(find.text('Step 2'), findsOneWidget);
    expect(find.text('Choose your avatar'), findsOneWidget);
    await tester.tap(
      find.byKey(
        const ValueKey('avatar:assets/avatars/playground/animals/001-dog.svg'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Get Started'));
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(find.text('My Lessons'), findsOneWidget);
    expect(find.text('Kaiwe Playground'), findsNothing);
    expect(find.bySemanticsLabel('Import .learn'), findsOneWidget);
    expect(find.text('Import .learn'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(
      find.text('Pick a lesson pack and keep learning from where you stopped.'),
      findsNothing,
    );
    expect(find.text('In progress'), findsNothing);
  });

  testWidgets('student playground shows bundled sample courses', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final services = KaiweServices(
      userProfileStore: MemoryUserProfileStore(
        const KaiweUserProfile(
          firstName: 'Ayo',
          lastName: 'Bello',
          role: KaiweUserRole.pupil,
        ),
      ),
      samplePackages: flagshipSamplePackages,
    );

    await tester.pumpWidget(KaiweApp(services: services));

    expect(find.text('My Lessons'), findsOneWidget);
    expect(
      tester
          .widget<KaiweGridBackground>(find.byType(KaiweGridBackground))
          .color,
      KaiweColors.yellow,
    );
    expect(tester.widget<Text>(find.text('My Lessons')).style?.color, isNull);
    expect(find.text('Sample'), findsNWidgets(3));
    expect(find.text('Import a .learn course to begin.'), findsNothing);
  });

  testWidgets('saved teacher profile opens studio', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final services = KaiweServices(
      userProfileStore: MemoryUserProfileStore(
        const KaiweUserProfile(
          firstName: 'Nene',
          lastName: 'Ade',
          role: KaiweUserRole.teacher,
        ),
      ),
    );

    await tester.pumpWidget(KaiweApp(services: services));

    expect(find.text('Welcome to Kaìwé'), findsNothing);
    expect(find.text('Courses'), findsOneWidget);
    expect(find.textContaining('Nene'), findsOneWidget);
    expect(find.text('TEACHER'), findsOneWidget);
  });

  testWidgets('teacher dashboard includes bundled samples under Courses', (
    WidgetTester tester,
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
      samplePackages: flagshipSamplePackages,
    );

    await tester.pumpWidget(KaiweApp(services: services));

    expect(find.text('Courses'), findsOneWidget);
    expect(find.text('Explore Samples'), findsNothing);
    expect(
      find.text(
        'Create a course draft to begin building your own lesson pack.',
      ),
      findsNothing,
    );
    expect(find.text('Sample'), findsNWidgets(3));
    expect(find.text('Draft'), findsNothing);
  });

  testWidgets('sample courses open in studio with teacher edit controls', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final services = KaiweServices(
      userProfileStore: MemoryUserProfileStore(
        const KaiweUserProfile(
          firstName: 'Nene',
          lastName: 'Ade',
          role: KaiweUserRole.teacher,
        ),
      ),
      samplePackages: flagshipSamplePackages,
    );

    await tester.pumpWidget(KaiweApp(services: services));
    await tester.tap(
      find.text('The Living Earth: A Field Guide to Our Planet'),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('course-mode-control')), findsOneWidget);
    expect(find.byKey(const ValueKey('course:delete')), findsOneWidget);
    expect(find.text('1. Add Content'), findsOneWidget);
  });

  testWidgets('editing a sample promotes it to a personal draft', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sample = flagshipSamplePackages.first;
    final services = KaiweServices(samplePackages: [sample]);

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: services,
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(sample),
            package: sample,
            sourcePicker: () async => const [
              DraftSourceItem(
                id: 'sample-teacher-image',
                kind: DraftSourceKind.image,
                name: 'My classroom notes.jpg',
                byteCount: 2048,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    await tester.ensureVisible(find.text('Add Images'));
    await tester.tap(find.text('Add Images'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -260));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.text('Next').last);
    await tester.tap(find.text('Next').last);
    await tester.pump(const Duration(milliseconds: 500));

    expect(services.repository.userPackages, hasLength(1));
    expect(
      services.repository.userPackages.single.manifest.status,
      LearnPackageStatus.draft,
    );
    expect(services.repository.samplePackages, isEmpty);
    expect(find.text('Draft'), findsOneWidget);
  });

  testWidgets('settings and notifications routes open from studio header', (
    WidgetTester tester,
  ) async {
    const modelChannel = MethodChannel('com.kaiwe.app/apple_inference');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(modelChannel, (_) async => 'available');
    addTearDown(() => messenger.setMockMethodCallHandler(modelChannel, null));

    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final services = KaiweServices(
      userProfileStore: MemoryUserProfileStore(
        const KaiweUserProfile(
          firstName: 'Nene',
          lastName: 'Ade',
          role: KaiweUserRole.teacher,
          avatarAsset: 'assets/avatars/studio/female/017-woman.svg',
        ),
      ),
    );

    await tester.pumpWidget(KaiweApp(services: services));

    await tester.tap(find.byKey(const ValueKey('header:settings')));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Fyre'), findsOneWidget);
    expect(find.text('Allow cloud fallback'), findsOneWidget);
    expect(find.text('On-device model available'), findsOneWidget);

    Navigator.of(tester.element(find.text('Settings'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('header:notifications')));
    await tester.pumpAndSettle();

    expect(find.text('Notifications'), findsOneWidget);
  });

  testWidgets('reset profile returns to onboarding', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final services = KaiweServices(
      userProfileStore: MemoryUserProfileStore(
        const KaiweUserProfile(
          firstName: 'Ayo',
          lastName: 'Bello',
          role: KaiweUserRole.pupil,
        ),
      ),
    );

    await tester.pumpWidget(KaiweApp(services: services));

    expect(find.text('My Lessons'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.person_remove_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome to Kaìwé'), findsOneWidget);
    expect(services.userProfileRepository.profile, isNull);
  });

  testWidgets('draft editor starts at Add Content and reviews typed notes', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Add your existing lesson notes.'), findsOneWidget);
    expect(find.text('No source content added yet.'), findsOneWidget);
    expect(find.text('Review notes'), findsNothing);

    await tester.tap(find.text('Add Text'));
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(
      find.byType(TextField).last,
      'Fractions are equal parts of a whole.',
    );
    await tester.tap(find.text('Add Text').last);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Typed notes'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -260));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Next').last);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Review notes'), findsOneWidget);
    expect(find.textContaining('Fractions are equal parts'), findsOneWidget);

    expect(find.text('Generate Lesson Plan'), findsOneWidget);
  });

  testWidgets('draft editor progress nav labels and locks future steps', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('1. Add Content'), findsOneWidget);
    expect(find.text('2. Review Notes'), findsOneWidget);
    expect(find.text('3. Objectives'), findsOneWidget);
    expect(find.text('4. Modules'), findsOneWidget);

    await tester.tap(find.text('3. Objectives'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Add your existing lesson notes.'), findsOneWidget);
    expect(find.text('Review notes'), findsNothing);
  });

  testWidgets('draft editor next scroll lands below collapsed header', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Next').last);
    await tester.pumpAndSettle();

    final targetTop = tester.getTopLeft(find.text('Review notes')).dy;
    expect(targetTop, greaterThan(CourseHeroHeader.collapsedHeroHeight + 24));
  });

  testWidgets('draft editor nav scroll lands below collapsed header', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Next').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('hero-tab:step-1')));
    await tester.pumpAndSettle();

    final targetTop = tester.getTopLeft(find.text('Add Content').last).dy;
    expect(targetTop, greaterThan(CourseHeroHeader.collapsedHeroHeight + 24));
  });

  testWidgets('draft editor stores progress and restores last active step', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();
    final progressStore = MemoryDraftEditorProgressStore();
    final services = KaiweServices(draftEditorProgressStore: progressStore);

    Widget editor() {
      return MaterialApp(
        home: KaiweScope(
          services: services,
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      );
    }

    await tester.pumpWidget(editor());
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Next').last);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Review notes'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('hero-tab-complete:step-1')),
      findsOneWidget,
    );

    await tester.pumpWidget(editor());
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Review notes'), findsOneWidget);
  });

  testWidgets('legacy completed review restores its missing lesson plan', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sourcePackage = buildSampleFractionsPackage();
    final package = sourcePackage.copyWith(
      course: sourcePackage.course.copyWith(lessons: const []),
    );
    final progressStore = MemoryDraftEditorProgressStore({
      package.manifest.packageId: DraftEditorProgress(
        packageId: package.manifest.packageId,
        currentStep: 2,
        maxUnlockedStep: 4,
        completedSteps: const {1, 2, 3},
      ),
    });
    final inferenceClient = _LessonPlanStreamingInferenceClient();
    final services = KaiweServices(
      draftEditorProgressStore: progressStore,
      inferenceRouter: InferenceRouter(clients: [inferenceClient]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: services,
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Restore Lesson Plan'), findsOneWidget);
    await tester.tap(find.text('Restore Lesson Plan'));
    await tester.runAsync(() async {
      await inferenceClient.completed;
      for (var attempt = 0; attempt < 100; attempt++) {
        if (progressStore
            .loadProgress(package.manifest.packageId)
            .lessonPlanJson
            .isNotEmpty) {
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Proceed'), findsOneWidget);
    expect(
      progressStore
          .loadProgress(package.manifest.packageId)
          .lessonPlanJson['subModules'],
      ['Wholes and Parts', 'Halves'],
    );
  });

  testWidgets('restored module plan bounds live parallel generation', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sourcePackage = buildSampleFractionsPackage();
    final package = sourcePackage.copyWith(
      course: sourcePackage.course.copyWith(lessons: const []),
    );
    const titles = [
      'Wholes and Parts',
      'Halves',
      'Quarters',
      'Thirds',
      'Comparing Fractions',
    ];
    final client = _ParallelStreamingInferenceClient(titles);
    addTearDown(client.release);
    final progressStore = MemoryDraftEditorProgressStore({
      package.manifest.packageId: _moduleProgress(
        package.manifest.packageId,
        titles,
      ),
    });
    final services = KaiweServices(
      draftEditorProgressStore: progressStore,
      inferenceRouter: InferenceRouter(clients: [client]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: services,
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));

    expect(client.maxConcurrentRequests, 3);
    expect(find.text('Drafting 5 modules, up to 3 at a time'), findsOneWidget);
    for (var index = 0; index < titles.length; index++) {
      expect(
        find.byKey(ValueKey('module-generation-card:$index')),
        findsOneWidget,
      );
    }
    expect(find.text('Writing lesson'), findsNWidgets(3));
    expect(find.text('Queued'), findsNWidgets(2));

    client.release();
    await _pumpUntil(tester, () => client.initialBatchCompleted);
    expect(client.initialBatchCompleted, isTrue);
    await _pumpAsyncFrames(tester, 2);

    expect(find.byKey(const ValueKey('module-build-overview')), findsNothing);
    expect(find.text('Wholes and Parts'), findsWidgets);
    expect(find.text('Halves'), findsWidgets);
    expect(find.text('Quarters'), findsWidgets);
    expect(find.text('Thirds'), findsWidgets);
    expect(find.text('Comparing Fractions'), findsWidgets);
  });

  testWidgets(
    'restart preserves later modules and retries only the failed module',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final sourcePackage = buildSampleFractionsPackage();
      final package = sourcePackage.copyWith(
        course: sourcePackage.course.copyWith(lessons: const []),
      );
      const titles = ['Wholes and Parts', 'Halves', 'Quarters', 'Thirds'];
      final client = _ParallelStreamingInferenceClient(
        titles,
        failFirstFor: const {'Halves'},
      );
      addTearDown(client.release);
      final packageStore = MemoryLearnPackageStore();
      final progressStore = MemoryDraftEditorProgressStore({
        package.manifest.packageId: _moduleProgress(
          package.manifest.packageId,
          titles,
        ),
      });
      final services = KaiweServices(
        learnPackageStore: packageStore,
        draftEditorProgressStore: progressStore,
        inferenceRouter: InferenceRouter(clients: [client]),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: KaiweScope(
            services: services,
            child: DraftEditorScreen(
              course: StudioCourse.fromLearnPackage(package),
              package: package,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 180));
      client.release();
      await _pumpUntil(tester, () => client.initialBatchCompleted);
      expect(client.initialBatchCompleted, isTrue);
      await _pumpUntil(tester, () {
        final packages = services.repository.packages;
        return packages.length == 1 &&
            packages.single.course.lessons.length == 3;
      });

      final retryButton = find.byKey(
        const ValueKey('module-generation-retry:1'),
      );
      expect(retryButton, findsOneWidget);
      expect(client.attemptsByTitle, {
        'Wholes and Parts': 1,
        'Halves': 1,
        'Quarters': 1,
        'Thirds': 1,
      });
      expect(
        services.repository.packages.single.course.lessons.map(
          (lesson) => lesson.title,
        ),
        ['Wholes and Parts', 'Quarters', 'Thirds'],
      );
      expect(
        progressStore
            .loadProgress(package.manifest.packageId)
            .generatedLessonsBySubmoduleId
            .keys,
        ['submodule-1', 'submodule-3', 'submodule-4'],
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final restartClient = _ParallelStreamingInferenceClient(titles);
      addTearDown(restartClient.release);
      final restartedServices = KaiweServices(
        learnPackageStore: packageStore,
        draftEditorProgressStore: progressStore,
        inferenceRouter: InferenceRouter(clients: [restartClient]),
      );
      final restartedPackage = restartedServices.repository.packages.single;

      await tester.pumpWidget(
        MaterialApp(
          home: KaiweScope(
            services: restartedServices,
            child: DraftEditorScreen(
              course: StudioCourse.fromLearnPackage(restartedPackage),
              package: restartedPackage,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 180));

      expect(restartClient.attemptsByTitle, {'Halves': 1});
      expect(find.text('Quarters'), findsWidgets);
      expect(find.text('Thirds'), findsWidgets);

      restartClient.release();
      await tester.runAsync(() => restartClient.waitForAttempts('Halves', 1));
      await _pumpAsyncFrames(tester, 4);

      expect(restartClient.attemptsByTitle, {'Halves': 1});
      expect(
        restartedServices.repository.packages.single.course.lessons.map(
          (lesson) => lesson.title,
        ),
        titles,
      );
    },
  );

  testWidgets('course hero nav clicks hide top chrome', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
            initialEditMode: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byKey(const ValueKey('hero-tab:modules')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final headerOpacity = tester.widget<Opacity>(
      find.byKey(const ValueKey('course-hero-top-chrome-opacity')),
    );
    expect(headerOpacity.opacity, 0);
  });

  testWidgets('draft preview handles empty course modules', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sample = buildSampleFractionsPackage();
    final package = sample.copyWith(
      course: sample.course.copyWith(lessons: const []),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
            initialEditMode: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(tester.takeException(), isNull);
    expect(find.text('No modules yet'), findsOneWidget);
  });

  testWidgets('draft editor completion bar uses fixed steps plus modules', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    final segmentFinder = find.byWidgetPredicate((widget) {
      final key = widget.key;
      return key is ValueKey<String> &&
          key.value.startsWith('completion-segment:');
    });
    expect(segmentFinder, findsNWidgets(5 + package.course.lessons.length));
  });

  testWidgets('collapsed draft hero places completion beside title', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();
    final course = StudioCourse.fromLearnPackage(package);
    const progress = DraftEditorProgress(
      packageId: 'test-package',
      completedSteps: {1, 2, 3},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: Scaffold(
            body: CourseHeroHeader(
              course: StudioCourse(
                subject: course.subject,
                title: 'Tenses',
                grade: course.grade,
                curriculum: course.curriculum,
                icon: course.icon,
                color: course.color,
                status: course.status,
              ),
              onBack: () {},
              tabs: const [CourseHeroTabData(id: 'modules', label: 'Modules')],
              activeTab: 'modules',
              draft: true,
              editProgress: progress,
              moduleCount: package.course.lessons.length,
              onToggleMode: (_) {},
              onTabSelected: (_) {},
              collapseProgress: 1,
              height: CourseHeroHeader.collapsedHeroHeight,
              showTopChrome: false,
              topChromeProgress: 0,
              topChromeLayoutProgress: 0,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    final titleRect = tester.getRect(find.text('TENSES'));
    final firstSegmentRect = tester.getRect(
      find.byKey(const ValueKey('completion-segment:0')).last,
    );

    expect(firstSegmentRect.left - titleRect.right, lessThan(56));
    expect(
      (firstSegmentRect.center.dy - titleRect.center.dy).abs(),
      lessThan(16),
    );
  });

  testWidgets('long draft title keeps hero title above progress nav', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const longTitle =
        'A Very Long Direct and Indirect Speech Course Title for JSS Three English Teachers';
    final package = buildSampleFractionsPackage().copyWith(
      course: buildSampleFractionsPackage().course.copyWith(title: longTitle),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    final titleRect = tester.getRect(find.text(longTitle).first);
    final navRect = tester.getRect(find.text('1. Add Content'));

    expect(titleRect.bottom, lessThan(navRect.top));
  });

  testWidgets('draft editor image picker lists selected images', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
            sourcePicker: () async => const [
              DraftSourceItem(
                id: 'test-image',
                kind: DraftSourceKind.image,
                name: 'Curriculum.jpg',
                byteCount: 2048,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    await tester.ensureVisible(find.text('Add Images'));
    expect(find.text('Record Audio'), findsNothing);
    await tester.tap(find.text('Add Images'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Curriculum.jpg'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -260));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.text('Next').last);
    await tester.tap(find.text('Next').last);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.textContaining('Gemini vision understanding'), findsOneWidget);
  });

  testWidgets('draft editor picture button adds image preview carousel', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
            imagePicker: () async => [
              DraftSourceItem(
                id: 'image-1',
                kind: DraftSourceKind.image,
                name: 'board.png',
                byteCount: 68,
                bytes: Uint8List.fromList(const [
                  0x89,
                  0x50,
                  0x4E,
                  0x47,
                  0x0D,
                  0x0A,
                  0x1A,
                  0x0A,
                  0x00,
                  0x00,
                  0x00,
                  0x0D,
                  0x49,
                  0x48,
                  0x44,
                  0x52,
                  0x00,
                  0x00,
                  0x00,
                  0x01,
                  0x00,
                  0x00,
                  0x00,
                  0x01,
                  0x08,
                  0x04,
                  0x00,
                  0x00,
                  0x00,
                  0xB5,
                  0x1C,
                  0x0C,
                  0x02,
                  0x00,
                  0x00,
                  0x00,
                  0x0B,
                  0x49,
                  0x44,
                  0x41,
                  0x54,
                  0x78,
                  0xDA,
                  0x63,
                  0xFC,
                  0xFF,
                  0x1F,
                  0x00,
                  0x03,
                  0x03,
                  0x02,
                  0x00,
                  0xEF,
                  0xA3,
                  0x1F,
                  0xF1,
                  0x00,
                  0x00,
                  0x00,
                  0x00,
                  0x49,
                  0x45,
                  0x4E,
                  0x44,
                  0xAE,
                  0x42,
                  0x60,
                  0x82,
                ]),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    await tester.ensureVisible(find.text('Add Images'));
    await tester.tap(find.text('Add Images'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('board.png'), findsOneWidget);
    expect(find.text('Image source'), findsOneWidget);
    expect(find.text('Image preview is unavailable.'), findsNothing);
  });

  testWidgets('draft editor audio picker persists an audio source', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();
    final services = KaiweServices(
      learnPackageStore: MemoryLearnPackageStore([package]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: services,
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
            audioPicker: () async => [
              DraftSourceItem(
                id: 'audio-1',
                kind: DraftSourceKind.audio,
                name: 'lesson-notes.wav',
                byteCount: 4,
                bytes: Uint8List.fromList(const [1, 2, 3, 4]),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    await tester.ensureVisible(find.text('Add Audio'));
    await tester.tap(find.text('Add Audio'));
    await tester.pumpAndSettle();

    expect(find.text('lesson-notes.wav'), findsOneWidget);
    final saved = services.repository.currentPackage;
    final audioSource = saved.course.sourceMaterials.firstWhere(
      (source) => source.name == 'lesson-notes.wav',
    );
    expect(audioSource.kind, SourceMaterialKind.audio);
    final path = audioSource.assetPath;
    expect(path, isNotNull);
    expect(saved.assetBytes[path], [1, 2, 3, 4]);
    expect(
      saved.manifest.assets.firstWhere((asset) => asset.path == path).mediaType,
      'audio/wav',
    );
  });

  testWidgets('course delete modal cancels and confirms deletion', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();
    final services = KaiweServices();
    await services.repository.savePackage(package);

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: services,
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
            initialEditMode: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byKey(const ValueKey('course:delete')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Delete this course?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(services.repository.packages, hasLength(1));

    await tester.tap(find.byKey(const ValueKey('course:delete')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Delete'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(services.repository.packages, isEmpty);
    expect(find.text('Delete this course?'), findsNothing);
  });

  testWidgets('course delete button appears in edit mode and hides on scroll', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();
    final course = StudioCourse.fromLearnPackage(package);
    const tabs = [CourseHeroTabData(id: 'overview', label: 'Overview')];

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: Scaffold(
            body: CourseHeroHeader(
              course: course,
              onBack: () {},
              tabs: tabs,
              activeTab: 'overview',
              editMode: true,
              onToggleMode: (_) {},
              onTabSelected: (_) {},
              onDelete: () {},
              showTopChrome: false,
              topChromeProgress: 0,
              topChromeLayoutProgress: 0,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    final deleteButton = find.byKey(const ValueKey('course:delete'));
    expect(deleteButton, findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: Scaffold(
            body: CourseHeroHeader(
              course: course,
              onBack: () {},
              tabs: tabs,
              activeTab: 'overview',
              editMode: true,
              onToggleMode: (_) {},
              onTabSelected: (_) {},
              onDelete: () {},
              collapseProgress: 1,
              height: CourseHeroHeader.collapsedHeroHeight,
              showTopChrome: false,
              topChromeProgress: 0,
              topChromeLayoutProgress: 0,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(deleteButton, findsNothing);
  });
}

class _ParallelStreamingInferenceClient implements InferenceClient {
  _ParallelStreamingInferenceClient(
    this.titles, {
    this.failFirstFor = const {},
  });

  final List<String> titles;
  final Set<String> failFirstFor;
  final Completer<void> _release = Completer<void>();
  int _requestIndex = 0;
  int _completedRequestCount = 0;
  int activeRequests = 0;
  int maxConcurrentRequests = 0;
  final Map<String, int> attemptsByTitle = {};

  bool get initialBatchCompleted => _completedRequestCount >= titles.length;

  void release() {
    if (!_release.isCompleted) _release.complete();
  }

  Future<void> waitForAttempts(String title, int count) async {
    for (var attempt = 0; attempt < 100; attempt++) {
      if ((attemptsByTitle[title] ?? 0) >= count && activeRequests == 0) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    throw StateError('Timed out waiting for $count attempts for $title.');
  }

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) {
    throw StateError('This test only expects streaming inference.');
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    final fallbackIndex = _requestIndex < titles.length
        ? _requestIndex
        : titles.length - 1;
    _requestIndex++;
    var title = titles[fallbackIndex];
    final targetSubmodule = request.prompt
        .split('Target submodule JSON:')
        .last
        .split('Available Kaiwe primitives:')
        .first;
    for (final candidate in titles) {
      if (targetSubmodule.contains(candidate)) {
        title = candidate;
        break;
      }
    }
    final number = titles.indexOf(title) + 1;
    final attempt = (attemptsByTitle[title] ?? 0) + 1;
    attemptsByTitle[title] = attempt;
    activeRequests++;
    if (activeRequests > maxConcurrentRequests) {
      maxConcurrentRequests = activeRequests;
    }
    final partial =
        '{"id":"submodule-$number","title":"$title","content":[{"id":"submodule-$number-intro","type":"markdown","content":"## First idea\\n\\nLive draft for $title';
    try {
      yield InferenceStreamChunk(
        route: route,
        textDelta: partial,
        accumulatedText: partial,
      );
      await _release.future;
      if (failFirstFor.contains(title) && attempt == 1) {
        throw StateError('Planned generation failure for $title.');
      }
      final completeText = '$partial."}]}';
      yield InferenceStreamChunk(
        route: route,
        textDelta: '."}]}',
        accumulatedText: completeText,
        structured: {
          'id': 'submodule-$number',
          'title': title,
          'content': [
            {
              'id': 'submodule-$number-intro',
              'type': 'markdown',
              'content':
                  '## First idea\n\nLive draft for $title is ready to review.',
              'config': null,
            },
          ],
        },
        done: true,
      );
    } finally {
      activeRequests--;
      _completedRequestCount++;
    }
  }
}

DraftEditorProgress _moduleProgress(String packageId, List<String> titles) {
  return DraftEditorProgress(
    packageId: packageId,
    currentStep: 4,
    maxUnlockedStep: 4,
    completedSteps: const {1, 2, 3},
    lessonPlanJson: {
      'title': 'Fractions',
      'subject': 'Mathematics',
      'grade': 'Primary 1',
      'curriculum': 'UBE Basic Education',
      'language': 'English',
      'lessonPlan':
          '## Fractions Around Us\n\nFractions describe equal parts of a whole.',
      'objectives': [
        'Identify equal parts of a whole.',
        'Compare halves and quarters.',
      ],
      'goals': ['Use familiar sharing examples.'],
      'subModules': titles,
    },
  );
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var frame = 0; frame < 50; frame++) {
    if (condition()) return;
    await _pumpAsyncFrames(tester, 1);
  }
}

Future<void> _pumpAsyncFrames(WidgetTester tester, int count) async {
  for (var frame = 0; frame < count; frame++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _LessonPlanStreamingInferenceClient implements InferenceClient {
  final Completer<void> _completed = Completer<void>();

  Future<void> get completed => _completed.future;

  @override
  InferenceRoute get route => InferenceRoute.firebaseAI;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<InferenceResponse> complete(InferenceRequest request) {
    throw StateError('This test only expects streaming inference.');
  }

  @override
  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    const structured = <String, Object?>{
      'lessonPlan':
          '## Fractions Around Us\n\nFractions describe equal parts of a whole.',
      'objectives': [
        'Identify equal parts of a whole.',
        'Compare halves and quarters.',
      ],
      'goals': ['Use familiar sharing examples.'],
      'subModules': ['Wholes and Parts', 'Halves'],
    };
    yield InferenceStreamChunk(
      route: route,
      textDelta: '{}',
      accumulatedText: '{}',
      structured: structured,
      done: true,
    );
    if (!_completed.isCompleted) _completed.complete();
  }
}
