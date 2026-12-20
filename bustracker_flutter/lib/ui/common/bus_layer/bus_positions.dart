import 'package:bustracker_client/bustracker_client.dart' show RouteDirection;
import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:flutter/widgets.dart';

/// A place along a line: [s] metres along the server's line for [lineId] in
/// [direction].
typedef AlongRoute = ({String lineId, RouteDirection direction, double s});

/// Where every bus is at a given moment: what `BusLayer` paints each frame.
/// The app's is `LiveBusPositions`, core's `DisplayTrack` over the live
/// stream; [StaticBusPositions] is for tests and the stress fleet for
/// measuring the layer.
///
/// Listeners are told when the buses change other than by time alone: an
/// update arrived, a bus came or went, or [isAnimating] changed. Between
/// notifications the layer asks [markersAt] once per frame while
/// [isAnimating], and not at all otherwise.
abstract interface class BusPositionsProvider implements Listenable {
  /// The buses to draw at [frameTime], the monotonic frame timestamp
  /// (`SchedulerBinding.currentFrameTimeStamp`). Called once per painted
  /// frame, and once after each notification to prepare badges, so it must
  /// be cheap and must not notify.
  List<BusMarker> markersAt(Duration frameTime);

  /// The bus with [id] as [markersAt] would draw it at [frameTime], or null
  /// when it would not. For the camera following one bus each frame, so it
  /// must be cheap and must not notify.
  BusMarker? markerOf(String id, Duration frameTime);

  /// Where the bus [plate] is drawn now along the line and direction it is
  /// running on, or null when it is not drawn on a known route shape.
  AlongRoute? alongRouteNow(String plate);

  /// Whether [markersAt] changes with time alone, so the layer must keep
  /// repainting every frame. When false the layer repaints only on a
  /// notification or a camera move.
  bool get isAnimating;
}

/// Buses that move only when told to: set [markers] to redraw.
class StaticBusPositions extends ChangeNotifier
    implements BusPositionsProvider {
  StaticBusPositions([List<BusMarker> markers = const []]) : _markers = markers;

  List<BusMarker> _markers;

  List<BusMarker> get markers => _markers;
  set markers(List<BusMarker> value) {
    _markers = value;
    notifyListeners();
  }

  @override
  List<BusMarker> markersAt(Duration frameTime) => _markers;

  @override
  BusMarker? markerOf(String id, Duration frameTime) {
    for (final marker in _markers) {
      if (marker.id == id) return marker;
    }
    return null;
  }

  @override
  AlongRoute? alongRouteNow(String plate) => null;

  @override
  bool get isAnimating => false;
}

extension DrawnAlong on BusPositionsProvider {
  /// How far along [lineId] in [direction] the bus [plate] is drawn now, or
  /// null when it is not drawn on that line and direction: its last fix must
  /// do then.
  double? drawnAlong(String plate, String lineId, RouteDirection direction) {
    final drawn = alongRouteNow(plate);
    if (drawn == null ||
        drawn.direction != direction ||
        drawn.lineId.toLowerCase() != lineId.toLowerCase()) {
      return null;
    }
    return drawn.s;
  }
}

/// Hands the app's [BusPositionsProvider] to the screens that draw buses.
///
/// `MainApp` places it above every route, so a view model can take the
/// provider in its constructor and tests can supply their own.
class BusPositionsScope extends InheritedWidget {
  const BusPositionsScope({
    super.key,
    required this.buses,
    required super.child,
  });

  final BusPositionsProvider buses;

  /// The nearest scope's provider. Safe to call while a view model is being
  /// built: it does not subscribe [context] to changes.
  static BusPositionsProvider of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<BusPositionsScope>();
    assert(scope != null, 'No BusPositionsScope above this context');
    return scope!.buses;
  }

  @override
  bool updateShouldNotify(BusPositionsScope oldWidget) =>
      oldWidget.buses != buses;
}
