import 'dart:async';
import 'dart:io' show gzip;

import 'package:bustracker_server/src/feeds/feed_request_exception.dart';
import 'package:http/http.dart' as http;

import 'siri_vm_parsing.dart';
import 'vehicle_position_source.dart';

/// [VehiclePositionSource] over the BODS SIRI-VM data feed, for one
/// operator (TfL's buses by default).
///
/// The response is about 1 MB gzipped and 6 MB raw. It is decompressed and
/// parsed as it streams in, and the API key is kept out of every error.
class BodsSiriVmSource implements VehiclePositionSource {
  BodsSiriVmSource(
    this._http, {
    required String apiKey,
    this.operatorRef = 'TFLO',
    Uri? baseUri,
    this.timeout = const Duration(seconds: 30),
  }) : _apiKey = apiKey,
       _baseUri = baseUri ?? defaultBaseUri;

  static final Uri defaultBaseUri = Uri.parse(
    'https://data.bus-data.dft.gov.uk/api/v1/datafeed/',
  );

  final http.Client _http;
  final String _apiKey;
  final Uri _baseUri;

  /// The BODS operator whose vehicles are fetched.
  final String operatorRef;

  /// The longest the request may take to answer, and separately the
  /// longest its body may take to arrive and parse. On either, the request
  /// is abandoned and its connection released.
  final Duration timeout;

  /// Throws [BodsRequestException] for a transport failure, a timeout or a
  /// non-200 status, and [FormatException] for a body that is not SIRI-VM.
  @override
  Future<VehicleBatch> fetch() async {
    final url = _baseUri.replace(
      queryParameters: {'operatorRef': operatorRef, _apiKeyParameter: _apiKey},
    );
    final request = http.Request('GET', url)
      ..headers['Accept-Encoding'] = 'gzip';
    final sending = _http.send(request);
    final http.StreamedResponse response;
    try {
      response = await sending.timeout(
        timeout,
        onTimeout: () {
          // A response that turns up after we gave up still holds a
          // connection until its body is cancelled.
          sending.then(_discard, onError: (Object _) {}).ignore();
          throw TimeoutException('BODS did not answer', timeout);
        },
      );
    } on Exception catch (e) {
      // Only the type: a ClientException's text quotes the URL, key and all.
      throw BodsRequestException(
        'request failed (${e.runtimeType})',
        url: redactQuery(url, _apiKeyParameter),
      );
    }
    if (response.statusCode != 200) {
      await _discard(response);
      throw BodsRequestException(
        'HTTP ${response.statusCode}',
        url: redactQuery(url, _apiKeyParameter),
        statusCode: response.statusCode,
      );
    }
    try {
      return await parseSiriVm(
        _gunzipIfNeeded(_cancelledAfter(response.stream, timeout)),
      );
    } on FormatException {
      rethrow;
    } on Exception catch (e) {
      throw BodsRequestException(
        'reading the body failed (${e.runtimeType})',
        url: redactQuery(url, _apiKeyParameter),
      );
    }
  }
}

const String _apiKeyParameter = 'api_key';

/// Cancels [response]'s body without reading it, releasing its connection.
Future<void> _discard(http.StreamedResponse response) =>
    response.stream.listen(null).cancel().catchError((Object _) {});

/// [body] passed through until [timeout] after it is first listened to;
/// then [body] is cancelled and the stream ends with a [TimeoutException],
/// so a stalled download cannot hold its connection, or keep the parse
/// waiting, forever.
Stream<List<int>> _cancelledAfter(Stream<List<int>> body, Duration timeout) {
  late final StreamController<List<int>> out;
  StreamSubscription<List<int>>? source;
  Timer? timer;
  void finish() {
    timer?.cancel();
    if (!out.isClosed) out.close();
  }

  out = StreamController<List<int>>(
    onListen: () {
      source = body.listen(
        out.add,
        onError: out.addError,
        onDone: finish,
      );
      timer = Timer(timeout, () {
        source?.cancel().catchError((Object _) {});
        if (!out.isClosed) {
          out.addError(TimeoutException('BODS body stalled', timeout));
          out.close();
        }
      });
    },
    onPause: () => source?.pause(),
    onResume: () => source?.resume(),
    onCancel: () {
      timer?.cancel();
      return source?.cancel();
    },
  );
  return out.stream;
}

/// [body] decompressed if it starts with the gzip magic number, otherwise as
/// it is.
///
/// Sniffed rather than read from `Content-Encoding`, because `dart:io`
/// decompresses on its own and may leave the header in place.
Stream<List<int>> _gunzipIfNeeded(Stream<List<int>> body) async* {
  final chunks = StreamIterator(body);
  final head = <int>[];
  while (head.length < 2 && await chunks.moveNext()) {
    head.addAll(chunks.current);
  }
  Stream<List<int>> whole() async* {
    if (head.isNotEmpty) yield head;
    while (await chunks.moveNext()) {
      yield chunks.current;
    }
  }

  final isGzip = head.length >= 2 && head[0] == 0x1f && head[1] == 0x8b;
  yield* isGzip ? gzip.decoder.bind(whole()) : whole();
}

/// A BODS request that did not produce a response body to parse.
class BodsRequestException extends FeedRequestException {
  const BodsRequestException(
    super.message, {
    required super.url,
    super.statusCode,
  });
}
