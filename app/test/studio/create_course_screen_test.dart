import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/kaiwe_app.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile_store.dart';

void main() {
  testWidgets('create course subject list follows selected class level', (
    tester,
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
    );
    await tester.pumpWidget(KaiweApp(services: services));

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    expect(find.text('Course title'), findsOneWidget);
    expect(find.text('English Studies'), findsOneWidget);

    await tester.tap(find.text('Primary 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SS 1').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('English Language'));
    await tester.pumpAndSettle();
    expect(find.text('Choose subject'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'Accounting');
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('subject:Financial Accounting')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Financial Accounting'), findsOneWidget);
  });
}
