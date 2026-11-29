import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:kaiwe/shared/widgets/kaiwe_math_text.dart';

void main() {
  testWidgets('renders inline LaTeX with the math-aware renderer', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: KaiweMathText(
            r'The fraction is $\frac{1}{4}$.',
            style: TextStyle(fontSize: 15),
          ),
        ),
      ),
    );

    final markdown = tester.widget<GptMarkdown>(find.byType(GptMarkdown));
    expect(markdown.useDollarSignsForLatex, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps ordinary text on Flutter native text rendering', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: KaiweMathText(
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

  test('does not treat a currency amount as LaTeX', () {
    expect(KaiweMathText.containsLatex(r'The material costs $1.'), isFalse);
    expect(KaiweMathText.containsLatex(r'The ratio is $\frac{3}{5}$.'), isTrue);
  });
}
