import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/views/map/map_area.dart';
import 'package:bustracker_flutter/features/map/views/map/map_focus_drawing.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/network_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';

/// Loads what the map shows around its view: the live stream's
/// subscription for the focus, and on Nearby the stops. Each is asked for
/// again only once the view leaves the area last asked for.
class ViewportLoader {
  ViewportLoader({
    required LiveService live,
    required NetworkService network,
    required bool streams,
    required MapCamera? Function() camera,
    required MapFocusDrawing drawing,
    required VoidCallback onStops,
  }) : _live = live,
       _network = network,
       _streams = streams,
       _camera = camera,
       _drawing = drawing,
       _onStops = onStops;

  /// From this zoom in, Nearby shows the live buses and the stops; further out
  /// it shows none and closes the stream.
  static const nearbyMinZoom = 13.5;

  /// How much is loaded around the view, as a fraction of its size on each
  /// side: the stops and the live stream cover twice the view each way, so
  /// a pan of up to half a screen, about a flick, needs no request and
  /// finds its stops and buses already there. More would cost four times
  /// the view's area again for each extra half a screen, nearer the
  /// server's caps on buses and stops per answer.
  static const loadPadding = 0.5;

  /// The shortest time between two requests for a new area, so a long
  /// fling asks at most this often.
  static const loadThrottle = Duration(milliseconds: 200);

  /// The largest viewport the server accepts without a line filter, in
  /// degrees (`LiveViewport.maxLatSpan` and `maxLonSpan` on the server). A
  /// wider view asks for a box just inside this around its centre.
  static const maxLatSpan = 0.2;
  static const maxLonSpan = 0.3;

  /// The most lines one subscription names (`LiveViewport.maxLines`).
  static const maxLines = 20;

  /// The largest box of stops the server lists (`NetworkEndpoint.maxLatSpan`
  /// and `maxLonSpan`).
  static const maxStopLatSpan = 0.1;
  static const maxStopLonSpan = 0.15;

  /// How long after a failed load of the stops in view it is tried again.
  static const stopRetryDelay = Duration(seconds: 5);

  final LiveService _live;
  final NetworkService _network;
  final bool _streams;
  final MapCamera? Function() _camera;
  final MapFocusDrawing _drawing;

  /// Called when new stops have loaded.
  final VoidCallback _onStops;

  Timer? _throttle;
  bool _loadPending = false;
  Timer? _stopRetry;
  bool _disposed = false;

  MapArea? _stopArea;
  MapArea? _liveArea;

  /// The stops loaded around the view, drawn on Nearby from
  /// [nearbyMinZoom] in.
  List<BusStop> get mapStops => _mapStops;
  List<BusStop> _mapStops = const [];
  int _stopLoads = 0;
  int _appliedStopLoad = 0;

  /// Whether the buses are drawn with [camera]: always but on Nearby zoomed
  /// out past [nearbyMinZoom]. The map opens zoomed in past it, so before
  /// its camera reports they are.
  bool busesVisible(MapCamera? camera) =>
      _drawing.focus is! NearbyFocus ||
      camera == null ||
      camera.zoom >= nearbyMinZoom;

  bool _stopsWanted(MapCamera camera) =>
      _drawing.focus is NearbyFocus && camera.zoom >= nearbyMinZoom;

  /// Asks for the buses and stops around the view if it has left what is
  /// loaded for them: at once, or, within [loadThrottle] of the last ask,
  /// when that is up.
  void load() {
    if (_throttle != null) {
      _loadPending = true;
      return;
    }
    final camera = _camera();
    if (camera == null || _disposed) return;
    var asked = false;
    if (_streams &&
        (busesVisible(camera)
            ? MapArea.left(_liveArea, camera)
            : _live.isWatching)) {
      asked = send();
    }
    if (_stopsWanted(camera) && MapArea.left(_stopArea, camera)) {
      unawaited(_loadMapStops(camera));
      asked = true;
    }
    if (!asked) return;
    _throttle = Timer(loadThrottle, () {
      _throttle = null;
      if (!_loadPending || _disposed) return;
      _loadPending = false;
      load();
    });
  }

  /// What to watch for the focus and camera: nothing on Nearby zoomed out,
  /// else the focus's lines or, without lines, every line, in the live
  /// area. A new area, the view grown by [loadPadding], is taken only when
  /// the view has left the last or it is too large to go without lines;
  /// returns whether one was. The buses drawn stay until the server's
  /// snapshot for it replaces them.
  bool send() {
    final camera = _camera();
    if (camera == null || !_streams) return false;
    if (!busesVisible(camera)) {
      _liveArea = null;
      if (_live.isWatching) _live.stop();
      return false;
    }
    final lines = _subscribedLines();
    final limited = lines == null;
    final held = _liveArea;
    final MapArea area;
    final renewed =
        held == null ||
        !_live.isWatching ||
        (limited && !held.limited) ||
        MapArea.left(held, camera);
    if (held == null || renewed) {
      area = _liveArea = MapArea.around(
        camera,
        limited ? maxLatSpan : 180,
        limited ? maxLonSpan : 360,
        padding: loadPadding,
        limited: limited,
      );
    } else {
      area = held;
    }
    final box = area.box;
    _live.watch(
      LiveSubscription(
        minLat: box.minLat,
        minLon: box.minLon,
        maxLat: box.maxLat,
        maxLon: box.maxLon,
        zoom: area.zoom,
        lineIds: lines,
        focusedPlate: _drawing.selectedBusId,
      ),
    );
    return renewed;
  }

  /// The focus's lines to watch, or null for every line in the viewport (on
  /// Nearby, or while the focus's lines are not yet known).
  List<String>? _subscribedLines() {
    final ids = _drawing.focusLineIds;
    if (ids.isEmpty) return null;
    return ids.length > maxLines ? ids.sublist(0, maxLines) : ids;
  }

  /// Loads the stops around the view on Nearby from [nearbyMinZoom]
  /// in, if the view has left those loaded.
  void syncMapStops() {
    final camera = _camera();
    if (camera == null || !_stopsWanted(camera)) return;
    if (MapArea.left(_stopArea, camera)) unawaited(_loadMapStops(camera));
  }

  /// Loads the stops in the view grown by [loadPadding], keeping those
  /// drawn until they come. The newest answer wins. A truncated answer
  /// counts as covering only the view, so the next pan asks again. A
  /// failure is logged and tried again after [stopRetryDelay].
  Future<void> _loadMapStops(MapCamera camera) async {
    final load = ++_stopLoads;
    _stopRetry?.cancel();
    _stopRetry = null;
    final area = _stopArea = MapArea.around(
      camera,
      maxStopLatSpan,
      maxStopLonSpan,
      padding: loadPadding,
    );
    final box = area.box;
    final StopsInBounds found;
    try {
      found = await _network.stopsInBounds(
        box.minLat,
        box.minLon,
        box.maxLat,
        box.maxLon,
      );
    } on Object catch (error) {
      debugPrint('Map: the stops in view failed to load: $error');
      if (load == _stopLoads && !_disposed) {
        _stopRetry = Timer(stopRetryDelay, () {
          _stopRetry = null;
          if (!identical(_stopArea, area)) return;
          _stopArea = null;
          syncMapStops();
        });
      }
      return;
    }
    if (load < _appliedStopLoad || _disposed) return;
    _appliedStopLoad = load;
    if (found.truncated && identical(_stopArea, area)) {
      _stopArea = MapArea.around(
        camera,
        maxStopLatSpan,
        maxStopLonSpan,
        padding: 0,
      );
    }
    _mapStops = found.stops;
    _onStops();
  }

  void dispose() {
    _disposed = true;
    _throttle?.cancel();
    _stopRetry?.cancel();
  }
}
