import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/studio/models/studio_course.dart';
import 'package:kaiwe/studio/screens/draft_editor_screen.dart';

void main() {
  testWidgets('published overview reuses the rendered document preview', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const overview = r'''## Topic Overview

Fractions describe equal parts such as $\frac{1}{2}$.

- **Numerator** $\rightarrow$ top number.
- Identify the numerator.
- Identify the denominator.

1. Identify a whole.
1. Identify a part.''';
    final sourcePackage = buildSampleFractionsPackage();
    final package = sourcePackage.copyWith(
      course: sourcePackage.course.copyWith(overview: overview),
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
    await tester.pump();

    final renderedBlocks = tester.widgetList<GptMarkdown>(
      find.byType(GptMarkdown),
    );
    expect(
      renderedBlocks.map((widget) => widget.data),
      contains(contains(r'\(\frac{1}{2}\)')),
    );
    expect(
      renderedBlocks.map((widget) => widget.data),
      contains('1. Identify a whole.\n2. Identify a part.'),
    );
    expect(find.text('Topic Overview'), findsOneWidget);
    expect(find.text('Numerator → top number.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
