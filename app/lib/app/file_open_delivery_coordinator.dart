typedef FileOpenHandler = Future<bool> Function(String path);
typedef FileOpenAcknowledger = Future<bool> Function(String? deliveryId);

class FileOpenDeliveryCoordinator {
  FileOpenDeliveryCoordinator({
    required FileOpenHandler onOpen,
    required FileOpenAcknowledger acknowledge,
  }) : _onOpen = onOpen,
       _acknowledge = acknowledge;

  final FileOpenHandler _onOpen;
  final FileOpenAcknowledger _acknowledge;
  final Map<String, _FileOpenDeliveryState> _states = {};

  Future<void> receive(Object? arguments) async {
    final delivery = _FileOpenDelivery.fromArguments(arguments);
    if (delivery == null) return;

    switch (_states[delivery.id]) {
      case _FileOpenDeliveryState.handling:
      case _FileOpenDeliveryState.complete:
        return;
      case _FileOpenDeliveryState.awaitingAcknowledgement:
        await _tryAcknowledge(delivery);
        return;
      case null:
        break;
    }

    _states[delivery.id] = _FileOpenDeliveryState.handling;
    bool shouldAcknowledge;
    try {
      shouldAcknowledge = await _onOpen(delivery.path);
    } catch (_) {
      _states.remove(delivery.id);
      rethrow;
    }

    if (!shouldAcknowledge) {
      _states.remove(delivery.id);
      return;
    }

    _states[delivery.id] = _FileOpenDeliveryState.awaitingAcknowledgement;
    await _tryAcknowledge(delivery);
  }

  Future<void> _tryAcknowledge(_FileOpenDelivery delivery) async {
    bool acknowledged;
    try {
      acknowledged = await _acknowledge(delivery.acknowledgementId);
    } catch (_) {
      return;
    }
    if (acknowledged) {
      _states[delivery.id] = _FileOpenDeliveryState.complete;
    }
  }
}

enum _FileOpenDeliveryState { handling, awaitingAcknowledgement, complete }

class _FileOpenDelivery {
  const _FileOpenDelivery({
    required this.id,
    required this.path,
    this.acknowledgementId,
  });

  static _FileOpenDelivery? fromArguments(Object? arguments) {
    if (arguments == null) return null;

    if (arguments is String && arguments.isNotEmpty) {
      return _FileOpenDelivery(id: 'legacy:$arguments', path: arguments);
    }

    if (arguments is Map) {
      final path = arguments['path'];
      if (path is! String || path.isEmpty) {
        throw const FormatException('File-open delivery is missing its path.');
      }
      final deliveryId = arguments['id'];
      if (deliveryId is String && deliveryId.isNotEmpty) {
        return _FileOpenDelivery(
          id: deliveryId,
          path: path,
          acknowledgementId: deliveryId,
        );
      }
      return _FileOpenDelivery(id: 'legacy:$path', path: path);
    }

    throw const FormatException('Unsupported file-open delivery payload.');
  }

  final String id;
  final String path;
  final String? acknowledgementId;
}
