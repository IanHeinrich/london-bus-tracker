import 'package:bustracker_core/bustracker_core.dart' show GeoPoint;
import 'package:bustracker_server/src/features/network/network_endpoint.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/features/network/network_refresher.dart';
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart' show LogLevel;
import 'package:test/test.dart';

import '../support/boxes.dart';
import '../support/fake_network_source.dart';
import '../support/recording_log_writer.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  final logs = recordLogs();

  withServerpod('Given the network endpoint after a refresh', (
    sessionBuilder,
    endpoints,
  ) {
    late FakeNetworkSource tfl;

    setUp(() {
      tfl = FakeNetworkSource();
      // Route shapes and stops are served from the index: read the tables
      // on every call, so rows a test writes are seen at once.
      NetworkIndex.shared = NetworkIndex(recheckEvery: Duration.zero);
      logs.records.clear();
    });

    Future<NetworkRefreshReport> refresh() =>
        NetworkRefresher(tfl).refresh(sessionBuilder.build());

    Future<RouteShape?> shape(
      String lineId,
      RouteDirection direction, {
      String? knownVersion,
    }) => endpoints.network.routeShape(
      sessionBuilder,
      lineId,
      direction,
      knownVersion: knownVersion,
    );

    Future<StopsInBounds> stopsAround(
      double lat,
      double lon, {
      double halfSpan = 0.002,
    }) => endpoints.network.stopsInBounds(
      sessionBuilder,
      lat - halfSpan,
      lon - halfSpan,
      lat + halfSpan,
      lon + halfSpan,
    );

    /// Every route 73 stop: the route's bounding box with a margin.
    Future<List<BusStop>> route73Stops() async =>
        (await endpoints.network.stopsInBounds(
          sessionBuilder,
          51.50,
          -0.15,
          51.58,
          -0.05,
        )).stops;

    Set<String> fixtureStopIds() => {
      for (final direction in TravelDirection.values)
        for (final stop in route73(direction).stopSequences.single.stops)
          stop.naptanId,
    };

    List<String> names(List<BusLine> lines) => [for (final l in lines) l.name];

    test(
      'when listing lines then they come back in route-number order',
      () async {
        tfl.lines.addAll(const [
          NetworkLine(id: 'n73', name: 'N73'),
          NetworkLine(id: '10', name: '10'),
          NetworkLine(id: '1', name: '1'),
          NetworkLine(id: 'sl1', name: 'SL1'),
          NetworkLine(id: '9', name: '9'),
        ]);
        await refresh();

        final lines = await endpoints.network.lines(sessionBuilder);

        expect(names(lines), ['1', '9', '10', '73', 'N73', 'SL1']);
        expect(lines.firstWhere((l) => l.name == 'N73').lineId, 'n73');
      },
    );

    test(
      'when fetching a route shape then the points are in travel order as '
      'lat, lon pairs and the stops are in calling order',
      () async {
        await refresh();

        final outbound = (await shape('73', RouteDirection.outbound))!;

        // The fixture's lineString holds 163 [lon, lat] points.
        expect(outbound.points, hasLength(163 * 2));
        expect(outbound.points.take(2), [51.515612, -0.139015]);
        expect(outbound.points.skip(outbound.points.length - 2), [
          51.562104,
          -0.068575,
        ]);
        for (var i = 0; i < outbound.points.length; i += 2) {
          expect(outbound.points[i], inInclusiveRange(51.2, 51.8));
          expect(outbound.points[i + 1], inInclusiveRange(-0.6, 0.4));
        }
        expect(outbound.stopNaptanIds, hasLength(32));
        expect(outbound.stopNaptanIds.first, '490010689OJ');
        expect(outbound.stopNaptanIds.last, '490012837J');

        final inbound = (await shape('73', RouteDirection.inbound))!;
        expect(inbound.points, hasLength(170 * 2));
        expect(inbound.points.take(2), [51.56089, -0.070403]);
        expect(inbound.stopNaptanIds.first, '490012837K');
        expect(inbound.version, isNot(outbound.version));
      },
    );

    test('when the known version is current then the shape is null', () async {
      await refresh();
      final first = (await shape('73', RouteDirection.outbound))!;

      expect(
        await shape('73', RouteDirection.outbound, knownVersion: first.version),
        isNull,
      );
      final stale = await shape(
        '73',
        RouteDirection.outbound,
        knownVersion: 'not-the-version',
      );
      expect(stale?.version, first.version);
    });

    test('when no shape is stored then the shape is null', () async {
      await refresh();

      expect(await shape('999', RouteDirection.outbound), isNull);
    });

    test(
      'when querying stops around a route 73 stop then it comes first, with '
      'its letter and position',
      () async {
        await refresh();

        final result = await stopsAround(51.51638, -0.13195);

        expect(result.truncated, isFalse);
        final tcr = result.stops.first;
        expect(tcr.naptanId, '490000235V');
        expect(tcr.name, 'Tottenham Court Road Station');
        expect(tcr.stopLetter, 'V');
        expect(tcr.lat, 51.51638);
        expect(tcr.lon, -0.13195);
        for (final s in result.stops) {
          expect(s.lat, inInclusiveRange(51.51438, 51.51838));
          expect(s.lon, inInclusiveRange(-0.13395, -0.12995));
        }
        expect(
          (await route73Stops()).map((s) => s.naptanId).toSet(),
          fixtureStopIds(),
        );
      },
    );

    test(
      'when querying stops far from any route then none come back',
      () async {
        await refresh();

        final croydon = await stopsAround(51.375, -0.10, halfSpan: 0.01);

        expect(croydon.stops, isEmpty);
        expect(croydon.truncated, isFalse);
      },
    );

    test(
      'when a box holds more stops than the cap then the nearest the centre '
      'are returned and the result says it was truncated',
      () async {
        final now = DateTime.now().toUtc();
        await BusStop.db.insert(sessionBuilder.build(), [
          for (var i = 0; i < 35; i++)
            for (var j = 0; j < 31; j++)
              BusStop(
                naptanId: 'GRID-$i-$j',
                name: 'Grid $i $j',
                lat: 51.45 + (i - 17) * 0.0005,
                lon: -0.20 + (j - 15) * 0.0005,
                updatedAt: now,
              ),
        ]);

        final result = await stopsAround(51.45, -0.20, halfSpan: 0.01);

        expect(result.truncated, isTrue);
        expect(result.stops, hasLength(NetworkEndpoint.maxStopsInBounds));
        expect(result.stops.first.naptanId, 'GRID-17-15');
        final returned = {for (final s in result.stops) s.naptanId};
        expect(returned, isNot(contains('GRID-0-0')));
        expect(returned, isNot(contains('GRID-34-30')));
      },
    );

    for (final (problem, box) in invalidBoxes) {
      test('when a box is $problem then the query is refused', () async {
        await expectLater(
          endpoints.network.stopsInBounds(
            sessionBuilder,
            box.$1,
            box.$2,
            box.$3,
            box.$4,
          ),
          throwsA(isA<InvalidBoundsException>()),
        );
      });
    }

    test(
      'when refreshing twice over the same data then nothing changes',
      () async {
        await refresh();
        final before = (await shape('73', RouteDirection.outbound))!;
        final stopsBefore = await route73Stops();

        final report = await refresh();

        final after = (await shape('73', RouteDirection.outbound))!;
        expect(after.version, before.version);
        expect(after.updatedAt, before.updatedAt);
        expect(after.id, before.id);
        final stopsAfter = await route73Stops();
        expect(
          {for (final s in stopsAfter) s.naptanId: s.updatedAt},
          {for (final s in stopsBefore) s.naptanId: s.updatedAt},
        );
        expect(report.shapesChanged, 0);
        expect(report.shapesUnchanged, 2);
        expect(report.linesPruned, 0);
        expect(report.stopsPruned, 0);
      },
    );

    test(
      'when two refreshes are asked for at once then one set of requests is '
      'made',
      () async {
        final reports = await Future.wait([refresh(), refresh()]);

        expect(tfl.requested, ['73/outbound', '73/inbound']);
        expect(identical(reports[0], reports[1]), isTrue);
        expect(await shape('73', RouteDirection.outbound), isNotNull);
      },
    );

    test('when the shape changes then its version changes', () async {
      await refresh();
      final before = (await shape('73', RouteDirection.outbound))!;

      final recorded = route73(TravelDirection.outbound);
      tfl.setSequence(
        RouteSequence(
          lineId: '73',
          direction: TravelDirection.outbound,
          stopSequences: recorded.stopSequences,
          orderedRoutes: recorded.orderedRoutes,
          lineStrings: [
            [...recorded.lineStrings.single, const GeoPoint(51.5625, -0.0680)],
          ],
        ),
      );
      await refresh();

      final after = (await shape('73', RouteDirection.outbound))!;
      expect(after.version, isNot(before.version));
      expect(after.points, hasLength(before.points.length + 2));
      expect(after.points.skip(after.points.length - 2), [51.5625, -0.0680]);
      expect(
        await shape(
          '73',
          RouteDirection.outbound,
          knownVersion: before.version,
        ),
        isNotNull,
      );
      final inbound = (await shape('73', RouteDirection.inbound))!;
      expect(
        await shape(
          '73',
          RouteDirection.inbound,
          knownVersion: inbound.version,
        ),
        isNull,
      );
    });

    test(
      'when a route branches then the stops and the line both come from the '
      'longest whole branch',
      () async {
        tfl.lines.add(const NetworkLine(id: 'syn', name: 'SYN'));
        tfl.setSequence(syntheticBranching());

        await refresh();

        final branch = (await shape('syn', RouteDirection.outbound))!;
        expect(branch.stopNaptanIds, [
          'SYNT1',
          'SYNT2',
          'SYNT3',
          'SYNA1',
          'SYNA2',
          'SYNA3',
        ]);
        expect(branch.points, [
          51.5, -0.1, //
          51.5, -0.099,
          51.5, -0.098,
          51.501, -0.098,
          51.502, -0.098,
          51.503, -0.098,
        ]);
        final eastBranch = await stopsAround(51.5, -0.0965, halfSpan: 0.0008);
        expect(eastBranch.stops, isEmpty);
        expect(
          logs.records.where(
            (r) =>
                r.message.contains('Branching') &&
                r.payload?['lineId'] == 'syn',
          ),
          hasLength(1),
        );
      },
    );

    test(
      'when one line fails then the others are still stored and the failure '
      'is logged',
      () async {
        tfl.lines.insert(0, const NetworkLine(id: '1', name: '1'));
        tfl.failingLines.add('1');

        final report = await refresh();

        expect(report.failedLines, ['1']);
        expect(tfl.requested, containsAll(['73/outbound', '73/inbound']));
        expect(await shape('73', RouteDirection.outbound), isNotNull);
        expect(await shape('73', RouteDirection.inbound), isNotNull);
        expect(await shape('1', RouteDirection.outbound), isNull);
        expect(names(await endpoints.network.lines(sessionBuilder)), [
          '1',
          '73',
        ]);
        final warnings = logs.records.where(
          (r) => r.severity == LogLevel.warning && r.payload?['lineId'] == '1',
        );
        expect(warnings, hasLength(1));
        expect(warnings.single.exception, isNotNull);
      },
    );

    group('with 23 lines stored', () {
      setUp(() async {
        tfl.lines.addAll([
          const NetworkLine(id: '173', name: '173'),
          const NetworkLine(id: 'syn', name: 'SYN'),
          for (var i = 1; i <= 20; i++) NetworkLine(id: '$i', name: '$i'),
        ]);
        for (final direction in TravelDirection.values) {
          tfl.setSequence(route73(direction, lineId: '173'));
        }
        tfl.setSequence(syntheticBranching());
        await refresh();
        logs.records.clear();
      });

      test(
        'when TfL stops listing two lines then they, their shapes and stops '
        'no other line calls at are deleted',
        () async {
          tfl.lines.removeWhere((l) => l.id == '173' || l.id == 'syn');

          final report = await refresh();

          expect(report.linesPruned, 2);
          expect(report.stopsPruned, 6);
          expect(report.pruneSkipped, isFalse);
          final listed = names(await endpoints.network.lines(sessionBuilder));
          expect(listed, hasLength(21));
          expect(listed, isNot(contains('173')));
          expect(listed, isNot(contains('SYN')));
          expect(await shape('173', RouteDirection.outbound), isNull);
          expect(await shape('syn', RouteDirection.outbound), isNull);
          expect((await stopsAround(51.5015, -0.099)).stops, isEmpty);
          expect(
            (await route73Stops()).map((s) => s.naptanId).toSet(),
            fixtureStopIds(),
          );
        },
      );

      test(
        'when TfL stops listing more than a tenth of the lines then nothing '
        'is pruned and a warning is logged',
        () async {
          tfl.lines.removeWhere(
            (l) => l.id == '173' || l.id == 'syn' || l.id == '1',
          );

          final report = await refresh();

          expect(report.pruneSkipped, isTrue);
          expect(report.linesPruned, 0);
          expect(report.stopsPruned, 0);
          final listed = names(await endpoints.network.lines(sessionBuilder));
          expect(listed, containsAll(['1', '173', 'SYN']));
          expect(await shape('syn', RouteDirection.outbound), isNotNull);
          expect((await stopsAround(51.5015, -0.099)).stops, isNotEmpty);
          expect(
            logs.records.where(
              (r) =>
                  r.severity == LogLevel.warning &&
                  r.message.contains('pruning'),
            ),
            hasLength(1),
          );
        },
      );
    });
  });
}
