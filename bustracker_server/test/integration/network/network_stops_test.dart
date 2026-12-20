import 'package:bustracker_server/src/features/network/network_endpoint.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/features/network/network_refresher.dart';
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/boxes.dart';
import '../support/fake_network_source.dart';
import '../support/network_seed.dart';
import '../support/recording_log_writer.dart';
import '../test_tools/serverpod_test_tools.dart';

/// Tottenham Court Road Station, stop V: route 73's second outbound stop.
const _tcr = '490000235V';
const _tcrLat = 51.51638;
const _tcrLon = -0.13195;

/// King's Cross Station, stop R: route 73's 23rd inbound stop of 34.
const _kingsCross = '490000129R';

void main() {
  final logs = recordLogs();

  withServerpod('Given the network endpoint\'s stop lookups after a refresh', (
    sessionBuilder,
    endpoints,
  ) {
    late FakeNetworkSource tfl;

    setUp(() {
      NetworkIndex.shared = NetworkIndex();
      tfl = FakeNetworkSource();
      logs.records.clear();
    });

    Future<NetworkRefreshReport> refresh() =>
        NetworkRefresher(tfl).refresh(sessionBuilder.build());

    Future<RouteShape> stored(String lineId, RouteDirection direction) =>
        storedShape(sessionBuilder.build(), lineId, direction);

    /// Adds N73, replaying route 73's recorded shapes as line `n73`.
    void addN73() {
      tfl.lines.add(const NetworkLine(id: 'n73', name: 'N73'));
      for (final direction in TravelDirection.values) {
        tfl.setSequence(route73(direction, lineId: 'n73'));
      }
    }

    /// Route 73 inbound as recorded, plus a scheduled short route ending at
    /// King's Cross and a night variant ending two stops later.
    RouteSequence inboundWithShortRoutes() {
      final recorded = route73(TravelDirection.inbound);
      final ids = recorded.orderedRoutes.single.naptanIds;
      final kingsCross = ids.indexOf(_kingsCross);
      return RouteSequence(
        lineId: '73',
        direction: TravelDirection.inbound,
        stopSequences: recorded.stopSequences,
        lineStrings: recorded.lineStrings,
        orderedRoutes: [
          ...recorded.orderedRoutes,
          OrderedRoute(
            name: 'Stoke Newington Common to King\'s Cross',
            naptanIds: ids.take(kingsCross + 1).toList(),
            serviceType: 'Regular',
          ),
          OrderedRoute(
            name: 'Night short route',
            naptanIds: ids.take(kingsCross + 3).toList(),
            serviceType: 'Night',
          ),
        ],
      );
    }

    test(
      'when asking for a stop then it comes with every line calling at it, in '
      'route-number order, each with where its route ends',
      () async {
        addN73();
        await refresh();

        final detail = (await endpoints.network.stop(sessionBuilder, _tcr))!;

        expect(detail.stop.naptanId, _tcr);
        expect(detail.stop.name, 'Tottenham Court Road Station');
        expect(detail.stop.stopLetter, 'V');
        expect(
          [
            for (final l in detail.lines)
              (l.lineId, l.name, l.direction, l.terminusName),
          ],
          [
            ('73', '73', RouteDirection.outbound, 'Stoke Newington Common'),
            ('n73', 'N73', RouteDirection.outbound, 'Stoke Newington Common'),
          ],
        );
      },
    );

    test('when asking for an unknown stop then it is null', () async {
      await refresh();

      expect(
        await endpoints.network.stop(sessionBuilder, '490NOTASTOP'),
        isNull,
      );
    });

    test(
      'when asking for a route\'s stops then they come in calling order, each '
      'placed along the stored shape',
      () async {
        await refresh();
        final shape = (await endpoints.network.routeShape(
          sessionBuilder,
          '73',
          RouteDirection.outbound,
        ))!;

        final route = (await endpoints.network.routeStops(
          sessionBuilder,
          '73',
          RouteDirection.outbound,
        ))!;

        expect(route.lineId, '73');
        expect(route.direction, RouteDirection.outbound);
        expect(route.version, shape.version);
        expect([for (final s in route.stops) s.naptanId], shape.stopNaptanIds);
        expect(route.terminusName, 'Stoke Newington Common');
        expect(route.stopS, hasLength(route.stops.length));
        expect(route.stopS, everyElement(isNotNull));
        expect(route.stopS.first, closeTo(0, 30));
        // The recorded outbound line is about 9.5 km long.
        expect(route.stopS.last, closeTo(9525, 30));
        for (var i = 1; i < route.stopS.length; i++) {
          expect(route.stopS[i]!, greaterThanOrEqualTo(route.stopS[i - 1]!));
        }
        // Tottenham Court Road V is about 500 m from Oxford Circus.
        expect(route.stopS[1], closeTo(496, 30));
      },
    );

    test(
      'when asking for a route\'s stops by its public name then the line is '
      'found; an unknown line or direction is null',
      () async {
        addN73();
        await refresh();

        final night = await endpoints.network.routeStops(
          sessionBuilder,
          'N73',
          RouteDirection.inbound,
        );
        expect(night?.lineId, 'n73');
        expect(night?.stops, hasLength(34));
        expect(night?.terminusName, 'Oxford Circus Station  / Great Titchfiel');

        expect(
          await endpoints.network.routeStops(
            sessionBuilder,
            '999',
            RouteDirection.outbound,
          ),
          isNull,
        );
      },
    );

    test(
      'when asking for stop summaries around a stop then it comes first with '
      'the names of its lines, nearest first, up to the limit',
      () async {
        addN73();
        await refresh();

        final summaries = await endpoints.network.stopSummaries(
          sessionBuilder,
          _tcrLat - 0.002,
          _tcrLon - 0.002,
          _tcrLat + 0.002,
          _tcrLon + 0.002,
        );

        expect(summaries.first.stop.naptanId, _tcr);
        expect(summaries.first.lineNames, ['73', 'N73']);
        expect(summaries.length, inInclusiveRange(3, 20));
        for (final s in summaries) {
          expect(
            s.stop.lat,
            inInclusiveRange(_tcrLat - 0.002, _tcrLat + 0.002),
          );
          expect(
            s.stop.lon,
            inInclusiveRange(_tcrLon - 0.002, _tcrLon + 0.002),
          );
        }
        double distance(StopSummary s) =>
            (s.stop.lat - _tcrLat).abs() + (s.stop.lon - _tcrLon).abs();
        expect(distance(summaries[1]), greaterThan(distance(summaries[0])));

        final two = await endpoints.network.stopSummaries(
          sessionBuilder,
          _tcrLat - 0.002,
          _tcrLon - 0.002,
          _tcrLat + 0.002,
          _tcrLon + 0.002,
          limit: 2,
        );
        expect(
          [for (final s in two) s.stop.naptanId],
          [for (final s in summaries.take(2)) s.stop.naptanId],
        );
        expect(
          await endpoints.network.stopSummaries(
            sessionBuilder,
            _tcrLat - 0.002,
            _tcrLon - 0.002,
            _tcrLat + 0.002,
            _tcrLon + 0.002,
            limit: 0,
          ),
          isEmpty,
        );
      },
    );

    for (final (problem, box) in invalidBoxes) {
      test(
        'when a stop summaries box is $problem then it is refused',
        () async {
          await expectLater(
            endpoints.network.stopSummaries(
              sessionBuilder,
              box.$1,
              box.$2,
              box.$3,
              box.$4,
            ),
            throwsA(isA<InvalidBoundsException>()),
          );
        },
      );
    }

    test(
      'when the network is refreshed with a new line then the lookups see it '
      'at once',
      () async {
        await refresh();
        expect(await endpoints.network.stop(sessionBuilder, 'SYNT1'), isNull);

        tfl.lines.add(const NetworkLine(id: 'syn', name: 'SYN'));
        tfl.setSequence(syntheticBranching());
        await refresh();

        final trunk = (await endpoints.network.stop(sessionBuilder, 'SYNT1'))!;
        expect([for (final l in trunk.lines) l.name], ['SYN']);
        expect(trunk.lines.single.terminusName, isNotEmpty);
        final route = (await endpoints.network.routeStops(
          sessionBuilder,
          'syn',
          RouteDirection.outbound,
        ))!;
        expect(
          [for (final s in route.stops) s.naptanId],
          ['SYNT1', 'SYNT2', 'SYNT3', 'SYNA1', 'SYNA2', 'SYNA3'],
        );
      },
    );

    test(
      'when refreshing then each shape stores the last stop of every '
      'scheduled route as a terminus',
      () async {
        tfl.lines.add(const NetworkLine(id: 'syn', name: 'SYN'));
        tfl.setSequence(syntheticBranching());
        tfl.setSequence(inboundWithShortRoutes());

        await refresh();

        expect(
          (await stored(
            '73',
            RouteDirection.outbound,
          )).terminusNaptanIds,
          ['490012837J'],
        );
        expect(
          (await stored(
            '73',
            RouteDirection.inbound,
          )).terminusNaptanIds,
          ['490010689KB', _kingsCross],
        );
        expect(
          (await stored(
            'syn',
            RouteDirection.outbound,
          )).terminusNaptanIds,
          ['SYNB2', 'SYNA3'],
        );
      },
    );

    test(
      'when only the termini change then they are stored and the shape\'s '
      'version and change time are left alone',
      () async {
        await refresh();
        final before = await stored(
          '73',
          RouteDirection.inbound,
        );

        tfl.setSequence(inboundWithShortRoutes());
        final report = await refresh();

        final after = await stored(
          '73',
          RouteDirection.inbound,
        );
        expect(after.terminusNaptanIds, ['490010689KB', _kingsCross]);
        expect(after.version, before.version);
        expect(after.updatedAt, before.updatedAt);
        expect(report.shapesChanged, 0);
      },
    );

    test(
      'when a stored shape has no termini yet then the next refresh fills '
      'them without changing its version',
      () async {
        await refresh();
        final session = sessionBuilder.build();
        final filled = await stored(
          '73',
          RouteDirection.outbound,
        );
        await RouteShape.db.updateRow(
          session,
          filled.copyWith(terminusNaptanIds: null),
        );
        expect(
          (await stored(
            '73',
            RouteDirection.outbound,
          )).terminusNaptanIds,
          isNull,
        );

        final report = await refresh();

        final after = await stored(
          '73',
          RouteDirection.outbound,
        );
        expect(after.terminusNaptanIds, ['490012837J']);
        expect(after.version, filled.version);
        expect(report.shapesChanged, 0);
        expect(report.shapesUnchanged, 2);
      },
    );

    test(
      'when more stops are in the box than the cap then 20 come back with no '
      'limit, and no more than the cap whatever the limit',
      () async {
        final now = DateTime.now().toUtc();
        await BusStop.db.insert(sessionBuilder.build(), [
          for (var i = 0; i < 12; i++)
            for (var j = 0; j < 12; j++)
              BusStop(
                naptanId: 'GRID-$i-$j',
                name: 'Grid $i $j',
                lat: 51.45 + i * 0.0002,
                lon: -0.20 + j * 0.0002,
                updatedAt: now,
              ),
        ]);

        Future<List<StopSummary>> grid({int? limit}) =>
            endpoints.network.stopSummaries(
              sessionBuilder,
              51.449,
              -0.201,
              51.453,
              -0.197,
              limit: limit,
            );

        expect(await grid(), hasLength(NetworkEndpoint.defaultStopSummaries));
        expect(NetworkEndpoint.defaultStopSummaries, 20);
        final capped = await grid(limit: 500);
        expect(capped, hasLength(NetworkEndpoint.maxStopSummaries));
        expect(capped.every((s) => s.lineNames.isEmpty), isTrue);
      },
    );
  });
}
