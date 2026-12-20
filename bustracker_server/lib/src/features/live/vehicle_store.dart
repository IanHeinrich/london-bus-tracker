import 'package:bustracker_core/bustracker_core.dart'
    as core
    show RouteDirection;
import 'package:bustracker_core/bustracker_core.dart'
    show
        FlagThresholds,
        TrackedFix,
        VehicleFlag,
        VehicleTracker,
        endsEarlyStopIndex,
        stuckAllowedAt;
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/feeds/bods/vehicle_position_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';
import 'package:serverpod_logger_plus/serverpod_logger_plus.dart';

import 'route_line_cache.dart';

/// What one ingest did, for the poller's log line.
class IngestReport {
  /// Fixes in the batch.
  int received = 0;

  /// Fixes taken by a tracker.
  int accepted = 0;

  /// Fixes dropped for being older than [VehicleStore.maxFixAge]: mostly
  /// parked buses with fixes hours old.
  int tooOld = 0;

  /// Fixes dropped for being more than [VehicleStore.maxFutureSkew] ahead
  /// of the server's clock.
  int fromFuture = 0;

  /// Fixes dropped because the vehicle's latest fix had the same (or a
  /// later) recorded time: the feed repeats a fix until the next arrives.
  int repeated = 0;

  /// Fixes skipped because tracking them threw; each is logged.
  int failed = 0;

  /// Vehicles held after the ingest.
  int vehicles = 0;

  Map<String, Object> toLogPayload() => {
    'received': received,
    'accepted': accepted,
    'tooOld': tooOld,
    'fromFuture': fromFuture,
    'repeated': repeated,
    'failed': failed,
    'vehicles': vehicles,
  };
}

/// Every live vehicle, in memory only: plate to [VehicleTracker].
///
/// Whether a trip ends early is decided at ingest, for each fix taken, from
/// the fix's `DestinationRef` and the stops of the direction it matched in
/// the [NetworkIndex]; it stands until the vehicle's next fix.
///
/// Live state is rebuilt within one poll after a restart, so it is never
/// persisted, and is per process (see `PollerLease`).
class VehicleStore {
  VehicleStore(
    this._clock, {
    this.maxFixAge = const Duration(seconds: 150),
    this.maxFutureSkew = const Duration(seconds: 10),
    this.forgetAfter = const Duration(minutes: 10),
    this.thresholds = const FlagThresholds(),
    NetworkIndex? network,
  }) : _network = network;

  final DateTime Function() _clock;

  /// Fixes older than this at ingest are dropped. Over half the feed's rows
  /// are parked buses with fixes hours old.
  final Duration maxFixAge;

  /// Fixes recorded further ahead of the server's clock than this are
  /// dropped. Accepting one would freeze its vehicle: every later, correct
  /// fix would look older, and it would never go stale.
  final Duration maxFutureSkew;

  /// A vehicle whose latest fix is older than this is forgotten.
  final Duration forgetAfter;

  /// The thresholds the trackers flag with.
  final FlagThresholds thresholds;

  final Map<String, _Vehicle> _vehicles = {};
  final RouteLineCache _lines = RouteLineCache();
  DateTime? _lastAcceptedAt;

  /// When an ingest last took a new fix; null before the first.
  DateTime? get lastAcceptedAt => _lastAcceptedAt;

  /// The index stops come from; [NetworkIndex.shared] when not given, read
  /// at each ingest so a test's replacement is seen.
  final NetworkIndex? _network;

  /// Feeds [batch] to the vehicles' trackers, matching each fix against its
  /// line's stored shapes.
  ///
  /// A fix whose tracking throws is logged and skipped, and its vehicle
  /// forgotten so the next fix starts afresh; the rest of the batch goes on.
  Future<IngestReport> ingest(Session session, VehicleBatch batch) async {
    final now = _clock();
    final report = IngestReport()..received = batch.fixes.length;
    final fresh = <VehicleFix>[];
    for (final fix in batch.fixes) {
      final age = now.difference(fix.recordedAt);
      if (age > maxFixAge) {
        report.tooOld++;
      } else if (-age > maxFutureSkew) {
        report.fromFuture++;
      } else {
        fresh.add(fix);
      }
    }

    final lines = await _lines.linesFor(session, {
      for (final fix in fresh) fix.lineId,
    });
    final network = fresh.isEmpty ? null : await _networkFor(session);
    for (final fix in fresh) {
      final known = _vehicles[fix.plate];
      final tracker = known?.tracker ?? VehicleTracker(thresholds: thresholds);
      final bool accepted;
      try {
        accepted = tracker.observe(
          TrackedFix(
            recordedAt: fix.recordedAt,
            position: fix.position,
            lineId: fix.lineId,
            directionHint: fix.direction,
            bearing: fix.bearing,
          ),
          lines[fix.lineId] ?? const {},
        );
      } catch (e, stackTrace) {
        // Any Object: one vehicle's bad fix or a matching bug must not stop
        // the batch, or the poll, for every other bus.
        report.failed++;
        _vehicles.remove(fix.plate);
        await session.logger.warning(
          'Live vehicle fix skipped: tracking it failed',
          exception: e,
          stackTrace: stackTrace,
          payload: {'plate': fix.plate, 'lineId': fix.lineId},
        );
        continue;
      }
      if (!accepted) {
        report.repeated++;
        continue;
      }
      report.accepted++;
      final vehicle = known ?? (_vehicles[fix.plate] = _Vehicle(tracker, fix));
      vehicle.fix = fix;
      if (network != null) {
        await _applyRouteRules(session, network, vehicle);
      }
    }

    if (report.accepted > 0) _lastAcceptedAt = now;
    _forgetOlderThan(now);
    report.vehicles = _vehicles.length;
    return report;
  }

  /// Every vehicle as the app sees it at [now], forgetting any not seen
  /// for [forgetAfter] first. With [lineId] (as the store keys lines, e.g.
  /// `n73`), only that line's.
  List<LiveVehicle> liveVehicles(DateTime now, {String? lineId}) {
    _forgetOlderThan(now);
    return [
      for (final MapEntry(key: plate, value: vehicle) in _vehicles.entries)
        if (lineId == null || vehicle.fix.lineId == lineId)
          _live(plate, vehicle, now),
    ];
  }

  /// The network index, or null, logged, when it cannot be read: trips are
  /// then left as they were until the next ingest.
  Future<NetworkSnapshot?> _networkFor(Session session) async {
    try {
      return await (_network ?? NetworkIndex.shared).current(session);
    } on Exception catch (e, stackTrace) {
      await session.logger.warning(
        'Live ingest left ends-early and the stuck place rule as they were: '
        'the network index failed',
        exception: e,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  /// Judges [vehicle] at its latest fix by the rules that need the stored
  /// route of its matched direction: where its trip ends early, and whether
  /// it may be shown stuck. Neither, when it matches no stored route.
  Future<void> _applyRouteRules(
    Session session,
    NetworkSnapshot network,
    _Vehicle vehicle,
  ) async {
    final match = vehicle.tracker.match;
    final route = match == null
        ? null
        : network.route(vehicle.fix.lineId, _direction(match.direction));
    if (match == null || route == null) {
      vehicle
        ..endsAt = null
        ..stuckAllowed = false;
      return;
    }
    vehicle.endsAt = await _ruleOr(
      null,
      session,
      vehicle.fix,
      'ends-early',
      () => _endsAt(network, route, vehicle, matchedS: match.s),
    );
    vehicle.stuckAllowed = await _ruleOr(
      false,
      session,
      vehicle.fix,
      'stuck',
      () => _stuckAllowed(route, vehicle.tracker),
    );
  }

  /// What [rule] says about [fix]; [fallback], logged under [name], when it
  /// throws.
  Future<T> _ruleOr<T>(
    T fallback,
    Session session,
    VehicleFix fix,
    String name,
    T Function() rule,
  ) async {
    try {
      return rule();
    } catch (e, stackTrace) {
      // Any Object: a geometry bug on one route must not stop the batch.
      await session.logger.warning(
        'Live vehicle $name skipped: the rule failed',
        exception: e,
        stackTrace: stackTrace,
        payload: {'plate': fix.plate, 'lineId': fix.lineId},
      );
      return fallback;
    }
  }

  /// The name of the stop on [route] where [vehicle]'s trip ends early, or
  /// null when it does not, or cannot be told: no `DestinationRef`, or no
  /// termini stored for the route yet (every timetabled short route would
  /// look like ending early).
  String? _endsAt(
    NetworkSnapshot network,
    IndexedRoute route,
    _Vehicle vehicle, {
    required double matchedS,
  }) {
    final destinationRef = vehicle.fix.destinationRef;
    final termini = route.terminusNaptanIds;
    if (destinationRef == null || termini == null) return null;
    final index = endsEarlyStopIndex(
      stopNaptanIds: route.stopNaptanIds,
      stopS: route.stopS,
      busS: vehicle.tracker.s ?? matchedS,
      destinationRef: destinationRef,
      terminusNaptanIds: termini,
      thresholds: thresholds,
    );
    if (index == null) return null;
    final naptanId = route.stopNaptanIds[index];
    return network.stop(naptanId)?.name ?? naptanId;
  }

  /// Whether [tracker]'s bus may be shown stuck where it stands on [route],
  /// by `stuckAllowedAt`; false when it is off route.
  bool _stuckAllowed(IndexedRoute route, VehicleTracker tracker) {
    final line = tracker.line;
    final s = tracker.s;
    if (line == null || s == null) return false;
    return stuckAllowedAt(
      s: s,
      lineLength: line.length,
      stopS: route.stopS,
      thresholds: thresholds,
    );
  }

  void _forgetOlderThan(DateTime now) => _vehicles.removeWhere(
    (_, v) => now.difference(v.fix.recordedAt) > forgetAfter,
  );
}

class _Vehicle {
  _Vehicle(this.tracker, this.fix);

  final VehicleTracker tracker;

  /// The feed's latest accepted fix, for the fields the tracker does not
  /// keep.
  VehicleFix fix;

  /// The name of the stop where the trip ends early, as of [fix]; null
  /// when it does not.
  String? endsAt;

  /// Whether the bus may be shown stuck where it stood at [fix].
  bool stuckAllowed = false;
}

LiveVehicle _live(String plate, _Vehicle vehicle, DateTime now) {
  final tracker = vehicle.tracker;
  final fix = vehicle.fix;
  final position = tracker.position ?? fix.position;
  final direction = tracker.direction;
  final flags = {
    for (final flag in tracker.flagsAt(now))
      if (flag != VehicleFlag.stuck || vehicle.stuckAllowed) flag,
    if (vehicle.endsAt != null) VehicleFlag.endsEarly,
  };
  return LiveVehicle(
    plate: plate,
    lineId: fix.lineId,
    direction: direction == null ? null : _direction(direction),
    lat: position.lat,
    lon: position.lon,
    s: tracker.s,
    v: tracker.speed,
    heading: tracker.headingDegrees,
    recordedAt: fix.recordedAt,
    flags: [
      for (final flag in flags)
        switch (flag) {
          VehicleFlag.stale => LiveVehicleFlag.stale,
          VehicleFlag.offRoute => LiveVehicleFlag.offRoute,
          VehicleFlag.endsEarly => LiveVehicleFlag.endsEarly,
          VehicleFlag.stuck => LiveVehicleFlag.stuck,
        },
    ],
    destination: fix.destinationName,
    endsAt: vehicle.endsAt,
    stuckSince: flags.contains(VehicleFlag.stuck) ? tracker.stuckSince : null,
  );
}

RouteDirection _direction(core.RouteDirection direction) => switch (direction) {
  core.RouteDirection.outbound => RouteDirection.outbound,
  core.RouteDirection.inbound => RouteDirection.inbound,
};
