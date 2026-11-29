import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/data/repositories/course_revision_repository.dart';
import 'package:kaiwe/data/repositories/course_revision_store.dart';
import 'package:kaiwe/data/repositories/learn_package_store.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/domain/services/learn_document.dart';
import 'package:kaiwe/studio/models/studio_course.dart';
import 'package:kaiwe/studio/screens/draft_editor_screen.dart';

void main() {
  testWidgets('teacher inspects and confirms a rollback that creates history', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final original = LearnDocument.fromPackage(
      buildSampleFractionsPackage(),
    ).toLearnPackage();
    final current = LearnDocument.fromPackage(
      original.copyWith(
        course: original.course.copyWith(title: 'Equivalent Fractions'),
      ),
    ).toLearnPackage();
    final revisionStore = MemoryCourseRevisionStore();
    await CourseRevisionRepository(
      store: revisionStore,
      clock: () => DateTime.utc(2026, 7, 13, 15, 45),
    ).recordMutation(previous: original, next: current);
    final services = KaiweServices(
      learnPackageStore: MemoryLearnPackageStore([current]),
      courseRevisionStore: revisionStore,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: services,
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(current),
            package: current,
            initialEditMode: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    final historyButton = find.byKey(const ValueKey('course-revision-history'));
    await tester.ensureVisible(historyButton);
    await tester.tap(historyButton);
    await tester.pumpAndSettle();

    expect(find.text('Revision history'), findsOneWidget);
    expect(find.text('CURRENT'), findsOneWidget);
    expect(find.textContaining('Jul 13, 2026 at'), findsWidgets);

    await tester.scrollUntilVisible(
      find.text('Initial saved version'),
      180,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Initial saved version'), findsOneWidget);

    await tester.tap(find.byTooltip('Restore this version'));
    await tester.pumpAndSettle();
    expect(find.text('Restore this course version?'), findsOneWidget);
    expect(
      find.textContaining('Your current course stays in revision history'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('confirm-revision-restore')));
    await tester.pumpAndSettle();

    expect(services.repository.currentPackage.course.title, 'Fractions');
    final history = services.courseRevisionRepository.historyFor(
      packageId: original.manifest.packageId,
      courseId: original.course.id,
    );
    expect(history, hasLength(3));
    expect(history.first.summary, startsWith('Restored version from'));
    expect(find.text('Previous course version restored.'), findsOneWidget);
  });

  testWidgets('sample course does not expose revision rollback', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final base = buildSampleFractionsPackage();
    final sample = base.copyWith(
      manifest: base.manifest.copyWith(status: LearnPackageStatus.sample),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(sample),
            package: sample,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('course-revision-history')), findsNothing);
  });
}
