import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/network_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/sheet/focus_sheet_model.dart';
import 'package:bustracker_flutter/ui/common/freshness_label.dart';
import 'package:flutter/foundation.dart' show protected;
import 'package:flutter/painting.dart' show Color;

/// When a bus is due somewhere: its prediction and range.
typedef BusEta = ({DateTime earliest, DateTime expected, DateTime latest});

/// The bus due after this one at the rider's stop on the same line.
typedef NextBus = ({StopArrival arrival, int minutesBehind});

/// A GPS fix and the time on the answer it came in.
typedef BusFix = ({DateTime? recordedAt, AnswerTime answeredAt});

/// One bus, followed by the map: where it is going, how fresh its GPS is,
/// the stops ahead with when it is due at each and, opened from a stop
/// ([fromStop]), when it is due there and the next bus on its line after it.
///
/// The journey, and the stop's arrivals when there is a stop, come from
/// [ArrivalsService], polled while the sheet is open. The GPS fix is the
/// newest of the journey's and the live stream's for this plate, so the
/// age starts again the moment a fix arrives on the stream; a new fix also
/// asks for the journey and arrivals again at once, at most every
/// [refreshEvery].
class BusSheetModel extends FocusSheetModel<BusFocus>
    with ColumnLineColours<BusFocus>, LiveTimes {
  BusSheetModel({
    required this.plate,
    this.fromStop,
    ArrivalsService? arrivals,
    NetworkService? network,
    LiveService? live,
    BusPositionsProvider? buses,
    super.focus,
  }) : arrivalsService = arrivals ?? locator<ArrivalsService>(),
       _network = network ?? locator<NetworkService>(),
       liveService = live ?? locator<LiveService>(),
       _buses = buses;

  final String plate;

  /// The NaPTAN id of the stop the bus was opened from.
  final String? fromStop;

  @override
  @protected
  final ArrivalsService arrivalsService;

  @override
  @protected
  final LiveService liveService;

  final NetworkService _network;

  /// The buses the map draws, to say where this one is drawn now.
  final BusPositionsProvider? _buses;

  /// The least time between two asks for the journey made by new fixes,
  /// counting from the sheet's opening.
  static const refreshEvery = Duration(seconds: 10);

  ArrivalsFeed<BusJourney>? _journey;
  ArrivalsFeed<StopArrivals>? _stop;
  BusStop? _fromStopDetail;
  StreamSubscription<LiveUpdate>? _liveUpdates;

  /// This bus's latest fix on the live stream.
  VehicleFix? _live;

  /// When the journey was last asked for, by the opening or a new fix.
  DateTime? _lastAsked;

  @override
  BusFocus get self => BusFocus(plate, fromStop: fromStop);

  BusJourney? get journey => _journey?.value;

  /// The time on [journey].
  AnswerTime? get answeredAt => _journey?.answeredAt;

  /// Whether the journey could not be loaded and none is held.
  bool get unavailable => _journey?.value == null && _journey?.error != null;

  LiveVehicle? get vehicle => journey?.vehicle;

  /// The newest message about this bus that has a fix, the live stream's or
  /// the journey's: the later fix, and on a tie the later server time.
  VehicleFix? get _newest {
    final live = _live;
    final polled = vehicle;
    final answeredAt = this.answeredAt;
    if (polled == null || answeredAt == null) return live;
    if (live != null) {
      final later = polled.recordedAt.compareTo(live.vehicle.recordedAt);
      if (later < 0 ||
          (later == 0 &&
              !answeredAt.serverTime.isAfter(live.answeredAt.serverTime))) {
        return live;
      }
    }
    return (vehicle: polled, answeredAt: answeredAt);
  }

  /// The newest GPS fix known for this bus, or null before any answer.
  /// [BusFix.recordedAt] null means no live GPS.
  BusFix? get fix {
    final newest = _newest;
    final answeredAt = newest?.answeredAt ?? this.answeredAt;
    if (answeredAt == null) return null;
    return (recordedAt: newest?.vehicle.recordedAt, answeredAt: answeredAt);
  }

  /// How long the bus has been stuck, by the newest message about it. Null
  /// when that message does not flag it stuck, so a cleared flag shows at
  /// once, and when its fix is stale (flagged so, or older than
  /// [FreshnessLabel.staleAfter]): a bus with no fresh position is not known
  /// to be still.
  Duration? get stuckFor {
    final newest = _newest;
    final since = newest?.vehicle.stuckSince;
    if (newest == null || since == null) return null;
    final (:vehicle, :answeredAt) = newest;
    if (vehicle.flags.contains(LiveVehicleFlag.stale)) return null;
    if (answeredAt.ageOf(vehicle.recordedAt) > FreshnessLabel.staleAfter) {
      return null;
    }
    return answeredAt.ageOf(since);
  }

  /// The name of the next stop ahead, when the journey says.
  String? get nextStopName => calls.isEmpty ? null : calls.first.stopName;

  /// This bus's row in [fromStop]'s arrivals, if it is due there.
  StopArrival? get _stopRow {
    for (final arrival in _stop?.value?.arrivals ?? const <StopArrival>[]) {
      if (arrival.plate == plate) return arrival;
    }
    return null;
  }

  /// The public route name, when known.
  String? get lineName => _stopRow?.lineName ?? vehicle?.lineId.toUpperCase();

  /// The line's colour, as the map draws it, when the line is known.
  Color? get lineColour {
    final line = _stopRow?.lineId ?? vehicle?.lineId;
    return line == null ? null : colourOfLine(line);
  }

  /// Where the bus is going, when known.
  String? get destination {
    final shown = vehicle?.destination ?? _stopRow?.destination;
    if (shown != null && shown.isNotEmpty) return shown;
    final calls = journey?.calls ?? const <UpcomingCall>[];
    return calls.isEmpty ? null : calls.last.stopName;
  }

  /// Where the trip ends when it ends early.
  String? get endsAt => vehicle?.endsAt ?? journey?.endsAt;

  /// Where the bus is along its line: where the map draws it now, or else
  /// its newest fix that says, its line, direction and `s`; null until
  /// known.
  AlongRoute? get alongRoute {
    final drawn = _buses?.alongRouteNow(plate);
    if (drawn != null) return drawn;
    for (final vehicle in [_live?.vehicle, journey?.vehicle]) {
      final direction = vehicle?.direction;
      final s = vehicle?.s;
      if (vehicle != null && direction != null && s != null) {
        return (lineId: vehicle.lineId, direction: direction, s: s);
      }
    }
    return null;
  }

  /// Opens the traffic camera [cameraId] ahead; back returns to this bus.
  void openCamera(String cameraId) =>
      focus.openFrom(self, CameraFocus(cameraId, from: self));

  /// The stops ahead in calling order.
  List<UpcomingCall> get calls => journey?.calls ?? const [];

  /// The rider's stop's name and letter, e.g. "Angel Station F".
  String? get fromStopName {
    final stop = _fromStopDetail;
    if (stop != null) {
      final letter = stop.stopLetter;
      return letter == null || letter.isEmpty
          ? stop.name
          : '${stop.name} $letter';
    }
    for (final call in calls) {
      if (call.naptanId == fromStop) return call.stopName;
    }
    return null;
  }

  /// When the bus is due at [fromStop], from its own predictions or else
  /// the stop's, with the time on that answer.
  ({BusEta eta, AnswerTime answeredAt})? get toYourStop {
    final stopId = fromStop;
    final journeyAt = answeredAt;
    if (stopId == null) return null;
    if (journeyAt != null) {
      for (final call in calls) {
        if (call.naptanId == stopId) {
          return (
            eta: (
              earliest: call.earliest,
              expected: call.expectedArrival,
              latest: call.latest,
            ),
            answeredAt: journeyAt,
          );
        }
      }
    }
    final row = _stopRow;
    final stopAt = _stop?.answeredAt;
    if (row == null || stopAt == null) return null;
    return (
      eta: (
        earliest: row.earliest,
        expected: row.expectedArrival,
        latest: row.latest,
      ),
      answeredAt: stopAt,
    );
  }

  /// The next bus on this line due at [fromStop] after this one.
  NextBus? get nextBus {
    final mine = toYourStop?.eta.expected;
    final line = (_stopRow?.lineId ?? vehicle?.lineId)?.toLowerCase();
    if (mine == null || line == null) return null;
    for (final arrival in _stop?.value?.arrivals ?? const <StopArrival>[]) {
      if (arrival.plate == plate ||
          arrival.lineId.toLowerCase() != line ||
          !arrival.expectedArrival.isAfter(mine)) {
        continue;
      }
      final behind = arrival.expectedArrival.difference(mine);
      return (arrival: arrival, minutesBehind: (behind.inSeconds / 60).round());
    }
    return null;
  }

  void onReady() {
    followColumns();
    followConnection();
    _liveUpdates = liveService.updates.listen(_onLiveUpdate);
    _lastAsked = clock.now();
    _journey = arrivalsService.watchBus(plate)..addListener(notifyListeners);
    final stopId = fromStop;
    if (stopId != null) {
      _stop = arrivalsService.watchStop(stopId)..addListener(notifyListeners);
      unawaited(_loadStop(stopId));
    }
  }

  /// Takes this bus's fix from a live message, if it has one; a newer fix
  /// than any known asks for the journey and arrivals again.
  void _onLiveUpdate(LiveUpdate update) {
    LiveVehicle? mine;
    for (final vehicle in update.vehicles) {
      if (vehicle.plate == plate) {
        mine = vehicle;
        break;
      }
    }
    if (mine == null) return;
    final known = fix?.recordedAt;
    final isNew = known == null || mine.recordedAt.isAfter(known);
    _live = (
      vehicle: mine,
      answeredAt: AnswerTime(update.serverTime, clock),
    );
    if (isNew) _askAgain();
    notifyListeners();
  }

  /// Asks for the journey and the stop's arrivals now, unless they were
  /// asked for within [refreshEvery].
  void _askAgain() {
    final now = clock.now();
    final last = _lastAsked;
    if (last != null && now.difference(last) < refreshEvery) return;
    _lastAsked = now;
    _journey?.refresh();
    _stop?.refresh();
  }

  Future<void> _loadStop(String naptanId) async {
    StopDetail? detail;
    try {
      detail = await _network.stop(naptanId);
    } on Object {
      return;
    }
    if (disposed || detail == null) return;
    _fromStopDetail = detail.stop;
    notifyListeners();
  }

  /// Follows the next bus instead, keeping the rider's stop.
  void openNext() {
    final next = nextBus;
    if (next == null) return;
    focus.replaceFrom(self, BusFocus(next.arrival.plate, fromStop: fromStop));
  }

  @override
  void dispose() {
    unawaited(_liveUpdates?.cancel());
    _journey?.removeListener(notifyListeners);
    _journey?.close();
    _stop?.removeListener(notifyListeners);
    _stop?.close();
    super.dispose();
  }
}
