import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bustracker_core/bustracker_core.dart'
    show GeoPoint, RouteDirection;
import 'package:bustracker_server/src/feeds/bods/bods_siri_vm_source.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../support/failure_of.dart';
import '../support/until.dart';

const _key = 'test-key-not-a-real-one';

/// A real BODS response trimmed to 12 vehicles: route 73 buses (fresh, a
/// few minutes old and parked), a parked N73, a line 38 and a line 83 bus.
List<int> _sampleGz() =>
    File('test/fixtures/bods/siri_vm_tfl_sample.xml.gz').readAsBytesSync();

/// An HTTP client that answers after [answerAfter] with a 200 whose body
/// sends [firstChunk] and then stalls, recording what the caller does with
/// that body.
class _StallingClient extends http.BaseClient {
  _StallingClient(this.firstChunk, {this.answerAfter = Duration.zero});

  final List<int> firstChunk;
  final Duration answerAfter;

  bool cancelled = false;

  late final StreamController<List<int>> _body = StreamController(
    onCancel: () => cancelled = true,
  );

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await Future<void>.delayed(answerAfter);
    _body.add(firstChunk);
    return http.StreamedResponse(_body.stream, 200);
  }
}

void main() {
  group('Given BodsSiriVmSource over a recorded BODS', () {
    late List<http.BaseRequest> requested;

    BodsSiriVmSource source(
      Future<http.Response> Function(http.Request) handler,
    ) => BodsSiriVmSource(
      MockClient((request) {
        requested.add(request);
        return handler(request);
      }),
      apiKey: _key,
    );

    setUp(() => requested = []);

    test(
      'when the feed answers gzipped SIRI-VM then every vehicle is read, '
      'with line ids lowercased and DirectionRef as a direction',
      () async {
        final bods = source(
          (_) async => http.Response.bytes(
            _sampleGz(),
            200,
            headers: {'content-encoding': 'gzip'},
          ),
        );

        final batch = await bods.fetch();

        final url = requested.single.url;
        expect(url.host, 'data.bus-data.dft.gov.uk');
        expect(url.path, '/api/v1/datafeed/');
        expect(url.queryParameters, {'operatorRef': 'TFLO', 'api_key': _key});
        expect(requested.single.headers['Accept-Encoding'], 'gzip');

        expect(
          batch.responseTimestamp,
          DateTime.utc(2026, 12, 6, 9, 48, 24, 115),
        );
        expect(batch.fixes, hasLength(12));
        expect(batch.skipped, 0);

        final bus = batch.fixes.singleWhere((f) => f.plate == 'LTZ1536');
        expect(bus.lineId, '73');
        expect(bus.lineName, '73');
        expect(bus.position, const GeoPoint(51.534111, -0.10545));
        expect(bus.recordedAt, DateTime.utc(2026, 12, 6, 9, 48, 18));
        expect(bus.recordedAt.isUtc, isTrue);
        expect(bus.direction, RouteDirection.outbound);
        expect(bus.destinationName, 'Stoke Newington Common');
        expect(bus.destinationRef, isNotNull);
        expect(bus.bearing, isNotNull);

        final inbound = batch.fixes.singleWhere((f) => f.plate == 'LTZ1742');
        expect(inbound.direction, RouteDirection.inbound);

        final night = batch.fixes.singleWhere((f) => f.plate == 'LTZ1817');
        expect(night.lineName, 'N73');
        expect(night.lineId, 'n73');
      },
    );

    test('when the body is not gzipped then it is read as it is', () async {
      final xml = gzip.decode(_sampleGz());
      final bods = source((_) async => http.Response.bytes(xml, 200));

      final batch = await bods.fetch();

      expect(batch.fixes, hasLength(12));
    });

    test('when a request fails then the exception carries no key, whether '
        'BODS answered an error or the connection failed', () async {
      final failures =
          <(String, Future<http.Response> Function(http.Request), int?)>[
            ('forbidden', (_) async => http.Response('Forbidden', 403), 403),
            (
              'connection reset',
              (request) async =>
                  throw http.ClientException('Connection reset', request.url),
              null,
            ),
          ];

      for (final (name, handler, statusCode) in failures) {
        final error = await failureOf<Object>(source(handler).fetch());

        expect(error, isA<BodsRequestException>(), reason: name);
        final failure = error as BodsRequestException;
        expect(failure.statusCode, statusCode, reason: name);
        expect(failure.toString(), isNot(contains(_key)), reason: name);
        expect(
          failure.url.queryParameters['api_key'],
          'REDACTED',
          reason: name,
        );
        expect(
          failure.url.queryParameters['operatorRef'],
          'TFLO',
          reason: name,
        );
      }
    });

    test('when the body is not XML then reading fails with a '
        'FormatException', () async {
      final bods = source((_) async => http.Response('<Siri><oops', 200));

      await expectLater(bods.fetch(), throwsA(isA<FormatException>()));
    });

    test(
      'when the body stalls then the fetch times out and the body stream is '
      'cancelled',
      () async {
        final client = _StallingClient(_sampleGz().take(600).toList());
        final bods = BodsSiriVmSource(
          client,
          apiKey: _key,
          timeout: const Duration(milliseconds: 100),
        );

        final error = await failureOf<Object>(bods.fetch());

        expect(error, isA<BodsRequestException>());
        expect(error.toString(), contains('TimeoutException'));
        expect(error.toString(), isNot(contains(_key)));
        expect(client.cancelled, isTrue);
      },
    );

    test(
      'when BODS answers only after the timeout then the late response body '
      'is cancelled',
      () async {
        final client = _StallingClient(
          utf8.encode('<Siri>'),
          answerAfter: const Duration(milliseconds: 200),
        );
        final bods = BodsSiriVmSource(
          client,
          apiKey: _key,
          timeout: const Duration(milliseconds: 50),
        );

        final error = await failureOf<Object>(bods.fetch());

        expect(error, isA<BodsRequestException>());
        expect(error.toString(), contains('TimeoutException'));
        expect(client.cancelled, isFalse);
        await until(() => client.cancelled);
      },
    );
  });
}
