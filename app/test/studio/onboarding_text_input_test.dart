import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/studio/screens/onboarding_screen.dart';

void main() {
  testWidgets('onboarding first name accepts sequential typing', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      KaiweScope(
        services: KaiweServices(),
        child: const MaterialApp(home: OnboardingScreen()),
      ),
    );

    final firstNameField = find.widgetWithText(TextField, 'Firstname');
    await tester.tap(firstNameField);
    await tester.pump();

    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'E',
        selection: TextSelection.collapsed(offset: 1),
      ),
    );
    await tester.pump();

    expect(find.widgetWithText(TextField, 'E'), findsOneWidget);

    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'El',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    await tester.pump();

    expect(find.widgetWithText(TextField, 'El'), findsOneWidget);
  });
}
