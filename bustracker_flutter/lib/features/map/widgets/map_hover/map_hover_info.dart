import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/views/map/focus_loader.dart';
import 'package:bustracker_flutter/features/map/views/map/map_focus_drawing.dart';
import 'package:bustracker_flutter/features/map/widgets/map_hover/map_hover_card.dart';
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;

/// What the map's hover card shows for the bus, stop or traffic camera
/// under the pointer, as the map draws it.
class MapHoverInfo {
  MapHoverInfo({
    required MapFocusDrawing drawing,
    required FocusLoader loaded,
    required LiveService live,
    required ArrivalsService arrivals,
    required TrafficCameraService cameras,
    required BusPositionsProvider buses,
    required bool Function() reconnecting,
  }) : _drawing = drawing,
       _loaded = loaded,
       _live = live,
       _arrivals = arrivals,
       _cameras = cameras,
       _buses = buses,
       _reconnecting = reconnecting;

  final MapFocusDrawing _drawing;
  final FocusLoader _loaded;
  final LiveService _live;
  final ArrivalsService _arrivals;
  final TrafficCameraService _cameras;
  final BusPositionsProvider _buses;
  final bool Function() _reconnecting;

  /// Tells a hover card that what [busInfo] and [stopInfo] answer may have
  /// changed: a live message, the stream reconnecting or back, a line's
  /// stops loaded, a new focus. Rebuilds nothing else.
  Listenable get changes => _changes;
  final _changes = ValueNotifier<int>(0);

  void changed() => _changes.value++;

  /// The time on the latest live message, for a bus's GPS age.
  AnswerTime? _liveAt;

  /// The live message [update] has arrived.
  void liveMessage(LiveUpdate update) {
    _liveAt = AnswerTime(update.serverTime, _arrivals.clock);
    changed();
  }

  /// The traffic camera [cameraId] as the map shows it; null when it is
  /// not in the list.
  TrafficCamera? cameraOf(String cameraId) => _cameras.byId(cameraId);

  /// The stop [naptanId] as the map draws it: the focused stop, a route's
  /// dot or a stop on Nearby; null when the map does not show it.
  BusStop? stopOf(String naptanId) {
    final selected = _drawing.selectedStop;
    if (selected?.naptanId == naptanId) return selected;
    for (final stop in _drawing.stopDots) {
      if (stop.naptanId == naptanId) return stop;
    }
    for (final stop in _drawing.mapStops) {
      if (stop.naptanId == naptanId) return stop;
    }
    return null;
  }

  /// The line the bus [plate] is running on the live stream, and its
  /// direction when known; null when it is not on the stream.
  ({String lineId, RouteDirection? direction})? lineOf(String plate) {
    final vehicle = _live.vehicles[plate];
    if (vehicle == null) return null;
    return (lineId: vehicle.lineId.toLowerCase(), direction: vehicle.direction);
  }

  /// What the card shows for the bus [plate]: its line in the colour the
  /// map draws it, its destination, the next stop when the map has its
  /// line's stops, and its GPS age; null when the map knows nothing of it.
  HoverBusInfo? busInfo(String plate) {
    final vehicle = _live.vehicles[plate];
    if (vehicle == null) {
      final marker = _buses.markerOf(
        plate,
        SchedulerBinding.instance.currentFrameTimeStamp,
      );
      if (marker == null) return null;
      return HoverBusInfo(lineName: marker.label, ticks: _arrivals.seconds);
    }
    final colour = _drawing.drawnLines().colours[vehicle.lineId.toLowerCase()];
    final liveAt = _liveAt;
    return HoverBusInfo(
      lineName: vehicle.lineId.toUpperCase(),
      colour: colour,
      destination: vehicle.destination,
      nextStop: _nextStopOf(vehicle),
      fix: liveAt == null
          ? null
          : (recordedAt: vehicle.recordedAt, answeredAt: liveAt),
      ticks: _arrivals.seconds,
      reconnecting: _reconnecting(),
    );
  }

  /// The name of the next stop ahead of [vehicle] when the map has its
  /// line's stops in its direction: the first placed past its `s`.
  String? _nextStopOf(LiveVehicle vehicle) {
    final s = vehicle.s;
    final direction = vehicle.direction;
    if (s == null ||
        direction == null ||
        _loaded.routeStopsOf != (vehicle.lineId.toLowerCase(), direction)) {
      return null;
    }
    final stops = _loaded.routeStops;
    final stopS = _loaded.routeStopS;
    for (var i = 0; i < stops.length && i < stopS.length; i++) {
      final at = stopS[i];
      if (at != null && at > s) return stops[i].name;
    }
    return null;
  }

  /// What the card shows for the stop [naptanId] before asking the
  /// server: the stop as the map draws it, and the focused stop's lines;
  /// null when the map does not show it.
  HoverStopInfo? stopInfo(String naptanId) {
    final stop = stopOf(naptanId);
    if (stop == null) return null;
    final detail = _loaded.stopDetail;
    final seen = <String>{};
    return (
      stop: stop,
      lines: detail?.stop.naptanId == naptanId
          ? [
              for (final line in detail!.lines)
                if (seen.add(line.name)) line.name,
            ]
          : null,
    );
  }

  void dispose() => _changes.dispose();
}
