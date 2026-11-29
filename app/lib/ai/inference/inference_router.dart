import 'inference_client.dart';
import '../debug/generation_debug_log.dart';

class InferenceRouter {
  const InferenceRouter({
    required List<InferenceClient> clients,
    InferenceRoute? Function()? preferredRoute,
    InferenceRoute? Function(InferenceRequest request)?
    preferredRouteForRequest,
    bool Function()? allowFallback,
    bool Function(InferenceRoute route)? fallbackRouteAllowed,
    String? unavailableMessage,
  }) : _clients = clients,
       _preferredRoute = preferredRoute,
       _preferredRouteForRequest = preferredRouteForRequest,
       _allowFallback = allowFallback,
       _fallbackRouteAllowed = fallbackRouteAllowed,
       _unavailableMessage = unavailableMessage;

  final List<InferenceClient> _clients;
  final InferenceRoute? Function()? _preferredRoute;
  final InferenceRoute? Function(InferenceRequest request)?
  _preferredRouteForRequest;
  final bool Function()? _allowFallback;
  final bool Function(InferenceRoute route)? _fallbackRouteAllowed;
  final String? _unavailableMessage;

  Future<InferenceResponse> complete(InferenceRequest request) async {
    request.cancellationToken?.throwIfCancelled();
    final client = await _availableClient(request);
    request.cancellationToken?.throwIfCancelled();
    GenerationDebugLog.gemma('request selected route', {
      'route': client.route.name,
      'streaming': false,
      'expectsJson': request.expectsJson,
      'promptLength': request.prompt.length,
      'attachments': request.attachments.length,
    });
    return client.complete(request);
  }

  Stream<InferenceStreamChunk> completeStream(InferenceRequest request) async* {
    request.cancellationToken?.throwIfCancelled();
    final client = await _availableClient(request);
    request.cancellationToken?.throwIfCancelled();
    GenerationDebugLog.gemma('request selected route', {
      'route': client.route.name,
      'streaming': true,
      'expectsJson': request.expectsJson,
      'promptLength': request.prompt.length,
      'attachments': request.attachments.length,
    });
    yield* client.completeStream(request);
  }

  Future<InferenceClient> _availableClient(InferenceRequest request) async {
    final route =
        _preferredRouteForRequest?.call(request) ?? _preferredRoute?.call();
    final allowFallback = _allowFallback?.call() ?? true;
    final clients = route == null
        ? _clients
        : [
            ..._clients.where((client) => client.route == route),
            if (allowFallback)
              ..._clients.where(
                (client) =>
                    client.route != route &&
                    (_fallbackRouteAllowed?.call(client.route) ?? true),
              ),
          ];

    if (route != null && clients.isEmpty) {
      throw InferenceUnavailableException(
        'The selected inference route is not registered: $route.',
      );
    }

    for (final client in clients) {
      if (await client.isAvailable) {
        return client;
      }
    }
    throw InferenceUnavailableException(
      _unavailableMessage ??
          'No inference backend is ready. Enter an API key for the selected cloud provider, or select a downloaded local model in Settings.',
    );
  }
}
