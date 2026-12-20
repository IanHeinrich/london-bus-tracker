import 'dart:async';
import 'dart:convert';

import 'package:bustracker_server/src/common/background_refresh.dart';
import 'package:bustracker_server/src/common/content_hash.dart';
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';
import 'package:serverpod_logger_plus/serverpod_logger_plus.dart';

import 'branch_choice.dart';
import 'network_index.dart';

/// What one refresh did, for the log line that closes it.
class NetworkRefreshReport {
  NetworkRefreshReport({required this.lines});

  /// Lines the source listed.
  final int lines;

  /// Shapes inserted or whose version changed, counted once committed.
  int shapesChanged = 0;

  /// Shapes fetched and found identical to the stored one.
  int shapesUnchanged = 0;

  /// Line ids skipped because fetching or storing them failed.
  final List<String> failedLines = [];

  /// Lines (with their shapes) deleted because the source no longer lists
  /// them.
  int linesPruned = 0;

  /// Stops deleted because no stored shape calls at them any more.
  int stopsPruned = 0;

  /// Whether a pruning step was skipped by the safety brake.
  bool pruneSkipped = false;

  Map<String, Object> toLogPayload() => {
    'lines': lines,
    'shapesChanged': shapesChanged,
    'shapesUnchanged': shapesUnchanged,
    'failedLines': failedLines,
    'linesPruned': linesPruned,
    'stopsPruned': stopsPruned,
    'pruneSkipped': pruneSkipped,
  };
}

/// Copies the static network from a [NetworkSource] into the database.
///
/// Idempotent: a row is written only when its content differs, so a second
/// run over the same data changes nothing, `updatedAt` and shape versions
/// included. One line failing is logged and skipped; its stored shapes stay
/// as they were. After a non-empty line list, lines no longer listed and
/// stops no longer on any shape are deleted, unless that would remove more
/// than [maxPruneFraction] of either in one run. Each shape's
/// `terminusNaptanIds` are kept up to date without touching its version.
/// The [NetworkIndex] is invalidated after each run.
class NetworkRefresher {
  NetworkRefresher(this._source);

  final NetworkSource _source;

  /// The most of the stored lines, or stops, one run may delete. More than
  /// this looks like a feed fault rather than a timetable change.
  static const double maxPruneFraction = 0.1;

  static final SingleRun<NetworkRefreshReport> _run = SingleRun(
    whenDone: () => NetworkIndex.shared.invalidate(),
  );

  /// Runs one refresh, or joins the one already running in this process.
  ///
  /// Throws only if the line list itself cannot be read.
  Future<NetworkRefreshReport> refresh(Session session) =>
      _run(() => _refresh(session));

  Future<NetworkRefreshReport> _refresh(Session session) async {
    final lines = await _source.busLines();
    final report = NetworkRefreshReport(lines: lines.length);
    await _upsertLines(session, lines);

    for (final line in lines) {
      try {
        final shapes = <(RouteSequence, BranchChoice)>[];
        for (final direction in TravelDirection.values) {
          final sequence = await _source.routeSequence(line.id, direction);
          final chosen = await _choose(session, sequence);
          if (chosen != null) shapes.add((sequence, chosen));
        }
        var changed = 0;
        var unchanged = 0;
        await session.db.transaction((transaction) async {
          for (final (sequence, chosen) in shapes) {
            if (await _store(session, sequence, chosen, transaction)) {
              changed++;
            } else {
              unchanged++;
            }
          }
        });
        report.shapesChanged += changed;
        report.shapesUnchanged += unchanged;
      } on TimeoutException {
        // The refresh's deadline (see `runNetworkRefresh`): the whole run
        // stops here, rather than failing every line left one by one.
        rethrow;
      } on Exception catch (e) {
        report.failedLines.add(line.id);
        await session.logger.warning(
          'Network refresh skipped a line',
          exception: e,
          payload: {'lineId': line.id},
        );
      }
    }

    if (lines.isNotEmpty) {
      await _prune(session, {for (final l in lines) l.id}, report);
    }
    return report;
  }

  Future<void> _upsertLines(Session session, List<NetworkLine> lines) async {
    final now = DateTime.now().toUtc();
    final stored = {
      for (final row in await BusLine.db.find(session)) row.lineId: row,
    };
    final inserts = <BusLine>[];
    final updates = <BusLine>[];
    for (final line in {for (final l in lines) l.id: l}.values) {
      final existing = stored[line.id];
      if (existing == null) {
        inserts.add(BusLine(lineId: line.id, name: line.name, updatedAt: now));
      } else if (existing.name != line.name) {
        updates.add(existing.copyWith(name: line.name, updatedAt: now));
      }
    }
    if (inserts.isNotEmpty) await BusLine.db.insert(session, inserts);
    if (updates.isNotEmpty) await BusLine.db.update(session, updates);
  }

  /// The branch of [sequence] to store ([chooseBranch]), logging what was
  /// left out; null when the feed had nothing for this direction.
  Future<BranchChoice?> _choose(Session session, RouteSequence sequence) async {
    final choice = chooseBranch(sequence);
    final logPayload = {
      'lineId': sequence.lineId,
      'direction': sequence.direction.name,
    };
    if (choice.isEmpty) {
      await session.logger.info(
        'Network refresh found no route for a direction',
        payload: logPayload,
      );
      return null;
    }
    if (sequence.orderedRoutes.length > 1 || sequence.lineStrings.length > 1) {
      await session.logger.info(
        'Branching route: kept the longest branch',
        payload: {
          ...logPayload,
          'branchStops': [
            for (final r in sequence.orderedRoutes) r.naptanIds.length,
          ],
          'keptStops': choice.stops.length,
          'lineStringPoints': [
            for (final l in sequence.lineStrings) l.length,
          ],
          'lineStringStopsOnLine': choice.stopsOnLine,
          'keptLineString': choice.keptLine,
        },
      );
    }
    if (choice.missingStops > 0) {
      await session.logger.warning(
        'Route lists stops the feed gave no details for; left them out',
        payload: {...logPayload, 'missingStops': choice.missingStops},
      );
    }
    return choice;
  }

  /// Stores [chosen], and the direction's termini. Returns whether the
  /// stored shape changed; termini alone changing does not count.
  Future<bool> _store(
    Session session,
    RouteSequence sequence,
    BranchChoice chosen,
    Transaction transaction,
  ) async {
    await _upsertStops(session, chosen.stops, transaction);

    final flat = [
      for (final p in chosen.points) ...[p.lat, p.lon],
    ];
    final stopIds = [for (final s in chosen.stops) s.naptanId];
    final version = routeShapeVersion(flat, stopIds);
    final termini = _termini(sequence);
    final direction = RouteDirection.values.byName(sequence.direction.name);
    final existing = await RouteShape.db.findFirstRow(
      session,
      where: (t) =>
          t.lineId.equals(sequence.lineId) & t.direction.equals(direction),
      transaction: transaction,
    );
    final now = DateTime.now().toUtc();
    if (existing == null) {
      await RouteShape.db.insertRow(
        session,
        RouteShape(
          lineId: sequence.lineId,
          direction: direction,
          points: flat,
          stopNaptanIds: stopIds,
          version: version,
          updatedAt: now,
          terminusNaptanIds: termini,
        ),
        transaction: transaction,
      );
      return true;
    }
    final sameTermini = _sameIds(existing.terminusNaptanIds, termini);
    if (existing.version == version) {
      if (!sameTermini) {
        await RouteShape.db.updateRow(
          session,
          existing.copyWith(terminusNaptanIds: termini),
          transaction: transaction,
        );
      }
      return false;
    }
    await RouteShape.db.updateRow(
      session,
      existing.copyWith(
        points: flat,
        stopNaptanIds: stopIds,
        version: version,
        updatedAt: now,
        terminusNaptanIds: termini,
      ),
      transaction: transaction,
    );
    return true;
  }

  /// The last stop of each `Regular` ordered route of [sequence], each
  /// once, in feed order.
  static List<String> _termini(RouteSequence sequence) => {
    for (final route in sequence.orderedRoutes)
      if (route.serviceType == 'Regular' && route.naptanIds.isNotEmpty)
        route.naptanIds.last,
  }.toList();

  Future<void> _upsertStops(
    Session session,
    List<SequenceStop> stops,
    Transaction transaction,
  ) async {
    if (stops.isEmpty) return;
    final byId = {for (final s in stops) s.naptanId: s};
    final stored = {
      for (final row in await BusStop.db.find(
        session,
        where: (t) => t.naptanId.inSet(byId.keys.toSet()),
        transaction: transaction,
      ))
        row.naptanId: row,
    };
    final now = DateTime.now().toUtc();
    final inserts = <BusStop>[];
    final updates = <BusStop>[];
    for (final stop in byId.values) {
      final existing = stored[stop.naptanId];
      if (existing == null) {
        inserts.add(
          BusStop(
            naptanId: stop.naptanId,
            name: stop.name,
            stopLetter: stop.stopLetter,
            towards: stop.towards,
            lat: stop.position.lat,
            lon: stop.position.lon,
            updatedAt: now,
          ),
        );
      } else if (existing.name != stop.name ||
          existing.stopLetter != stop.stopLetter ||
          existing.towards != stop.towards ||
          existing.lat != stop.position.lat ||
          existing.lon != stop.position.lon) {
        updates.add(
          existing.copyWith(
            name: stop.name,
            stopLetter: stop.stopLetter,
            towards: stop.towards,
            lat: stop.position.lat,
            lon: stop.position.lon,
            updatedAt: now,
          ),
        );
      }
    }
    if (inserts.isNotEmpty) {
      await BusStop.db.insert(session, inserts, transaction: transaction);
    }
    if (updates.isNotEmpty) {
      await BusStop.db.update(session, updates, transaction: transaction);
    }
  }

  /// Deletes lines the source no longer lists, with their shapes, then stops
  /// no stored shape calls at. Each step is skipped, with a warning, if it
  /// would delete more than [maxPruneFraction] of its table.
  Future<void> _prune(
    Session session,
    Set<String> listed,
    NetworkRefreshReport report,
  ) async {
    final stored = await BusLine.db.find(session);
    final gone = [
      for (final line in stored)
        if (!listed.contains(line.lineId)) line,
    ];
    if (gone.length > stored.length * maxPruneFraction) {
      report.pruneSkipped = true;
      await session.logger.warning(
        'Network refresh skipped pruning lines: too many would go',
        payload: {'wouldPrune': gone.length, 'stored': stored.length},
      );
      return;
    }

    var stopsPruned = 0;
    var stopsSkipped = false;
    var stopsWouldPrune = 0;
    var stopsStored = 0;
    await session.db.transaction((transaction) async {
      if (gone.isNotEmpty) {
        final goneIds = {for (final line in gone) line.lineId};
        await RouteShape.db.deleteWhere(
          session,
          where: (t) => t.lineId.inSet(goneIds),
          transaction: transaction,
        );
        await BusLine.db.delete(session, gone, transaction: transaction);
      }
      final unreferenced = await session.db.unsafeQuery(
        'SELECT COUNT(*) FROM bus_stop WHERE $_unreferencedStop',
        transaction: transaction,
      );
      stopsWouldPrune = unreferenced.first.first as int;
      if (stopsWouldPrune == 0) return;
      stopsStored = await BusStop.db.count(session, transaction: transaction);
      if (stopsWouldPrune > stopsStored * maxPruneFraction) {
        stopsSkipped = true;
        return;
      }
      stopsPruned = await session.db.unsafeExecute(
        'DELETE FROM bus_stop WHERE $_unreferencedStop',
        transaction: transaction,
      );
    });
    report.linesPruned = gone.length;
    report.stopsPruned = stopsPruned;
    if (stopsSkipped) {
      report.pruneSkipped = true;
      await session.logger.warning(
        'Network refresh skipped pruning stops: too many would go',
        payload: {'wouldPrune': stopsWouldPrune, 'stored': stopsStored},
      );
    }
  }
}

/// A stop no stored shape calls at.
const String _unreferencedStop =
    '"naptanId" NOT IN '
    '(SELECT json_array_elements_text("stopNaptanIds") FROM route_shape)';

bool _sameIds(List<String>? a, List<String> b) {
  if (a == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A content hash of a shape: [fnv1a64Hex] over its canonical JSON.
String routeShapeVersion(List<double> points, List<String> stopNaptanIds) =>
    fnv1a64Hex(jsonEncode([points, stopNaptanIds]));
