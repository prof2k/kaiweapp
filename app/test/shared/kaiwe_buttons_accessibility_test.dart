import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/shared/widgets/kaiwe_buttons.dart';

void main() {
  testWidgets('shared back button exposes its role, name, and tooltip', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var activationCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: KaiweRoundIconButton(
            onTap: () => activationCount += 1,
            icon: Icons.arrow_back,
          ),
        ),
      ),
    );

    final backButton = find.bySemanticsLabel('Back');
    expect(backButton, findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(
      tester.getSemantics(backButton),
      isSemantics(
        label: 'Back',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final flags = tester
        .getSemantics(backButton)
        .getSemanticsData()
        .flagsCollection;
    expect(flags.isFocused, ui.Tristate.isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(activationCount, 1);
    semantics.dispose();
  });
}
