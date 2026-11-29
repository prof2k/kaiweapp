import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:kaiwe/shared/widgets/kaiwe_course_text.dart';

void main() {
  testWidgets('renders inline LaTeX with the math-aware renderer', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: KaiweCourseText(
            r'The fraction is $\frac{1}{4}$.',
            style: TextStyle(fontSize: 15),
          ),
        ),
      ),
    );

    final markdown = tester.widget<GptMarkdown>(find.byType(GptMarkdown));
    expect(markdown.data, r'The fraction is \(\frac{1}{4}\).');
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps ordinary text on Flutter native text rendering', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: KaiweCourseText(
            'A fraction describes equal parts of a whole.',
            style: TextStyle(fontSize: 15),
          ),
        ),
      ),
    );

    expect(find.byType(GptMarkdown), findsNothing);
    expect(
      find.text('A fraction describes equal parts of a whole.'),
      findsOneWidget,
    );
  });

  testWidgets('preserves currency when rendering Markdown', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: KaiweCourseText(r'**Cost:** $5 or $10.')),
      ),
    );

    final markdown = tester.widget<GptMarkdown>(find.byType(GptMarkdown));
    expect(markdown.useDollarSignsForLatex, isFalse);
    final price = tester.widget<Text>(find.text(r'Cost: $5 or $10.'));
    final spans = price.textSpan! as TextSpan;
    expect(spans.children!.first.style!.fontWeight, FontWeight.bold);
  });
}
