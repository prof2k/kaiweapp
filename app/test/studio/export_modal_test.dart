import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/data/repositories/draft_editor_progress_store.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/studio/models/studio_course.dart';
import 'package:kaiwe/studio/screens/draft_editor_screen.dart';

void main() {
  testWidgets('final export button opens the white download dialog', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final package = buildSampleFractionsPackage();
    final progress = DraftEditorProgress(
      packageId: package.manifest.packageId,
      currentStep: 6,
      maxUnlockedStep: 6,
      completedSteps: const {1, 2, 3, 4, 5},
      completedModuleCount: package.course.lessons.length,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: KaiweScope(
          services: KaiweServices(
            draftEditorProgressStore: MemoryDraftEditorProgressStore({
              package.manifest.packageId: progress,
            }),
          ),
          child: DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    await tester.drag(find.byType(Scrollable).last, const Offset(0, -1400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Dialog>(find.byType(Dialog)).backgroundColor,
      Colors.white,
    );
    expect(find.text('Cancel'), findsNothing);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.text('Export course'), findsOneWidget);
    expect(find.text('Download .learn'), findsOneWidget);
    expect(find.text('Print / Export PDF'), findsNothing);
  });
}
