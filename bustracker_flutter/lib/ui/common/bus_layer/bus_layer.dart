import 'dart:async';
import 'dart:math' as math;

import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_painter.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_sprites.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/project_to_screen.dart';
import 'package:bustracker_flutter/ui/common/repaint_notifier.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

/// Every bus from [buses], painted in one `CustomPainter` over the map
/// tiles. A `FlutterMap` child.
///
/// While [buses] is animating and the layer is [visible], a ticker repaints
/// it, but only as often as movement shows at the zoom: every
/// [slowRepaint] below [closeZoom], every [fastRepaint] from it, and every
/// frame while a bus fades, pulses or catches up, or a bus is selected (the
/// one the camera follows). Otherwise it repaints only when [buses]
/// notifies or the camera moves, and a camera move (a glide, a follow)
/// repaints every frame of it. Badges are cached images, rendered when
/// [buses] notifies rather than while painting, so a frame lays out no
/// text.
///
/// Hidden, the whole layer fades out over [fadeDuration], drawing the buses
/// as they last were until it has, then stops its ticker; shown, it fades
/// back in from wherever the fade had reached. Brought back mid-fade, it
/// draws the held buses while [buses] has none (a closed stream reopening),
/// for at most [returnHold].
///
/// Taps reach it through the map's own tap handling, so double-tap zoom
/// still works: a tap reports the nearest bus within [hitRadius] to [onTap],
/// or null when it lands on empty map. A layer under the buses with taps of
/// its own asks [hits] first, so a bus drawn over it wins the tap.
///
/// The bus [hovered] names gets a hover ring, and is drawn above the
/// others; a change of it repaints the buses once, rebuilding nothing.
class BusLayer extends StatefulWidget {
  const BusLayer({
    super.key,
    required this.buses,
    this.selectedId,
    this.onTap,
    this.visible = true,
    this.hits,
    this.hovered,
  });

  final BusPositionsProvider buses;

  /// Where this layer tells which bus it drew at a point.
  final BusHits? hits;

  /// The bus a mouse pointer is over, by id, drawn with the hover ring.
  final ValueListenable<String?>? hovered;

  /// Whether the buses are drawn. Hidden, none is tapped, and they fade
  /// out.
  final bool visible;

  /// The bus drawn selected, by id.
  final String? selectedId;
  final ValueChanged<String?>? onTap;

  /// How far from a bus a tap still picks it, in logical pixels.
  static const hitRadius = 24.0;

  /// Below this zoom, at city scale, unselected buses become dots. Only a
  /// focus mode, which draws a few lines' buses, shows buses this far out.
  static const dotZoom = 11.0;

  /// From this zoom in, a moving bus covers a pixel in about a frame or
  /// two, so it is repainted every [fastRepaint]; further out every
  /// [slowRepaint].
  static const closeZoom = 16.0;
  static const fastRepaint = Duration(milliseconds: 33);
  static const slowRepaint = Duration(milliseconds: 66);

  /// How long the layer takes to fade out when hidden, and in when shown.
  static const fadeDuration = Duration(milliseconds: 250);

  /// How long the buses held from a fade-out stay drawn once shown again
  /// while [buses] has none of its own.
  static const returnHold = Duration(seconds: 2);

  /// Slack under the repaint intervals, so a frame a little early still
  /// counts as due (60 Hz frames are 16.7 ms apart).
  static const _slack = Duration(milliseconds: 4);

  @override
  State<BusLayer> createState() => BusLayerState();
}

class BusLayerState extends State<BusLayer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _repaint = RepaintNotifier();

  /// [_repaint] and [BusLayer.hovered], which the painter repaints on.
  late Listenable _repaints = _repaintsFor(widget.hovered);
  final _sprites = BusSpriteCache();
  final _frame = BusFrame();
  MapController? _controller;
  StreamSubscription<MapEvent>? _mapEvents;

  // What the last build drew with, for preparing badges between frames.
  BusMarkerColors? _colors;
  double _devicePixelRatio = 1;
  double _zoom = 0;

  /// The ticker's elapsed time at the last repaint it asked for.
  Duration? _lastTickRepaint;

  /// The ticker's elapsed time at its last tick, for stepping the fade.
  Duration? _lastTick;

  /// The layer's opacity: 1 shown, 0 hidden, between while fading.
  late double _opacity = widget.visible ? 1 : 0;

  /// The markers last drawn before the layer was hidden, drawn while it
  /// fades; and how long they outlast its showing again.
  List<BusMarker>? _held;
  Timer? _holdTimer;

  /// How many buses the last frame drew (those on screen).
  @visibleForTesting
  int get debugDrawnCount => _frame.count;

  /// Where the last frame drew the bus with [id], or null if it did not.
  @visibleForTesting
  Offset? debugPositionOf(String id) => _frame.positionOf(id);

  /// The marker colours the last frame drew with.
  @visibleForTesting
  BusMarkerColors? get debugColors => _frame.colors;

  /// How far through its recalibration pulse the last frame drew the bus
  /// with [id], or null if it drew none.
  @visibleForTesting
  double? debugPulseOf(String id) {
    if (_frame.positionOf(id) == null) return null;
    for (final marker in _frame.markers) {
      if (marker.id == id) return marker.recalibration;
    }
    return null;
  }

  /// The bus the last frame drew the hover ring round, if any.
  @visibleForTesting
  String? get debugHovered => _frame.hovered;

  /// The badge images currently cached.
  @visibleForTesting
  Iterable<BadgeKey> get debugSpriteKeys => _sprites.keys;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.buses.addListener(_onBusesChanged);
    widget.hits?._frame = _frame;
    _syncTicker();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = MapController.of(context);
    if (controller != _controller) {
      _mapEvents?.cancel();
      _controller = controller;
      _mapEvents = controller.mapEventStream.listen(_onMapEvent);
    }
  }

  @override
  void didUpdateWidget(BusLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.buses != widget.buses) {
      oldWidget.buses.removeListener(_onBusesChanged);
      widget.buses.addListener(_onBusesChanged);
    }
    if (oldWidget.hovered != widget.hovered) {
      _repaints = _repaintsFor(widget.hovered);
    }
    if (oldWidget.hits != widget.hits) {
      oldWidget.hits?._release(_frame);
      widget.hits?._frame = _frame;
    }
    if (widget.visible != oldWidget.visible) {
      _holdTimer?.cancel();
      _holdTimer = null;
      if (!widget.visible) {
        _held = _opacity > 0 ? _frame.markers : null;
      } else if (_held != null) {
        if (_hasOwnMarkers) {
          _held = null;
        } else {
          _holdTimer = Timer(BusLayer.returnHold, _dropHeld);
        }
      }
      if (widget.visible) _prepareBadges();
    }
    _syncTicker();
  }

  @override
  void dispose() {
    widget.hits?._release(_frame);
    widget.buses.removeListener(_onBusesChanged);
    _mapEvents?.cancel();
    _holdTimer?.cancel();
    _ticker.dispose();
    _repaint.dispose();
    _sprites.dispose();
    super.dispose();
  }

  Listenable _repaintsFor(ValueListenable<String?>? hovered) =>
      hovered == null ? _repaint : Listenable.merge([_repaint, hovered]);

  void _onBusesChanged() {
    if (widget.visible && _held != null && _hasOwnMarkers) _dropHeld();
    _syncTicker();
    _prepareBadges();
    _repaint.repaint();
  }

  /// Whether [BusLayer.buses] has buses of its own to draw.
  bool get _hasOwnMarkers =>
      widget.buses.markersAt(_frame.frameTime).isNotEmpty;

  /// Stops drawing the buses held from the last fade-out.
  void _dropHeld() {
    _holdTimer?.cancel();
    _holdTimer = null;
    if (_held == null || !mounted) return;
    setState(() => _held = null);
  }

  /// Whether the opacity has yet to reach the visibility's.
  bool get _fading => _opacity != (widget.visible ? 1.0 : 0.0);

  /// Moves the opacity [step] of the fade towards the visibility's. Faded
  /// out, the held buses go.
  void _stepFade(Duration step) {
    final by = step.inMicroseconds / BusLayer.fadeDuration.inMicroseconds;
    final opacity = widget.visible
        ? math.min(1.0, _opacity + by)
        : math.max(0.0, _opacity - by);
    if (opacity == _opacity) return;
    setState(() {
      _opacity = opacity;
      if (opacity == 0) {
        _held = null;
        _frame.clear();
      }
    });
  }

  /// Renders any badge the buses now need, so the next paint finds them
  /// cached.
  void _prepareBadges() {
    final colors = _colors;
    if (colors == null || !widget.visible) return;
    final markers = widget.buses.markersAt(_frame.frameTime);
    final dots = _zoom < BusLayer.dotZoom;
    for (final marker in markers) {
      BusPainter.spriteOf(
        marker,
        _sprites,
        selected: marker.id == widget.selectedId,
        dots: dots,
        colors: colors,
        devicePixelRatio: _devicePixelRatio,
      );
    }
  }

  /// Runs the ticker while the buses are drawn and animating, or the layer
  /// fades.
  void _syncTicker() {
    final run = (widget.visible && widget.buses.isAnimating) || _fading;
    if (run && !_ticker.isActive) {
      _lastTickRepaint = null;
      _lastTick = null;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final previous = _lastTick;
    _lastTick = elapsed;
    if (_fading && previous != null) _stepFade(elapsed - previous);
    if (!widget.visible || !widget.buses.isAnimating) {
      if (!_fading) _ticker.stop();
      return;
    }
    final last = _lastTickRepaint;
    if (last != null &&
        !_frame.fading &&
        !_frame.pulsing &&
        widget.selectedId == null) {
      final every = _zoom >= BusLayer.closeZoom
          ? BusLayer.fastRepaint
          : BusLayer.slowRepaint;
      if (elapsed - last < every - BusLayer._slack) return;
    }
    _lastTickRepaint = elapsed;
    _repaint.repaint();
  }

  void _onMapEvent(MapEvent event) {
    final onTap = widget.onTap;
    if (event is! MapEventTap || onTap == null) return;
    final point = projectToScreen(event.camera, event.tapPosition);
    onTap(_frame.nearest(point, BusLayer.hitRadius));
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final colors = context.palette.busMarkers;
    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    _colors = colors;
    _devicePixelRatio = devicePixelRatio;
    _zoom = camera.zoom;
    // The outer boundary keeps a change of opacity from repainting the
    // map, and the inner one keeps it from repainting the buses.
    return IgnorePointer(
      child: RepaintBoundary(
        child: Opacity(
          opacity: _opacity,
          child: RepaintBoundary(
            child: SizedBox.expand(
              child: CustomPaint(
                willChange: widget.buses.isAnimating,
                painter: BusPainter(
                  camera: camera,
                  buses: widget.buses,
                  selectedId: widget.selectedId,
                  colors: colors,
                  devicePixelRatio: devicePixelRatio,
                  dotZoom: BusLayer.dotZoom,
                  sprites: _sprites,
                  frame: _frame,
                  visible: widget.visible,
                  held: _held,
                  hovered: widget.hovered,
                  repaint: _repaints,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Which bus a [BusLayer] drew at a point of the map in its last frame,
/// for a layer under the buses whose taps should give way to them.
class BusHits {
  BusFrame? _frame;

  /// The bus drawn nearest [point], in the map's screen space, within
  /// [BusLayer.hitRadius]; null when none is, or the buses are hidden.
  String? at(Offset point) => _frame?.nearest(point, BusLayer.hitRadius);

  /// The bus drawn under a tap [at] a point of a marker's tap target, a
  /// square of side [target] centred on [marker]'s place under [camera]: the
  /// buses are drawn over the markers, so a bus there wins the tap.
  String? underTap(
    Offset at, {
    required MapCamera camera,
    required LatLng marker,
    required double target,
  }) => this.at(
    projectToScreen(camera, marker) + at - Offset(target / 2, target / 2),
  );

  /// Changes each time the buses are drawn anew or cleared, so a reader can
  /// tell [at] may answer differently.
  int get version => _frame?.version ?? -1;

  void _release(BusFrame frame) {
    if (identical(_frame, frame)) _frame = null;
  }
}
