import 'dart:io';

import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_client.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_prediction_source.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _key = 'test-key-not-a-real-one';

String _fixture(String name) =>
    File('test/fixtures/tfl/$name').readAsStringSync();

void main() {
  group('Given TflPredictionSource over a recorded TfL', () {
    late List<Uri> requested;

    TflPredictionSource source(
      Future<http.Response> Function(http.Request) handler,
    ) => TflPredictionSource(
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
      'when reading a stop\'s arrivals then every line\'s buses come back '
      'with plate, trip, times and TfL\'s refresh time',
      () async {
        final tfl = source(
          (_) async =>
              http.Response(_fixture('stop_490000007F_arrivals.json'), 200),
        );

        final predictions = await tfl.atStop('490000007F');

        expect(requested.single.path, '/StopPoint/490000007F/Arrivals');
        expect(requested.single.queryParameters['app_key'], _key);
        expect(predictions, hasLength(19));
        expect(predictions.map((p) => p.naptanId).toSet(), {'490000007F'});
        expect(predictions.map((p) => p.lineId).toSet(), {
          '10',
          '19',
          '30',
          '38',
          '73',
          '341',
          '476',
        });
        final first = predictions.first;
        expect(first.vehicleId, 'LTZ1519');
        expect(first.tripId, '341815');
        expect(first.lineId, '10');
        expect(first.lineName, '10');
        expect(first.direction, TravelDirection.outbound);
        expect(first.destinationName, 'Battersea Bridge, South Side');
        expect(first.stationName, 'Angel Station');
        expect(first.expectedArrival, DateTime.utc(2026, 12, 6, 9, 27, 52));
        expect(first.expectedArrival.isUtc, isTrue);
        expect(first.timeToStation, const Duration(seconds: 270));
        expect(first.readAt, DateTime.utc(2026, 12, 6, 9, 23, 3, 561));
        final inbound = predictions.firstWhere((p) => p.vehicleId == 'LTZ1209');
        expect(inbound.lineId, '73');
        expect(inbound.direction, TravelDirection.inbound);
        expect(inbound.destinationName, 'Oxford Circus');
      },
    );

    test(
      'when reading a bus\'s arrivals then every stop it is predicted at '
      'comes back on its one trip',
      () async {
        final tfl = source(
          (_) async =>
              http.Response(_fixture('vehicle_LTZ1521_arrivals.json'), 200),
        );

        final predictions = await tfl.forVehicle('LTZ1521');

        expect(requested.single.path, '/Vehicle/LTZ1521/Arrivals');
        expect(predictions, hasLength(24));
        expect(predictions.map((p) => p.vehicleId).toSet(), {'LTZ1521'});
        expect(predictions.map((p) => p.tripId).toSet(), {'391656'});
        expect(predictions.map((p) => p.naptanId).toSet(), hasLength(24));
        final last = predictions.reduce(
          (a, b) => a.expectedArrival.isAfter(b.expectedArrival) ? a : b,
        );
        expect(last.naptanId, '490012837J');
        expect(last.stationName, 'Stoke Newington Common');
        expect(last.timeToStation, const Duration(seconds: 1645));
      },
    );

    test(
      'when a row lacks its plate or expected time then it alone is left '
      'out, and an empty or missing field reads as absent',
      () async {
        final tfl = source(
          (_) async => http.Response('''
[
  {"vehicleId": "", "naptanId": "S1", "lineId": "73",
   "expectedArrival": "2026-12-06T09:27:52Z"},
  {"vehicleId": "LTZ1", "naptanId": "S1", "lineId": "73",
   "expectedArrival": "not a time"},
  {"vehicleId": "LTZ2", "naptanId": "S1", "lineId": "N73",
   "direction": "", "destinationName": " ", "tripId": null,
   "expectedArrival": "2026-12-06T09:27:52Z",
   "timing": {"read": "0001-01-01T00:00:00Z"}}
]''', 200),
        );

        final predictions = await tfl.atStop('S1');

        final only = predictions.single;
        expect(only.vehicleId, 'LTZ2');
        expect(only.lineId, 'n73');
        expect(only.tripId, '');
        expect(only.direction, isNull);
        expect(only.destinationName, isNull);
        expect(only.readAt, isNull);
        expect(only.timeToStation, Duration.zero);
      },
    );

    test(
      'when TfL answers a body that is not a list then the call fails',
      () async {
        final tfl = source((_) async => http.Response('{}', 200));

        await expectLater(
          tfl.forVehicle('LTZ1521'),
          throwsA(isA<FormatException>()),
        );
      },
    );
  });
}
