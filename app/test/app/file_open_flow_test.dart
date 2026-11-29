import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/kaiwe_app.dart';
import 'package:kaiwe/app/kaiwe_services.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile.dart';
import 'package:kaiwe/app/user/kaiwe_user_profile_store.dart';
import 'package:kaiwe/data/repositories/learn_package_store.dart';
import 'package:kaiwe/domain/models/learn_package.dart';
import 'package:kaiwe/domain/sample/sample_fractions_package.dart';
import 'package:kaiwe/domain/services/learn_bundle_codec.dart';
import 'package:kaiwe/playground/screens/playground_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.kaiwe.app/file_open');
  late Directory directory;
  late File learnFile;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('kaiwe-file-open-');
    learnFile = File('${directory.path}/Fractions.learn');
    await learnFile.writeAsBytes(
      const LearnBundleCodec().encode(buildSampleFractionsPackage()),
      flush: true,
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await directory.delete(recursive: true);
  });

  testWidgets('cold-start pending .learn opens directly for a student', (
    tester,
  ) async {
    final services = _studentServices();
    final acknowledgements = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getPendingFile') {
            return _delivery('cold-start', learnFile.path);
          }
          if (call.method == 'acknowledgeFileOpen') {
            acknowledgements.add(call.arguments! as String);
            return true;
          }
          return null;
        });

    await tester.pumpWidget(KaiweApp(services: services));
    await _waitForImport(tester, services);

    expect(find.byType(StudentCourseScreen), findsOneWidget);
    expect(services.repository.packages, hasLength(1));
    expect(
      services.repository.packages.single.manifest.packageId,
      'fractions-primary-3',
    );
    expect(acknowledgements, ['cold-start']);
  });

  testWidgets('warm delivery is acknowledged before engine recreation', (
    tester,
  ) async {
    final store = _RecordingLearnPackageStore();
    final services = _studentServices(store: store);
    Map<String, Object?>? pendingDelivery;
    final acknowledgements = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getPendingFile') return pendingDelivery;
          if (call.method == 'acknowledgeFileOpen') {
            final deliveryId = call.arguments! as String;
            acknowledgements.add(deliveryId);
            if (pendingDelivery?['id'] == deliveryId) {
              pendingDelivery = null;
              return true;
            }
            return false;
          }
          return null;
        });
    await tester.pumpWidget(KaiweApp(services: services));
    await tester.pumpAndSettle();
    expect(find.text('My Lessons'), findsOneWidget);

    pendingDelivery = _delivery(
      'warm-before-recreation',
      'file://${learnFile.path}',
    );
    final warmDelivery = _sendDelivery(channel, pendingDelivery!);
    await _waitForImport(tester, services);
    await tester.runAsync(() => warmDelivery);

    expect(find.byType(StudentCourseScreen), findsOneWidget);
    expect(services.repository.packages, hasLength(1));
    expect(acknowledgements, ['warm-before-recreation']);
    expect(pendingDelivery, isNull);
    expect(store.saveCount, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final recreatedServices = _studentServices(store: store);
    await tester.pumpWidget(KaiweApp(services: recreatedServices));
    await tester.pumpAndSettle();

    expect(store.saveCount, 1);
    expect(recreatedServices.repository.packages, hasLength(1));
  });

  testWidgets('duplicate delivery id is acknowledged but imported once', (
    tester,
  ) async {
    final store = _RecordingLearnPackageStore();
    final services = _studentServices(store: store);
    final acknowledgements = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'acknowledgeFileOpen') {
            acknowledgements.add(call.arguments! as String);
            return true;
          }
          return null;
        });
    await tester.pumpWidget(KaiweApp(services: services));
    await tester.pumpAndSettle();

    final delivery = _delivery('duplicate-warm', learnFile.path);
    final duplicateDeliveries = Future.wait([
      _sendDelivery(channel, delivery),
      _sendDelivery(channel, delivery),
    ]);
    await _waitForImport(tester, services);
    await tester.runAsync(() => duplicateDeliveries);

    expect(acknowledgements, ['duplicate-warm']);
    expect(store.saveCount, 1);
    expect(services.repository.packages, hasLength(1));
  });

  testWidgets('teacher confirms native .learn handoff into Student mode', (
    tester,
  ) async {
    final services = KaiweServices(
      userProfileStore: MemoryUserProfileStore(
        const KaiweUserProfile(
          firstName: 'Nene',
          lastName: 'Ade',
          role: KaiweUserRole.teacher,
        ),
      ),
    );
    final acknowledgements = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'acknowledgeFileOpen') {
            acknowledgements.add(call.arguments! as String);
            return true;
          }
          return null;
        });
    await tester.pumpWidget(KaiweApp(services: services));
    await tester.pumpAndSettle();

    final delivery = TestDefaultBinaryMessengerBinding
        .instance
        .defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(
              'onFileOpened',
              _delivery('teacher-handoff', learnFile.path),
            ),
          ),
          (_) {},
        );
    await _waitForWidget(tester, find.text('Switch to Student Mode?'));

    expect(find.text('Switch to Student Mode?'), findsOneWidget);
    await tester.tap(find.text('Switch Mode & Open'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => delivery);

    expect(find.byType(StudentCourseScreen), findsOneWidget);
    expect(services.repository.packages, hasLength(1));
    expect(services.userProfileRepository.profile?.role, KaiweUserRole.pupil);
    expect(acknowledgements, ['teacher-handoff']);
  });
}

Map<String, Object?> _delivery(String id, String path) => {
  'id': id,
  'path': path,
};

Future<void> _sendDelivery(
  MethodChannel channel,
  Map<String, Object?> delivery,
) {
  return TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onFileOpened', delivery),
        ),
        (_) {},
      );
}

Future<void> _waitForImport(WidgetTester tester, KaiweServices services) async {
  for (var attempt = 0; attempt < 100; attempt += 1) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (services.repository.packages.isNotEmpty) {
      await tester.pumpAndSettle();
      return;
    }
  }
  fail('The native .learn file callback did not import a course.');
}

Future<void> _waitForWidget(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 100; attempt += 1) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('The native .learn handoff did not show the expected prompt.');
}

KaiweServices _studentServices({LearnPackageStore? store}) {
  return KaiweServices(
    userProfileStore: MemoryUserProfileStore(
      const KaiweUserProfile(
        firstName: 'Ayo',
        lastName: 'Bello',
        role: KaiweUserRole.pupil,
      ),
    ),
    learnPackageStore: store,
  );
}

class _RecordingLearnPackageStore extends MemoryLearnPackageStore {
  int saveCount = 0;

  @override
  Future<void> savePackages(List<LearnPackage> packages) async {
    saveCount += 1;
    await super.savePackages(packages);
  }
}
