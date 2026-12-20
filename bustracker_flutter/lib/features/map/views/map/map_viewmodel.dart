import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/app/app.router.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_sheet/camera_sheet.dart';
import 'package:bustracker_flutter/features/map/views/map/bus_follower.dart';
import 'package:bustracker_flutter/features/map/views/map/focus_loader.dart';
import 'package:bustracker_flutter/features/map/views/map/map_camera_driver.dart';
import 'package:bustracker_flutter/features/map/views/map/map_focus_drawing.dart';
import 'package:bustracker_flutter/features/map/views/map/rider_locator.dart';
import 'package:bustracker_flutter/features/map/views/map/selection_framer.dart';
import 'package:bustracker_flutter/features/map/views/map/viewport_loader.dart';
import 'package:bustracker_flutter/ui/common/hover/map_hover.dart';
import 'package:bustracker_flutter/ui/common/hover/stop_peeks.dart';
import 'package:bustracker_flutter/features/map/widgets/map_hover/map_hover_info.dart';
import 'package:bustracker_flutter/ui/common/sheet/map_sheet.dart';
import 'package:bustracker_flutter/features/map/widgets/side_panel/side_panel_model.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/live_bus_positions.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/location_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/network_service.dart';
import 'package:bustracker_flutter/services/route_shape_service.dart';
import 'package:bustracker_flutter/services/search_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:bustracker_flutter/features/map/widgets/app_map/app_map.dart'
    show CameraMove;
import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart'
    show BusHits;
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:stacked/stacked.dart';
import 'package:stacked_services/stacked_services.dart';

/// The one map. It ties to the focus mode as it changes what the map draws
/// ([drawing]) and what that needs loaded ([FocusLoader]), the camera
/// ([MapCameraDriver]), keeping the selection in view ([SelectionFramer]),
/// following a focused bus ([BusFollower]), loading around the view
/// ([ViewportLoader]), the rider's location ([RiderLocator]), and on a wide
/// window the side panel ([panel]) and the mouse hover ([hover],
/// [hoverInfo]).
class MapViewModel extends ReactiveViewModel {
  MapViewModel({
    required this.buses,
    LiveService? live,
    NavigationService? navigation,
    MapFocusService? focus,
    LocationService? location,
    NetworkService? network,
    RouteShapeService? shapes,
    SearchService? search,
    ArrivalsService? arrivals,
    TrafficCameraService? cameras,
  }) : _live = live ?? locator<LiveService>(),
       _cameras = cameras ?? locator<TrafficCameraService>(),
       _navigation = navigation ?? locator<NavigationService>(),
       _focus = focus ?? locator<MapFocusService>(),
       _location = location ?? locator<LocationService>(),
       _network = network ?? locator<NetworkService>(),
       _shapes = shapes ?? locator<RouteShapeService>(),
       _search = search ?? locator<SearchService>(),
       _arrivals = arrivals ?? locator<ArrivalsService>();

  /// Starts listening to the services, the sheet and the map. The view
  /// calls it once the view model is made.
  void onReady() {
    _focus.addListener(_onFocusChanged);
    _focus.stopLines.addListener(_onStopLinesChanged);
    _focus.recentreRequests.addListener(recentre);
    _rider.start();
    _focusLoader.start();
    _sheetExtent.addListener(_updateFlags);
    _sheetExtent.addListener(_follower.sync);
    buses.addListener(_follower.sync);
    if (_streams) {
      _updates = _live.updates.listen(_onLiveUpdate);
      _reconnecting = isReconnecting;
      _live.addListener(_onLiveChanged);
    }
    _follower.start();
    _lastFocus = _focus.current;
    _syncBusCameraTicks();
    drawing.restyle();
    unawaited(_cameras.load());
  }

  /// Central London, around Charing Cross.
  static const initialCenter = LatLng(51.5074, -0.1278);

  /// A few streets across on a phone, until the rider's location is known.
  static const initialZoom = 15.0;

  /// How long the camera must rest before its centre counts as where the
  /// map rests, for Nearby's list and search.
  static const viewportDebounce = Duration(milliseconds: 300);

  final BusPositionsProvider buses;

  /// Which bus the bus layer drew where, so a route stop's dot under a bus
  /// gives the tap to the bus.
  final busHits = BusHits();

  /// The bus or stop a mouse pointer is over, and the map's hover card.
  late final hover = MapHover(
    hits: busHits,
    peeks: StopPeeks(arrivals: _arrivals, network: _network),
    stopOnTop: () => drawing.selectedStop?.naptanId,
  );

  late final hoverInfo = MapHoverInfo(
    drawing: drawing,
    loaded: _focusLoader,
    live: _live,
    arrivals: _arrivals,
    cameras: _cameras,
    buses: buses,
    reconnecting: () => isReconnecting,
  );

  late final MapFocusDrawing drawing = MapFocusDrawing(
    focus: _focus,
    cameras: _cameras,
    live: _live,
    buses: buses,
    loaded: _focusLoader,
    stopsInView: () => _loader.mapStops,
  );

  late final panel = SidePanelModel(focus: _focus, togglePanel: togglePanel);

  late final _driver = MapCameraDriver(
    sheetExtent: _sheetExtent,
    sidePanelCover: () => panel.cover,
  );

  late final _follower = BusFollower(
    camera: _driver,
    buses: buses,
    plate: () => switch (focus) {
      BusFocus(:final plate) => plate,
      _ => null,
    },
  );

  late final _focusLoader = FocusLoader(
    focus: _focus,
    live: _live,
    network: _network,
    cameras: _cameras,
    onStop: _onStopLoaded,
    onRouteStops: _onRouteStopsLoaded,
  );

  late final _framer = SelectionFramer(
    camera: _driver,
    follower: _follower,
    focus: _focus,
    drawing: drawing,
    cameras: _cameras,
    shapes: _shapes,
    onFramed: _updateFlags,
  );

  late final _rider = RiderLocator(
    location: _location,
    camera: _driver,
    follower: _follower,
    focus: _focus,
    onChanged: _updateFlags,
  );

  late final ViewportLoader _loader = ViewportLoader(
    live: _live,
    network: _network,
    streams: _streams,
    camera: () => _driver.camera,
    drawing: drawing,
    onStops: notifyListeners,
  );

  final LiveService _live;
  final NavigationService _navigation;
  final MapFocusService _focus;
  final LocationService _location;
  final NetworkService _network;
  final RouteShapeService _shapes;
  final SearchService _search;
  final ArrivalsService _arrivals;
  final TrafficCameraService _cameras;

  bool get _streams => buses is LiveBusPositions;

  final _sheetExtent = ValueNotifier<double>(MapSheet.initialFraction);
  StreamSubscription<LiveUpdate>? _updates;
  Timer? _debounce;
  late MapFocus _lastFocus;

  /// The ids of the cameras ahead of the focused bus as last drawn, so a
  /// live message rebuilds the map only when they change.
  List<String> _busCameraIds = const [];

  /// Whether [_busCameraIds] is checked each second.
  bool _busCameraTicks = false;

  ({String lineId, RouteDirection direction})? _cameraLineSeen;

  // What the view last drew, to rebuild only when one changes.
  bool _reconnecting = false;
  ({bool buses, bool recentre, bool onRider, bool findingRider}) _flags = (
    buses: true,
    recentre: false,
    onRider: false,
    findingRider: false,
  );

  @override
  List<ListenableServiceMixin> get listenableServices => [_focus, _cameras];

  MapController get mapController => _driver.mapController;

  /// Where the camera last came to rest.
  ValueListenable<LatLng> get restingCentre => _search.mapCentre;

  /// How much of the screen's height the sheet covers. The map's sheet
  /// sets it as the rider drags; each new focus starts it again at
  /// [MapSheet.initialFraction], or a camera's at [CameraSheet.openFraction].
  ValueNotifier<double> get sheetExtent => _sheetExtent;

  /// How much of the map's left side the side panel covers on a wide
  /// window ([SidePanelModel.covers]). The view sets it as it lays out,
  /// from the window's `SidePanelSize`.
  SidePanelCovers? get sidePanelCovers => panel.covers;
  set sidePanelCovers(SidePanelCovers? covers) {
    if (covers == panel.covers) return;
    final wasPanel = panel.covers != null;
    final wasTwo = panel.twoColumns;
    final keep = !showRecentre;
    panel.covers = covers;
    final columnsChanged =
        wasPanel && covers != null && wasTwo != panel.twoColumns;
    // After the build that set it: the flags rebuild the view.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (disposed) return;
      // Back to a phone's width, the sheet opens afresh at its first size.
      if (wasPanel && panel.covers == null) {
        _sheetExtent.value = _openFraction(focus);
      }
      // A window resized into or out of two columns keeps a selection in
      // view in the middle of the clear part, as collapsing the panel does.
      if (columnsChanged && keep) _framer.keepCentred();
      _updateFlags();
      _follower.sync();
    });
  }

  /// How much of the screen [focus]'s sheet covers when it opens on a
  /// phone: a camera's fits its whole frame.
  double _openFraction(MapFocus focus) {
    final camera = _driver.camera;
    if (focus is! CameraFocus || camera == null) {
      return MapSheet.initialFraction;
    }
    return CameraSheet.openFraction(camera.nonRotatedSize);
  }

  MapFocus get focus => _focus.current;

  List<MapFocus> get focusStack => _focus.stack;

  bool get canPopFocus => _focus.canPop;

  /// Whether the buses are drawn: always but on Nearby zoomed out past
  /// [ViewportLoader.nearbyMinZoom].
  bool get showBuses => _loader.busesVisible(_driver.camera);

  /// Whether the back-to-selection button shows: the selection is out of
  /// the clear part of the map, or the rider panned off a followed bus.
  bool get showRecentre => _flags.recentre;

  /// Whether the camera is on the rider, which fills the my-location
  /// button.
  bool get isOnRider => _flags.onRider;

  /// Tells the view the rider's location may have moved, without
  /// rebuilding the map screen for each fix.
  Listenable get riderChanges => _location;

  LatLng? get riderPosition => _location.position;

  /// Whether the rider asked to go to their location and its first fix is
  /// still on its way.
  bool get isFindingRider => _rider.isFinding;

  bool get isReconnecting =>
      _streams && _live.connection == LiveConnection.reconnecting;

  /// A tap on a traffic camera's marker: focuses it, in place of a focused
  /// camera; from a bus or route, back returns there.
  void onTrafficCameraTapped(String cameraId) {
    final current = focus;
    switch (current) {
      case CameraFocus(:final from):
        _focus.replace(CameraFocus(cameraId, from: from));
      case BusFocus() || RouteFocus():
        _focus.push(
          CameraFocus(cameraId, from: current),
          lineSlots: drawing.focusSlots,
        );
      case NearbyFocus() || StopFocus():
        _focus.push(CameraFocus(cameraId));
    }
  }

  /// A tap on the map: on a bus focuses it, or swaps the focused bus for
  /// it; on empty map ([plate] null) leaves a focused bus.
  void onBusTapped(String? plate) {
    final current = focus;
    if (plate == null) {
      if (current is BusFocus) _focus.pop();
      return;
    }
    if (current is BusFocus) {
      _focus.replace(BusFocus(plate, fromStop: current.fromStop));
    } else {
      _focus.push(
        BusFocus(
          plate,
          fromStop: current is StopFocus ? current.naptanId : null,
        ),
        lineSlots: drawing.focusSlots,
      );
    }
  }

  /// A tap on a stop: focuses it, in place of a focused stop.
  void onStopTapped(String naptanId) {
    if (focus is StopFocus) {
      _focus.replace(StopFocus(naptanId));
    } else {
      _focus.push(StopFocus(naptanId));
    }
  }

  /// Back: leaves the focus mode for the one under it. Returns false at
  /// Nearby.
  bool popFocus() => _focus.pop();

  void openSearch() => _navigation.navigateTo<void>(Routes.searchView);

  /// Collapses the side panel for a full map, closing its search, or opens
  /// it again. A selection in view stays in the middle of the clear part of
  /// the map as that grows or shrinks.
  void togglePanel() {
    final keep = !showRecentre;
    panel.toggleCollapsed();
    if (keep) _framer.keepCentred();
    _updateFlags();
    _follower.sync();
  }

  /// The zoom buttons: glides the zoom [by] levels about the middle of the
  /// clear part of the map, from where a glide under way ends. A followed
  /// bus is followed again once the zoom is done, as after a pinch.
  void zoomBy(double by) {
    if (disposed || !_driver.zoomBy(by) || focus is! BusFocus) return;
    _follower.holdForZoom(MapCameraDriver.glide + BusFollower.zoomSettle);
  }

  /// The my-location button: goes to the rider, or asks for their location
  /// and goes there when it comes.
  Future<MyLocationOutcome> goToRider() => _rider.goToRider();

  Future<void> openLocationSettings() => _location.openSettings();

  /// Brings the selection back into view.
  void recentre() => _framer.recentre();

  /// Takes the map's camera: loads around it if it has left what is
  /// loaded, and takes its centre as where the map rests, the first at
  /// once and later ones after [viewportDebounce]. Any move by the rider
  /// stops a glide; a pan stops following a bus, and a zoom holds it off
  /// until the zoom is done.
  void onCameraChanged(MapCamera camera, CameraMove move) {
    final first = _driver.camera == null;
    _driver.cameraChanged(camera, byApp: move == CameraMove.app);
    _follower.cameraMoved(move);
    _debounce?.cancel();
    if (first) {
      _rider.centreOnFirstFix();
      _showFocus();
      _onRest();
    } else {
      _debounce = Timer(viewportDebounce, _onRest);
    }
    _loader.load();
    _updateFlags();
  }

  void _onRest() {
    _debounce?.cancel();
    _debounce = null;
    final camera = _driver.camera;
    if (camera == null || disposed) return;
    _search.mapCentre.value = camera.center;
    unawaited(_cameras.load());
  }

  void _onFocusChanged() {
    final previous = _lastFocus;
    final current = _focus.current;
    _lastFocus = current;
    if (current == previous) return;
    hover.clear();
    hoverInfo.changed();
    panel.onFocusChanged();
    _driver.stopGlide();
    _follower.reset();
    _framer.focusChanged(previous, twoColumns: panel.twoColumns);
    _focusLoader.focusChanged();
    unawaited(_cameras.load());
    _busCameraIds = const [];
    _syncBusCameraTicks();
    _cameraLineSeen = drawing.cameraLine;
    drawing.restyle();
    _loader.send();
    // Its listeners lay out and follow for the new focus, so every trace of
    // the old one must be gone first; and the camera centres the new focus
    // above the new sheet, so it must be set before that.
    _sheetExtent.value = _openFraction(current);
    _showFocus();
    _loader.syncMapStops();
    _updateFlags();
  }

  /// Loads a focused stop, which comes into view once it has, and brings any
  /// other focus into view.
  void _showFocus() {
    _focusLoader.loadStop();
    _framer.bringIntoView();
  }

  /// The stop sheet told its lines or filter: restyles and resubscribes,
  /// and tries the stop again if it had not loaded. The lines cleared by a
  /// change of focus are left to [_onFocusChanged], which may not have run
  /// yet.
  void _onStopLinesChanged() {
    final current = focus;
    if (current is! StopFocus ||
        current != _lastFocus ||
        _focus.stopLines.value == null) {
      return;
    }
    _focusLoader.ensureStop();
    drawing.restyle();
    _loader.send();
    notifyListeners();
  }

  void _onStopLoaded({required bool first}) {
    hoverInfo.changed();
    drawing.restyle();
    _loader.send();
    if (first) _framer.stopLoaded();
    notifyListeners();
    _updateFlags();
  }

  void _onRouteStopsLoaded() {
    hoverInfo.changed();
    notifyListeners();
  }

  /// Rebuilds only when [isReconnecting] changes: the live service
  /// notifies on every message, which the view does not show.
  void _onLiveChanged() {
    if (disposed || isReconnecting == _reconnecting) return;
    _reconnecting = isReconnecting;
    hoverInfo.changed();
    notifyListeners();
  }

  void _onLiveUpdate(LiveUpdate update) {
    hoverInfo.liveMessage(update);
    final line = drawing.cameraLine;
    final cameraLineChanged = line != _cameraLineSeen;
    _cameraLineSeen = line;
    if (_focusLoader.takeBusLine() || cameraLineChanged) {
      drawing.restyle();
      _loader.send();
      notifyListeners();
    }
    _checkBusCameras();
    _updateFlags();
  }

  /// Redraws when the cameras ahead of the focused bus have changed.
  void _checkBusCameras() {
    if (disposed || focus is! BusFocus) return;
    final ahead = [
      for (final camera in drawing.camerasAheadOfBus()) camera.cameraId,
    ];
    if (!listEquals(ahead, _busCameraIds)) {
      _busCameraIds = ahead;
      notifyListeners();
    }
  }

  /// Checks the cameras ahead of a focused bus once a second, as the drawn
  /// bus moves on between messages.
  void _syncBusCameraTicks() {
    final ticking = _streams && focus is BusFocus;
    if (ticking == _busCameraTicks) return;
    _busCameraTicks = ticking;
    if (ticking) {
      _arrivals.seconds.addListener(_checkBusCameras);
    } else {
      _arrivals.seconds.removeListener(_checkBusCameras);
    }
  }

  /// Works out [_flags] again and rebuilds if any changed.
  void _updateFlags() {
    if (disposed) return;
    final camera = _driver.camera;
    final clear = camera == null ? null : _driver.clearArea(camera);
    final flags = (
      buses: _loader.busesVisible(camera),
      recentre:
          camera != null && clear != null && _framer.outOfView(camera, clear),
      onRider:
          camera != null && clear != null && _rider.isCentred(camera, clear),
      findingRider: _rider.isFinding,
    );
    if (flags == _flags) return;
    _flags = flags;
    notifyListeners();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _loader.dispose();
    _focusLoader.dispose();
    _framer.dispose();
    _rider.dispose();
    _driver.stopGlide();
    _follower.dispose();
    buses.removeListener(_follower.sync);
    hover.dispose();
    unawaited(_updates?.cancel());
    if (_busCameraTicks) _arrivals.seconds.removeListener(_checkBusCameras);
    if (_streams) _live.removeListener(_onLiveChanged);
    _focus.removeListener(_onFocusChanged);
    _focus.stopLines.removeListener(_onStopLinesChanged);
    _focus.recentreRequests.removeListener(recentre);
    drawing.unstyle();
    // After super, which stops listening, so stopping notifies no one here.
    super.dispose();
    if (_streams) _live.stop();
    _sheetExtent.dispose();
    hoverInfo.dispose();
    _driver.dispose();
    panel.dispose();
  }
}
