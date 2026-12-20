import 'dart:convert';
import 'dart:io';

import 'package:bustracker_core/bustracker_core.dart' show GeoPoint;
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_client.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_network_source.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _key = 'test-key-not-a-real-one';

String _fixture(String name) =>
    File('test/fixtures/tfl/$name').readAsStringSync();

void main() {
  group('Given TflNetworkSource over a recorded TfL', () {
    late List<Uri> requested;

    TflNetworkSource source(
      Future<http.Response> Function(http.Request) handler,
    ) => TflNetworkSource(
      TflClient(
        MockClient((request) {
          requested.add(request.url);
          return handler(request);
        }),
        appKey: _key,
        minInterval: Duration.zero,
      ),
    );

    setUp(() => requested = []);

    test(
      'when reading a route sequence then the double-encoded lineStrings come '
      'back as lat/lon points',
      () async {
        final tfl = source(
          (_) async =>
              http.Response(_fixture('line73_seq_outbound_full.json'), 200),
        );

        final sequence = await tfl.routeSequence(
          '73',
          TravelDirection.outbound,
        );

        expect(requested.single.path, '/Line/73/Route/Sequence/outbound');
        expect(requested.single.queryParameters['app_key'], _key);
        expect(sequence.lineStrings, hasLength(1));
        final points = sequence.lineStrings.single;
        expect(points, hasLength(163));
        expect(points.first, const GeoPoint(51.515612, -0.139015));
        expect(points.last, const GeoPoint(51.562104, -0.068575));
        final stops = sequence.stopSequences.single.stops;
        expect(stops, hasLength(32));
        expect(stops[1].naptanId, '490000235V');
        expect(stops[1].stopLetter, 'V');
        expect(stops[1].position, const GeoPoint(51.51638, -0.13195));
      },
    );

    test('when listing lines then each has its id and name', () async {
      final tfl = source(
        (_) async => http.Response(_fixture('line73_meta.json'), 200),
      );

      final lines = await tfl.busLines();

      expect(requested.single.path, '/Line/Mode/bus');
      expect([for (final l in lines) (l.id, l.name)], [('73', '73')]);
    });

    test(
      'when a coordinate is malformed then reading fails with a '
      'FormatException',
      () async {
        final tfl = source(
          (_) async => http.Response(
            jsonEncode({
              'lineStrings': [
                jsonEncode([
                  [
                    [-0.1, 51.5],
                    [-0.1],
                  ],
                ]),
              ],
              'stopPointSequences': [],
            }),
            200,
          ),
        );

        await expectLater(
          tfl.routeSequence('73', TravelDirection.outbound),
          throwsA(isA<FormatException>()),
        );
      },
    );
  });

  group('Given a TflClient', () {
    test('when a request fails then the exception carries no key, whether '
        'TfL answered an error or the connection failed', () async {
      final failures =
          <(String, Future<http.Response> Function(http.Request), int?)>[
            (
              'rate limited',
              (_) async => http.Response('{"message":"x"}', 429),
              429,
            ),
            ('unavailable', (_) async => http.Response('busy', 503), 503),
            (
              'connection reset',
              (request) async =>
                  throw http.ClientException('Connection reset', request.url),
              null,
            ),
          ];

      for (final (name, handler, statusCode) in failures) {
        final client = TflClient(
          MockClient(handler),
          appKey: _key,
          minInterval: Duration.zero,
        );

        final error = await client
            .getJson(const ['Line', '73'])
            .then<Object?>((_) => null, onError: (Object e) => e);

        expect(error, isA<TflRequestException>(), reason: name);
        final failure = error as TflRequestException;
        expect(failure.statusCode, statusCode, reason: name);
        expect(failure.toString(), isNot(contains(_key)), reason: name);
        expect(
          failure.url.queryParameters['app_key'],
          'REDACTED',
          reason: name,
        );
      }
    });

    test('when callers ask at once then their requests are spaced', () async {
      final start = DateTime.utc(2026, 12, 6, 2, 30);
      final waits = <Duration>[];
      final client = TflClient(
        MockClient((_) async => http.Response('[]', 200)),
        minInterval: const Duration(milliseconds: 200),
        clock: () => start,
        delay: (wait) async => waits.add(wait),
      );

      await Future.wait([
        client.getJson(const ['a']),
        client.getJson(const ['b']),
        client.getJson(const ['c']),
      ]);

      expect(waits, const [
        Duration(milliseconds: 200),
        Duration(milliseconds: 400),
      ]);
    });
  });
}
