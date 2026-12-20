import 'dart:math';

import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/features/network/network_refresher.dart';
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart' show Session;

import 'fake_network_source.dart';

/// Letters unique to this run, so rows seeded here never meet another
/// suite's on the shared test database, and a search for the token finds
/// only what a test seeded. Letters only: route names split into a letter
/// prefix and a number.
final String runToken = String.fromCharCodes(
  List.generate(8, (_) => 0x61 + Random.secure().nextInt(26)),
);

/// Makes the next network lookup read the tables again, so rows a test has
/// just seeded are seen.
void useFreshNetworkIndex() {
  NetworkIndex.shared = NetworkIndex(recheckEvery: Duration.zero);
}

/// A line whose id is `<token><suffix>` and whose public name is the same
/// in upper case, e.g. `abcdefgh73` and `ABCDEFGH73`.
Future<BusLine> seedLine(Session session, String suffix) async {
  final id = '$runToken$suffix';
  return BusLine.db.insertRow(
    session,
    BusLine(
      lineId: id,
      name: id.toUpperCase(),
      updatedAt: DateTime.now().toUtc(),
    ),
  );
}

/// A stop with id `<TOKEN>-<idSuffix>`.
Future<BusStop> seedStop(
  Session session, {
  required String idSuffix,
  required String name,
  double lat = 51.5,
  double lon = -0.1,
}) async {
  final id = '${runToken.toUpperCase()}-$idSuffix';
  return BusStop.db.insertRow(
    session,
    BusStop(
      naptanId: id,
      name: name,
      lat: lat,
      lon: lon,
      updatedAt: DateTime.now().toUtc(),
    ),
  );
}

/// Several stops in one insert, ids `<TOKEN>-<prefix><n>`.
Future<List<BusStop>> seedStops(
  Session session, {
  required String idPrefix,
  required List<({String name, double lat, double lon})> stops,
}) {
  final now = DateTime.now().toUtc();
  return BusStop.db.insert(session, [
    for (var i = 0; i < stops.length; i++)
      BusStop(
        naptanId: '${runToken.toUpperCase()}-$idPrefix$i',
        name: stops[i].name,
        lat: stops[i].lat,
        lon: stops[i].lon,
        updatedAt: now,
      ),
  ]);
}

/// A stored route of [lineId] calling at [stopNaptanIds], so those stops
/// list the line's name.
Future<void> seedRoute(
  Session session,
  String lineId,
  List<String> stopNaptanIds, {
  RouteDirection direction = RouteDirection.outbound,
}) async {
  await RouteShape.db.insertRow(
    session,
    RouteShape(
      lineId: lineId,
      direction: direction,
      points: const [],
      stopNaptanIds: stopNaptanIds,
      version: 'test',
      updatedAt: DateTime.now().toUtc(),
    ),
  );
}

/// Stores the network [source] holds, route 73 as recorded by default, as
/// a refresh would.
Future<void> seedNetwork(Session session, [NetworkSource? source]) async {
  await NetworkRefresher(source ?? FakeNetworkSource()).refresh(session);
}

/// The stored shape of [lineId] in [direction], which must exist.
Future<RouteShape> storedShape(
  Session session,
  String lineId,
  RouteDirection direction,
) async => (await RouteShape.db.findFirstRow(
  session,
  where: (t) => t.lineId.equals(lineId) & t.direction.equals(direction),
))!;
