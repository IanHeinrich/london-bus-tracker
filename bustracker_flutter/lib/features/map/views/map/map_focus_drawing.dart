import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/views/map/focus_bus_styles.dart';
import 'package:bustracker_flutter/features/map/views/map/focus_loader.dart';
import 'package:bustracker_flutter/features/route/widgets/route_line_layer/route_line_layer.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/live_bus_positions.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/painting.dart' show Color;
import 'package:latlong2/latlong.dart' show LatLng;

/// The focus's route lines, split as the map draws them, and the colour
/// of each line among them by lower-case id.
typedef DrawnLines = ({
  List<RouteLineSpec> all,
  List<RouteLineSpec> bundled,
  List<RouteLineSpec> plain,
  Map<String, Color> colours,
});

/// What the map draws for the focus mode: its route lines, stops, traffic
/// cameras and selection, and how the live buses are styled, from what
/// [FocusLoader] has loaded. It changes nothing but the buses' styler.
class MapFocusDrawing {
  MapFocusDrawing({
    required MapFocusService focus,
    required TrafficCameraService cameras,
    required LiveService live,
    required BusPositionsProvider buses,
    required FocusLoader loaded,
    required List<BusStop> Function() stopsInView,
  }) : _focus = focus,
       _cameras = cameras,
       _live = live,
       _buses = buses,
       _loaded = loaded,
       _stopsInView = stopsInView;

  /// From this zoom in, Nearby shows the traffic cameras in view: as dots,
  /// and from `TrafficCameraLayer.markerZoom` as markers.
  static const nearbyCameraZoom = 14.0;

  /// From this zoom in, a route shows its traffic cameras.
  static const routeCameraZoom = 13.0;

  /// How many traffic cameras ahead of a focused bus the map shows.
  static const busCamerasAhead = 3;

  final MapFocusService _focus;
  final TrafficCameraService _cameras;
  final LiveService _live;
  final BusPositionsProvider _buses;
  final FocusLoader _loaded;
  final List<BusStop> Function() _stopsInView;

  MapFocus get focus => _focus.current;

  /// The bus drawn selected: the focused one.
  String? get selectedBusId => switch (focus) {
    BusFocus(:final plate) => plate,
    CameraFocus(from: BusFocus(:final plate)) => plate,
    _ => null,
  };

  /// The traffic camera drawn selected: the focused one.
  String? get selectedTrafficCameraId => switch (focus) {
    CameraFocus(:final cameraId) => cameraId,
    _ => null,
  };

  TrafficCamera? get focusedCamera => switch (focus) {
    CameraFocus(:final cameraId) => _cameras.byId(cameraId),
    _ => null,
  };

  /// The focused stop, drawn at every zoom once loaded.
  BusStop? get selectedStop => _loaded.stopDetail?.stop;

  /// Where the focused stop or traffic camera is, once loaded.
  LatLng? get focusedPoint {
    if (selectedStop case final stop?) return LatLng(stop.lat, stop.lon);
    if (focusedCamera case final camera?) return LatLng(camera.lat, camera.lon);
    return null;
  }

  /// The stops loaded around the view on Nearby.
  List<BusStop> get mapStops =>
      focus is NearbyFocus ? _stopsInView() : const [];

  /// A focused route's, or a focused bus's line's, stops as dots.
  List<BusStop> get stopDots =>
      focus is RouteFocus || focus is BusFocus ? _loaded.routeStops : const [];

  /// The colour of [stopDots]: the line's.
  Color get dotColour => switch (focus) {
    RouteFocus(:final lineId) => _lineColour(lineId),
    BusFocus() => switch (_loaded.busLineId) {
      final lineId? => _lineColour(lineId),
      null => LineColours.of(0),
    },
    _ => LineColours.of(0),
  };

  /// [lineId]'s colour on a route or bus: as the stop it was opened from
  /// gave it, else its own.
  Color _lineColour(String lineId) =>
      LineColours.ofLine(lineId, _focus.lineSlots);

  /// The palette slots the focus draws its lines in, which a route or bus
  /// opened from it keeps.
  Map<String, int> get focusSlots =>
      _focus.currentSlots(stopLinesUntilTold: _detailLineIds());

  /// The focus's lines: a stop's as its sheet lists them,
  /// or the route's or bus's one line.
  List<String> get focusLineIds => switch (focus) {
    NearbyFocus() => const [],
    StopFocus() => _stopLineIds(),
    RouteFocus(:final lineId) => [lineId.toLowerCase()],
    BusFocus() => [?_loaded.busLineId],
    CameraFocus() => [?_cameraLineId],
  };

  /// The focused stop's lines: as its sheet lists them once it has said,
  /// else as the stop's detail does.
  List<String> _stopLineIds() {
    final current = focus;
    if (current is! StopFocus) return const [];
    return _focus.toldStopLines(current.naptanId) ?? _detailLineIds();
  }

  /// The focused stop's lines in its detail's order, once loaded.
  List<String> _detailLineIds() {
    final detail = _loaded.stopDetail;
    if (detail == null) return const [];
    final seen = <String>{};
    return [
      for (final line in detail.lines)
        if (seen.add(line.lineId.toLowerCase())) line.lineId.toLowerCase(),
    ];
  }

  String? get _cameraLineId => cameraLine?.lineId;

  /// The line and direction the focused camera was opened on, if known.
  ({String lineId, RouteDirection direction})? get cameraLine {
    final current = focus;
    if (current is! CameraFocus) return null;
    switch (current.from) {
      case RouteFocus(:final lineId, :final direction):
        return (lineId: lineId.toLowerCase(), direction: direction);
      case BusFocus(:final plate):
        final vehicle = _live.vehicles[plate];
        final direction = vehicle?.direction;
        if (vehicle == null || direction == null) return null;
        return (lineId: vehicle.lineId.toLowerCase(), direction: direction);
      default:
        return null;
    }
  }

  /// The route lines the focus draws.
  List<RouteLineSpec> get routeLines => drawnLines().all;

  /// The [routeLines] drawn side by side where they share a road: all but
  /// the faint ones, when there are two or more of them. None otherwise.
  List<RouteLineSpec> get bundledLines => drawnLines().bundled;

  /// The [routeLines] drawn one by one: those not in [bundledLines].
  List<RouteLineSpec> get plainLines => drawnLines().plain;

  /// [routeLines], how they are drawn and each line's colour, made again
  /// only when what they are made from changes: the view asks on every
  /// build, and a hover card on every move.
  DrawnLines drawnLines() {
    final inputs = (
      focus,
      _focus.stopLines.value,
      _loaded.stopDetail,
      _loaded.busLineId,
      _loaded.busDirection,
      cameraLine,
      _focus.lineSlots,
    );
    final held = _drawn;
    if (held != null && held.inputs == inputs) return held.lines;
    final all = _routeLineSpecs();
    final strong = [
      for (final line in all)
        if (line.weight != RouteLineWeight.faint) line,
    ];
    final bundled = strong.length >= 2 ? strong : const <RouteLineSpec>[];
    final colours = <String, Color>{};
    for (final line in all) {
      colours.putIfAbsent(line.lineId.toLowerCase(), () => line.colour);
    }
    final lines = (
      all: all,
      bundled: bundled,
      plain: bundled.isEmpty
          ? all
          : [
              for (final line in all)
                if (line.weight == RouteLineWeight.faint) line,
            ],
      colours: colours,
    );
    _drawn = (inputs: inputs, lines: lines);
    return lines;
  }

  ({Object inputs, DrawnLines lines})? _drawn;

  List<RouteLineSpec> _routeLineSpecs() {
    switch (focus) {
      case NearbyFocus():
        return const [];
      case CameraFocus():
        final line = cameraLine;
        if (line == null) return const [];
        return [
          RouteLineSpec(
            lineId: line.lineId,
            direction: line.direction,
            colour: _lineColour(line.lineId),
            weight: RouteLineWeight.faint,
          ),
        ];
      case RouteFocus(:final lineId, :final direction):
        final colour = _lineColour(lineId);
        return [
          RouteLineSpec(
            lineId: lineId,
            direction: _other(direction),
            colour: colour,
            weight: RouteLineWeight.faint,
          ),
          RouteLineSpec(
            lineId: lineId,
            direction: direction,
            colour: colour,
            arrows: true,
          ),
        ];
      case BusFocus():
        final lineId = _loaded.busLineId;
        final direction = _loaded.busDirection;
        if (lineId == null || direction == null) return const [];
        return [
          RouteLineSpec(
            lineId: lineId,
            direction: direction,
            colour: _lineColour(lineId),
            arrows: true,
          ),
        ];
      case StopFocus(:final naptanId):
        final ids = _stopLineIds();
        final slots = focusSlots;
        final filter = _focus.stopFilter(naptanId);
        final lines = _loaded.stopDetail?.lines ?? const <StopLine>[];
        final seen = <(String, RouteDirection)>{};
        // In the sheet's order, which is the order colours are kept apart
        // in and the order the strands of a shared road go in.
        return [
          for (final id in ids)
            for (final line in lines)
              if (line.lineId.toLowerCase() == id &&
                  seen.add((id, line.direction)))
                RouteLineSpec(
                  lineId: id,
                  direction: line.direction,
                  colour: LineColours.ofLine(id, slots),
                  weight: filter == null
                      ? RouteLineWeight.normal
                      : (filter == id
                            ? RouteLineWeight.bold
                            : RouteLineWeight.faint),
                  arrows: filter == id,
                ),
        ];
    }
  }

  static RouteDirection _other(RouteDirection direction) =>
      direction == RouteDirection.outbound
      ? RouteDirection.inbound
      : RouteDirection.outbound;

  /// The traffic cameras the map shows for the focus, from [minZoom] in;
  /// with [nearestInView] only those in view, nearest the middle first.
  /// The same list while what it holds is the same.
  ({List<TrafficCamera> cameras, double minZoom, bool nearestInView})
  get trafficCameras {
    const none = (
      cameras: <TrafficCamera>[],
      minZoom: 0.0,
      nearestInView: false,
    );
    if (!_cameras.shown) return none;
    switch (focus) {
      case NearbyFocus():
        return (
          cameras: _cameras.cameras,
          minZoom: nearbyCameraZoom,
          nearestInView: true,
        );
      case StopFocus():
        return none;
      case RouteFocus(:final lineId, :final direction):
        return (
          cameras: _stable(_camerasAlongRoute(lineId, direction)),
          minZoom: routeCameraZoom,
          nearestInView: false,
        );
      case BusFocus():
        return (
          cameras: _stable(camerasAheadOfBus()),
          minZoom: 0.0,
          nearestInView: false,
        );
      case CameraFocus(:final cameraId):
        final camera = _cameras.byId(cameraId);
        return (
          cameras: _stable([?camera]),
          minZoom: 0.0,
          nearestInView: false,
        );
    }
  }

  /// [cameras], or the list last given if it held the same cameras, so the
  /// camera layer keeps its markers.
  List<TrafficCamera> _stable(List<TrafficCamera> cameras) =>
      listEquals(_cameraList, cameras)
      ? _cameraList
      : _cameraList = List.unmodifiable(cameras);

  List<TrafficCamera> _cameraList = const [];

  /// The cameras along the route of [lineId] in [direction], each once,
  /// made again only when the route's cameras or the list change: the view
  /// asks on every build.
  List<TrafficCamera> _camerasAlongRoute(
    String lineId,
    RouteDirection direction,
  ) {
    final inputs = (
      lineId,
      direction,
      _cameras.cachedAlongRoute(lineId, direction),
      _cameras.cameras,
    );
    final held = _alongRoute;
    if (held != null && held.inputs == inputs) return held.cameras;
    // A loop passes some cameras twice; each is drawn once.
    final seen = <String>{};
    final cameras = [
      for (final (at: _, :camera) in _cameras.along(lineId, direction))
        if (seen.add(camera.cameraId)) camera,
    ];
    _alongRoute = (inputs: inputs, cameras: cameras);
    return cameras;
  }

  ({Object inputs, List<TrafficCamera> cameras})? _alongRoute;

  /// The next [busCamerasAhead] cameras ahead of the focused bus on its
  /// route, each once: ahead of where it is drawn now, or of its fix
  /// before it is drawn on its route.
  List<TrafficCamera> camerasAheadOfBus() {
    final current = focus;
    final lineId = _loaded.busLineId;
    final direction = _loaded.busDirection;
    if (current is! BusFocus || lineId == null || direction == null) {
      return const [];
    }
    final s =
        _buses.drawnAlong(current.plate, lineId, direction) ??
        _live.vehicles[current.plate]?.s;
    if (s == null) return const [];
    return [
      for (final ahead
          in _cameras
              .aheadOf(lineId, direction, s, within: double.infinity)
              .take(busCamerasAhead))
        ahead.camera,
    ];
  }

  /// Sets which live buses show for the focus, and how: on Nearby every
  /// bus as usual; otherwise only the focus's lines, each filled in its
  /// colour (a route's other direction outlined), at a stop only the
  /// filtered line when there is one.
  void restyle() {
    final positions = _buses;
    if (positions is! LiveBusPositions) return;
    switch (focus) {
      case NearbyFocus():
        positions.styler = null;
      case RouteFocus(:final lineId, :final direction):
        positions.styler = focusLinesStyler({
          lineId.toLowerCase(): _lineColour(lineId),
        }, direction: direction);
      case BusFocus(:final plate):
        final lineId = _loaded.busLineId;
        positions.styler = focusLinesStyler(
          lineId == null ? const {} : {lineId: _lineColour(lineId)},
          plate: plate,
        );
      case CameraFocus(:final from):
        final lineId = _cameraLineId;
        positions.styler = lineId == null
            ? null
            : focusLinesStyler({
                lineId: _lineColour(lineId),
              }, plate: from is BusFocus ? from.plate : null);
      case StopFocus(:final naptanId):
        final ids = _stopLineIds();
        final slots = focusSlots;
        final filter = _focus.stopFilter(naptanId);
        positions.styler = focusLinesStyler({
          for (final id in ids)
            if (filter == null || filter == id)
              id: LineColours.ofLine(id, slots),
        });
    }
  }

  /// Draws every bus as usual again.
  void unstyle() {
    final positions = _buses;
    if (positions is LiveBusPositions) positions.styler = null;
  }
}
