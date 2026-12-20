import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bustracker_client/bustracker_client.dart';

/// The server as the load test's simulated clients reach it. Every call
/// carries the client's own address, as Caddy would set it.
abstract interface class LoadTransport {
  /// Calls [endpoint].[method] with [args] as the client at [clientIp] and
  /// decodes the answer as [T].
  ///
  /// Throws the server's [SerializableException] (such as
  /// [RateLimitedException]) when it sends one, else a [LoadHttpException]
  /// for any other answer but 200.
  Future<T> call<T>(
    String clientIp,
    String endpoint,
    String method,
    Map<String, dynamic> args,
  );

  /// Opens `live.subscribe` as the client at [clientIp], sending each of
  /// [subscriptions]. Errors with the server's [SerializableException] (such
  /// as [TooManyStreamsException]) when it ends the stream with one.
  Stream<LiveUpdate> subscribe(
    String clientIp,
    Stream<LiveSubscription> subscriptions,
  );

  /// Releases every connection.
  Future<void> close();
}

/// An answer that was neither 200 nor a serialized exception.
class LoadHttpException implements Exception {
  const LoadHttpException(this.statusCode);

  final int statusCode;

  @override
  String toString() => 'HTTP $statusCode';
}

/// A stream whose WebSocket closed under it.
class LoadStreamClosedException implements Exception {
  const LoadStreamClosedException(this.reason);

  final String reason;

  @override
  String toString() => 'stream closed: $reason';
}

/// [LoadTransport] over `dart:io`, speaking the Serverpod client's
/// protocol: a JSON POST per call, and one WebSocket per stream with the
/// method-stream messages. The generated client cannot set a header on its
/// WebSocket, and the server keys each client on `X-Client-IP`, so this
/// speaks the protocol itself.
class IoLoadTransport implements LoadTransport {
  /// A transport to the server at [server], such as
  /// `http://localhost:8180/`.
  IoLoadTransport(
    Uri server, {
    this.timeout = const Duration(seconds: 30),
    this.pingInterval = const Duration(seconds: 20),
  }) : _server = server.path.endsWith('/')
           ? server
           : server.replace(path: '${server.path}/'),
       _http = HttpClient()
         ..userAgent = 'bustracker-lab-load'
         ..connectionTimeout = timeout
         ..idleTimeout = const Duration(seconds: 60);

  final Uri _server;
  final HttpClient _http;
  final Protocol _protocol = Protocol();
  final Set<WebSocket> _sockets = {};

  /// The longest a call, or a stream's opening, may take.
  final Duration timeout;

  /// How often an open stream pings, as the real client does.
  final Duration pingInterval;

  @override
  Future<T> call<T>(
    String clientIp,
    String endpoint,
    String method,
    Map<String, dynamic> args,
  ) async {
    Future<T> send() async {
      final request = await _http.postUrl(_server.resolve('$endpoint/$method'));
      request.headers.contentType = ContentType.json;
      request.headers.set('x-client-ip', clientIp);
      request.write(SerializationManager.encode(args));
      final response = await request.close();
      final body = await utf8.decodeStream(response);
      if (response.statusCode != HttpStatus.ok) {
        throw _exceptionFrom(body, response.statusCode);
      }
      return _protocol.decode<T>(body, T);
    }

    return send().timeout(timeout);
  }

  Exception _exceptionFrom(String body, int statusCode) {
    if (body.isNotEmpty) {
      try {
        final decoded = _protocol.decodeWithType(body);
        if (decoded is SerializableException) return decoded;
      } on Object {
        // Not a serialized exception: the status says what went wrong.
      }
    }
    return LoadHttpException(statusCode);
  }

  @override
  Stream<LiveUpdate> subscribe(
    String clientIp,
    Stream<LiveSubscription> subscriptions,
  ) {
    late final StreamController<LiveUpdate> out;
    WebSocket? socket;
    StreamSubscription<LiveSubscription>? outbound;
    Timer? ping;
    final connectionId = const Uuid().v4obj();
    const endpoint = 'live';
    const method = 'subscribe';
    const parameter = 'subscriptions';

    // The socket may close under any send; a send after that is dropped.
    void send(WebSocket ws, String message) {
      try {
        ws.add(message);
      } on StateError {
        // Closed: the listener's onDone reports it.
      }
    }

    Future<void> shutDown() async {
      ping?.cancel();
      await outbound?.cancel();
      final open = socket;
      if (open != null) {
        _sockets.remove(open);
        await open.close();
      }
    }

    void fail(Object error) {
      if (out.isClosed) return;
      out.addError(error);
      unawaited(out.close());
      unawaited(shutDown());
    }

    Future<void> start() async {
      final opened = Completer<OpenMethodStreamResponseType>();
      final ws = socket = await WebSocket.connect(
        _server
            .replace(
              scheme: _server.scheme == 'https' ? 'wss' : 'ws',
              path: '/v1/websocket',
            )
            .toString(),
        headers: {'x-client-ip': clientIp},
      ).timeout(timeout);
      _sockets.add(ws);
      if (out.isClosed) {
        await shutDown();
        return;
      }
      ws.listen(
        (Object? data) {
          if (data is! String) return;
          final WebSocketMessage message;
          try {
            message = WebSocketMessage.fromJsonString(data, _protocol);
          } on Object catch (error) {
            // A message this client cannot read fails this stream alone;
            // thrown from here it would end the whole load run.
            fail(error);
            return;
          }
          switch (message) {
            case OpenMethodStreamResponse():
              if (!opened.isCompleted) opened.complete(message.responseType);
            case PingCommand():
              send(ws, PongCommand.buildMessage());
            case MethodStreamMessage(parameter: null):
              final object = message.object;
              if (object is LiveUpdate && !out.isClosed) out.add(object);
            case MethodStreamSerializableException(parameter: null):
              fail(message.exception);
            case CloseMethodStreamCommand(parameter: null):
              fail(LoadStreamClosedException('server: ${message.reason.name}'));
            default:
              break;
          }
        },
        onError: (Object error) => fail(error),
        onDone: () => fail(
          LoadStreamClosedException('socket closed (${ws.closeCode})'),
        ),
        cancelOnError: true,
      );
      send(ws, PingCommand.buildMessage());
      send(
        ws,
        OpenMethodStreamCommand.buildMessage(
          endpoint: endpoint,
          method: method,
          args: const {},
          connectionId: connectionId,
          inputStreams: const [parameter],
        ),
      );
      final response = await opened.future.timeout(timeout);
      if (response != OpenMethodStreamResponseType.success) {
        throw OpenMethodStreamException(response);
      }
      ping = Timer.periodic(
        pingInterval,
        (_) => send(ws, PingCommand.buildMessage()),
      );
      outbound = subscriptions.listen((subscription) {
        send(
          ws,
          MethodStreamMessage.buildMessage(
            endpoint: endpoint,
            method: method,
            parameter: parameter,
            connectionId: connectionId,
            object: subscription,
            serializationManager: _protocol,
          ),
        );
      });
    }

    out = StreamController<LiveUpdate>(
      onListen: () => start().catchError(fail),
      onCancel: () async {
        final open = socket;
        if (open != null && open.readyState == WebSocket.open) {
          send(
            open,
            CloseMethodStreamCommand.buildMessage(
              endpoint: endpoint,
              method: method,
              connectionId: connectionId,
              reason: CloseReason.done,
            ),
          );
        }
        await shutDown();
      },
    );
    return out.stream;
  }

  @override
  Future<void> close() async {
    for (final socket in _sockets.toList()) {
      await socket.close();
    }
    _sockets.clear();
    _http.close(force: true);
  }
}
