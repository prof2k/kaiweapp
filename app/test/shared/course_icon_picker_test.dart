import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/shared/course_icons/course_icon_picker.dart';

void main() {
  testWidgets('course icon picker filters and selects an icon', (tester) async {
    String? selectedId;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                showDialog<void>(
                  context: context,
                  builder: (_) => CourseIconPicker(
                    selectedIconId: 'math_calculator',
                    onSelected: (icon) => selectedId = icon.id,
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Choose course icon'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'programming');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('course-icon:ict_programming')));
    await tester.pumpAndSettle();

    expect(selectedId, 'ict_programming');
    expect(find.text('Choose course icon'), findsNothing);
  });
}
