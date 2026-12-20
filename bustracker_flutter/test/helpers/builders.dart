import 'package:bustracker_client/bustracker_client.dart';
import 'package:latlong2/latlong.dart';

import 'fake_network_endpoint.dart';

/// The point [metres] due north of [from].
LatLng north(LatLng from, double metres) =>
    LatLng(from.latitude + metres / 111195, from.longitude);

/// A bus as the server sends it: on line [lineId] at [at], its fix taken
/// at [recordedAt]. With [stuckSince] it is flagged stuck since then.
LiveVehicle liveBus(
  String plate, {
  required LatLng at,
  required DateTime recordedAt,
  String lineId = '73',
  RouteDirection? direction = RouteDirection.outbound,
  double? s,
  double? v,
  List<LiveVehicleFlag> flags = const [],
  String? destination,
  String? endsAt,
  DateTime? stuckSince,
}) => LiveVehicle(
  plate: plate,
  lineId: lineId,
  direction: direction,
  lat: at.latitude,
  lon: at.longitude,
  s: s,
  v: v,
  recordedAt: recordedAt,
  flags: [
    ...flags,
    if (stuckSince != null && !flags.contains(LiveVehicleFlag.stuck))
      LiveVehicleFlag.stuck,
  ],
  destination: destination,
  endsAt: endsAt,
  stuckSince: stuckSince,
);

/// A disruption on line [lineId], named [lineName] (the id in capitals by
/// default), as the line status feed reports it.
LineDisruption lineDisruption(
  String lineId, {
  String? lineName,
  String severity = 'Minor Delays',
  String? reason,
  bool diverted = false,
  DateTime? validFrom,
  DateTime? validTo,
}) => LineDisruption(
  lineId: lineId,
  lineName: lineName ?? lineId.toUpperCase(),
  severity: severity,
  reason: reason,
  diverted: diverted,
  validFrom: validFrom,
  validTo: validTo,
);

/// A live update holding every bus in view: [vehicles].
LiveUpdate snapshot(DateTime serverTime, List<LiveVehicle> vehicles) =>
    LiveUpdate(
      serverTime: serverTime,
      isSnapshot: true,
      vehicles: vehicles,
      removed: const [],
      truncated: false,
    );

/// A live update holding only what changed: [vehicles] new or moved, the
/// plates in [removed] gone.
LiveUpdate delta(
  DateTime serverTime, {
  List<LiveVehicle> vehicles = const [],
  List<String> removed = const [],
}) => LiveUpdate(
  serverTime: serverTime,
  isSnapshot: false,
  vehicles: vehicles,
  removed: removed,
  truncated: false,
);

/// Bus [plate] due at a stop [due] after [now] on trip `trip-<plate>`, no
/// sooner than [before] earlier and no later than [after] later. The line's
/// name is [lineId] in capitals unless [lineName] is given.
StopArrival arrival(
  String plate,
  DateTime now, {
  required Duration due,
  String lineId = '73',
  String? lineName,
  String destination = 'Oxford Circus',
  Duration before = const Duration(seconds: 15),
  Duration after = const Duration(seconds: 30),
  LiveVehicle? vehicle,
  int? stopsAway,
  double? metresAway,
}) => StopArrival(
  lineId: lineId,
  lineName: lineName ?? lineId.toUpperCase(),
  direction: RouteDirection.outbound,
  destination: destination,
  plate: plate,
  tripId: 'trip-$plate',
  expectedArrival: now.add(due),
  earliest: now.add(due - before),
  latest: now.add(due + after),
  vehicle: vehicle,
  stopsAway: stopsAway,
  metresAway: metresAway,
);

/// A bus due at the stop [naptanId], called [stopName], [due] after [now],
/// no sooner than [before] earlier and no later than [after] later.
UpcomingCall upcomingCall(
  String naptanId,
  String stopName,
  DateTime now,
  Duration due, {
  Duration before = const Duration(minutes: 1),
  Duration after = const Duration(minutes: 2),
}) => UpcomingCall(
  naptanId: naptanId,
  stopName: stopName,
  expectedArrival: now.add(due),
  earliest: now.add(due - before),
  latest: now.add(due + after),
);

/// A bus's journey as predicted at [now]: where it is, if known, and the
/// stops ahead of it.
BusJourney busJourney(
  DateTime now, {
  LiveVehicle? vehicle,
  List<UpcomingCall> calls = const [],
  String? endsAt,
}) => BusJourney(
  serverTime: now,
  predictionsAt: now,
  vehicle: vehicle,
  calls: calls,
  endsAt: endsAt,
);

/// A stop at [at], called `Stop <naptanId>` unless [name] is given.
BusStop busStop(String naptanId, LatLng at, {String? name}) => BusStop(
  naptanId: naptanId,
  name: name ?? 'Stop $naptanId',
  lat: at.latitude,
  lon: at.longitude,
  updatedAt: FakeNetworkEndpoint.updatedAt,
);

/// Line [lineId]'s route in [direction], through [points] in order.
RouteShape routeShape(
  String lineId,
  List<LatLng> points, {
  RouteDirection direction = RouteDirection.outbound,
  String version = 'v1',
  List<String> stopNaptanIds = const [],
}) => RouteShape(
  lineId: lineId,
  direction: direction,
  points: [
    for (final point in points) ...[point.latitude, point.longitude],
  ],
  stopNaptanIds: stopNaptanIds,
  version: version,
  updatedAt: FakeNetworkEndpoint.updatedAt,
);
