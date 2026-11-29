import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/shared/course_text_normalizer.dart';

void main() {
  test('normalizes standalone LaTeX commands in course prose', () {
    expect(
      normalizeCourseText(
        r'will $\rightarrow$ would; am \rightarrow was; $\to$ $\leftarrow$ '
        r'$\times$ $\div$ $\le$/$\ge$ $\ne$',
      ),
      'will → would; am → was; → ← × ÷ ≤/≥ ≠',
    );
  });

  test('unwraps ordinary words without changing Markdown', () {
    expect(
      normalizeCourseText(
        r'**$Direct Speech$** to *$ indirect speech $*: $été$.',
      ),
      '**Direct Speech** to *indirect speech*: été.',
    );
  });

  test('preserves math with explicit delimiters and keeps currency intact', () {
    expect(
      normalizeCourseText(
        r'$5 or $10. $x$ $x \times y$ $$x \le y$$ \(x \ge y\) '
        r'$\frac{1}{4}$ \text{label} \leftarrowtail.',
      ),
      r'$5 or $10. \(x\) \(x \times y\) \[x \le y\] \(x \ge y\) '
      r'\(\frac{1}{4}\) \text{label} \leftarrowtail.',
    );
  });

  test('keeps math and currency alongside normalized prose', () {
    expect(
      normalizeCourseText(r'$5 for a $notebook$. Then $x \to y$.'),
      r'$5 for a notebook. Then \(x \to y\).',
    );
  });
}
