import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaiwe/app/file_open_delivery_coordinator.dart';

void main() {
  const delivery = {'id': 'delivery-1', 'path': '/tmp/Fractions.learn'};

  test('a failed import can retry the same delivery', () async {
    var openAttempts = 0;
    final acknowledgements = <String?>[];
    final coordinator = FileOpenDeliveryCoordinator(
      onOpen: (_) async {
        openAttempts += 1;
        return openAttempts > 1;
      },
      acknowledge: (id) async {
        acknowledgements.add(id);
        return true;
      },
    );

    await coordinator.receive(delivery);
    await coordinator.receive(delivery);

    expect(openAttempts, 2);
    expect(acknowledgements, ['delivery-1']);
  });

  test('an acknowledgement retry does not import the package twice', () async {
    var openAttempts = 0;
    var acknowledgementAttempts = 0;
    final coordinator = FileOpenDeliveryCoordinator(
      onOpen: (_) async {
        openAttempts += 1;
        return true;
      },
      acknowledge: (_) async {
        acknowledgementAttempts += 1;
        return acknowledgementAttempts > 1;
      },
    );

    await coordinator.receive(delivery);
    await coordinator.receive(delivery);

    expect(openAttempts, 1);
    expect(acknowledgementAttempts, 2);
  });

  test('concurrent duplicate deliveries are imported once', () async {
    var openAttempts = 0;
    final importResult = Completer<bool>();
    final coordinator = FileOpenDeliveryCoordinator(
      onOpen: (_) {
        openAttempts += 1;
        return importResult.future;
      },
      acknowledge: (_) async => true,
    );

    final first = coordinator.receive(delivery);
    final duplicate = coordinator.receive(delivery);
    importResult.complete(true);
    await Future.wait([first, duplicate]);

    expect(openAttempts, 1);
  });

  test(
    'legacy string deliveries are supported without native ack ids',
    () async {
      String? openedPath;
      String? acknowledgedId = 'unset';
      final coordinator = FileOpenDeliveryCoordinator(
        onOpen: (path) async {
          openedPath = path;
          return true;
        },
        acknowledge: (id) async {
          acknowledgedId = id;
          return true;
        },
      );

      await coordinator.receive('/tmp/Legacy.learn');

      expect(openedPath, '/tmp/Legacy.learn');
      expect(acknowledgedId, isNull);
    },
  );
}
