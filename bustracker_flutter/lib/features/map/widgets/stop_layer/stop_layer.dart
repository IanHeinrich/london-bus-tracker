import 'package:bustracker_client/bustracker_client.dart' show BusStop;
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_square.dart';
import 'package:bustracker_flutter/ui/common/hover/hover_region.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart'
    show BusHits;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Bus stops on the map, and taps on them reported by NaPTAN id to
/// [onTap]:
///
/// * [stops], from [minZoom] in, as small plain dots below [squareZoom] and
///   as small lettered squares ([StopSquare]) from it;
/// * [dots], a focused route's stops, as white dots ringed in [dotColour]
///   at any zoom, large enough to read over the line from zoom 12 to 17
///   and each with a [dotTarget] tap target. A tap there that [busHits]
///   finds a bus at goes to [onBusTap] instead: the buses drawn over the
///   dots win.
///
/// Each square's key is [keyFor] its NaPTAN id, each route dot's
/// [dotKeyFor] and each plain dot's [plainKeyFor].
///
/// A mouse pointer over a marker shows the click cursor, and coming into
/// and leaving it are reported to [onHover] by NaPTAN id.
///
/// [stops] fade in over [fadeDuration] when they first show and each time
/// the zoom passes [minZoom] inward, and fade out over it, as they last
/// were, when the zoom passes it outward; fading out, they take no taps.
/// Brought back mid-fade, they fade in from where the fade had reached,
/// still as they were until [stops] has others or the fade ends, so stops
/// held over a change of focus never stay.
///
/// The markers are built again only when what they show changes: the
/// stops and dots (compared stop by stop), the colours, and whether the
/// zoom is past [minZoom] and past [squareZoom]. A camera move alone hands
/// flutter_map the same layers, so they keep their projected points.
class StopLayer extends StatefulWidget {
  const StopLayer({
    super.key,
    this.stops = const [],
    this.dots = const [],
    this.dotColour,
    required this.minZoom,
    required this.onTap,
    required this.busHits,
    required this.onBusTap,
    this.onHover,
  });

  /// From this zoom in, [stops] are lettered squares; below it, plain dots.
  static const squareZoom = 15.0;

  /// A plain dot's diameter, in logical pixels.
  static const plainDotSize = 8.0;

  /// A plain dot's ring width, in logical pixels.
  static const plainDotRing = 1.0;

  /// The side of a plain dot's tap target, in logical pixels.
  static const plainDotTarget = 32.0;

  /// A route stop dot's diameter, in logical pixels: wider than the
  /// boldest route line with its casing (9).
  static const dotSize = 14.0;

  /// A route stop dot's ring width, in logical pixels.
  static const dotRing = 3.0;

  /// The side of a route stop dot's tap target, in logical pixels.
  static const dotTarget = 36.0;

  /// How long [stops] take to fade in or out as the zoom passes [minZoom].
  static const fadeDuration = Duration(milliseconds: 250);

  /// The zoom at which [stops] appear.
  final double minZoom;

  final List<BusStop> stops;
  final List<BusStop> dots;

  /// The dots' fill; the badge colour when null.
  final Color? dotColour;
  final ValueChanged<String> onTap;

  final BusHits busHits;
  final ValueChanged<String> onBusTap;

  /// A mouse pointer came into (true) or left (false) a stop's marker.
  final void Function(String naptanId, bool inside)? onHover;

  static Key keyFor(String naptanId) => ValueKey('stop:$naptanId');

  static Key dotKeyFor(String naptanId) => ValueKey('stop-dot:$naptanId');

  static Key plainKeyFor(String naptanId) => ValueKey('stop-plain:$naptanId');

  @override
  State<StopLayer> createState() => _StopLayerState();
}

/// How the layer draws [StopLayer.stops] at the current zoom.
enum _StopStyle { hidden, plain, square }

class _StopLayerState extends State<StopLayer>
    with SingleTickerProviderStateMixin {
  /// [StopLayer.stops]' opacity.
  late final _fade = AnimationController(
    vsync: this,
    duration: StopLayer.fadeDuration,
  )..addStatusListener(_onFadeStatus);

  /// The layers last built, and what they were built from, with the stops
  /// and dots as first handed over: the same lists while they hold the same.
  Widget? _built;
  Object? _builtFrom;
  List<BusStop> _stopList = const [];
  List<BusStop> _dotList = const [];
  _StopStyle? _style;

  /// [StopLayer.stops]' markers, or null for none; held as they were while
  /// they fade out.
  Widget? _stops;

  /// The empty [StopLayer.stops] the zoom came back in to mid-fade, which
  /// [_stops] are held over until it changes or the fade in ends.
  List<BusStop>? _heldOver;

  /// Whether [_stops] fade in when next there are some: at first, and
  /// after the zoom hid them.
  bool _fadeIn = true;

  /// The camera at the last build, for placing a tap on a dot.
  late MapCamera _camera;

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera = MapCamera.of(context);
    final colors = context.palette.busMarkers;
    final widget = this.widget;
    final style = camera.zoom < widget.minZoom
        ? _StopStyle.hidden
        : camera.zoom < StopLayer.squareZoom
        ? _StopStyle.plain
        : _StopStyle.square;
    if (!listEquals(widget.stops, _stopList)) _stopList = widget.stops;
    if (!listEquals(widget.dots, _dotList)) _dotList = widget.dots;
    final from = (
      style,
      colors,
      _stopList,
      _dotList,
      widget.dotColour,
      widget.onTap,
      widget.busHits,
      widget.onBusTap,
      widget.onHover,
    );
    final built = _built;
    if (built != null && from == _builtFrom) return built;
    _builtFrom = from;
    final wasHidden = _style == null || _style == _StopStyle.hidden;
    _style = style;
    if (style == _StopStyle.hidden) {
      if (!wasHidden) _hideStops();
    } else {
      _showStops(style: style, wasHidden: wasHidden);
    }
    return _built = _layers(colors: colors, hidden: style == _StopStyle.hidden);
  }

  /// The zoom has hidden [StopLayer.stops]: those drawn fade out as they
  /// are.
  void _hideStops() {
    _heldOver = null;
    if (_stops == null || _fade.value == 0) {
      _stops = null;
      _fade.value = 0;
    } else {
      _fade.reverse();
    }
  }

  /// [StopLayer.stops] show in [style]: built afresh unless held over, and
  /// faded in if due.
  void _showStops({required _StopStyle style, required bool wasHidden}) {
    final stops = _stopList;
    if (wasHidden && _stops != null && stops.isEmpty) _heldOver = stops;
    if (!identical(stops, _heldOver)) {
      _heldOver = null;
      _stops = _stopMarkers(style: style);
    }
    if (wasHidden) _fadeIn = true;
    if (_fadeIn && _stops != null) {
      _fadeIn = false;
      _fade.forward();
    }
  }

  /// Faded out, the held stops go; faded in, any held over go too.
  void _onFadeStatus(AnimationStatus status) {
    final style = _style;
    if (status.isCompleted &&
        _heldOver != null &&
        style != null &&
        style != _StopStyle.hidden &&
        mounted) {
      setState(() {
        _heldOver = null;
        _stops = _stopMarkers(style: style);
        _built = null;
      });
      return;
    }
    if (!status.isDismissed ||
        _stops == null ||
        _style != _StopStyle.hidden ||
        !mounted) {
      return;
    }
    setState(() {
      _stops = null;
      _built = null;
    });
  }

  /// The route dots under [_stops].
  Widget _layers({required BusMarkerColors colors, required bool hidden}) {
    final dotColour = widget.dotColour;
    final dots = [
      for (final stop in _dotList)
        Marker(
          key: StopLayer.dotKeyFor(stop.naptanId),
          point: LatLng(stop.lat, stop.lon),
          width: StopLayer.dotTarget,
          height: StopLayer.dotTarget,
          child: _StopDot(
            stop: stop,
            size: StopLayer.dotSize,
            ring: dotColour ?? colors.badge,
            ringWidth: StopLayer.dotRing,
            onTap: () => widget.onTap(stop.naptanId),
            onTapAt: (at) => _onDotTap(stop, at),
            onHover: _hoverFor(stop),
          ),
        ),
    ];
    final stops = _stops;
    final layers = [
      if (dots.isNotEmpty) MarkerLayer(markers: dots),
      // The outer boundary keeps a change of opacity from repainting the
      // map, and the inner one keeps it from repainting the stops.
      if (stops != null)
        RepaintBoundary(
          child: IgnorePointer(
            ignoring: hidden,
            child: FadeTransition(
              opacity: _fade,
              child: RepaintBoundary(child: stops),
            ),
          ),
        ),
    ];
    if (layers.isEmpty) return const SizedBox.shrink();
    return Stack(children: layers);
  }

  /// [StopLayer.stops] in [style], or null for none.
  Widget? _stopMarkers({required _StopStyle style}) {
    final markers = [
      for (final stop in _stopList)
        style == _StopStyle.plain ? _plain(stop) : _square(stop),
    ];
    return markers.isEmpty ? null : MarkerLayer(markers: markers);
  }

  /// A tap [at] a point of [stop]'s dot target: the bus drawn there if
  /// any, else the stop.
  void _onDotTap(BusStop stop, Offset at) {
    final plate = widget.busHits.underTap(
      at,
      camera: _camera,
      marker: LatLng(stop.lat, stop.lon),
      target: StopLayer.dotTarget,
    );
    if (plate == null) {
      widget.onTap(stop.naptanId);
    } else {
      widget.onBusTap(plate);
    }
  }

  /// Tells [StopLayer.onHover] of a pointer over [stop]'s marker.
  ValueChanged<bool>? _hoverFor(BusStop stop) {
    final onHover = widget.onHover;
    if (onHover == null) return null;
    return (inside) => onHover(stop.naptanId, inside);
  }

  Marker _plain(BusStop stop) => Marker(
    key: StopLayer.plainKeyFor(stop.naptanId),
    point: LatLng(stop.lat, stop.lon),
    width: StopLayer.plainDotTarget,
    height: StopLayer.plainDotTarget,
    child: _StopDot(
      stop: stop,
      size: StopLayer.plainDotSize,
      ringWidth: StopLayer.plainDotRing,
      onTap: () => widget.onTap(stop.naptanId),
      onHover: _hoverFor(stop),
    ),
  );

  Marker _square(BusStop stop) => StopSquare.marker(
    stop,
    selected: false,
    onTap: () => widget.onTap(stop.naptanId),
    onHover: _hoverFor(stop),
  );
}

/// One stop as a white dot ringed in [ring] (the theme's muted colour when
/// null), in a larger tap target: a focused route's stop, whose touch
/// [onTapAt] places so a bus drawn over it can take it, or a plain stop at
/// low zoom, which [onTap] opens.
class _StopDot extends StatelessWidget {
  const _StopDot({
    required this.stop,
    required this.size,
    this.ring,
    required this.ringWidth,
    required this.onTap,
    this.onTapAt,
    this.onHover,
  });

  final BusStop stop;
  final double size;
  final Color? ring;
  final double ringWidth;
  final ValueChanged<bool>? onHover;

  /// Opens the stop; with [onTapAt], only for accessibility's tap, which
  /// has no position.
  final VoidCallback onTap;

  /// A touch at a point of the dot's target.
  final ValueChanged<Offset>? onTapAt;

  @override
  Widget build(BuildContext context) {
    final onTapAt = this.onTapAt;
    return Semantics(
      button: true,
      label: StopSquare.spoken(stop),
      onTap: onTapAt == null ? null : onTap,
      child: HoverRegion(
        onHover: onHover,
        target: stop.naptanId,
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: onTapAt != null,
          onTap: onTapAt == null ? onTap : null,
          onTapUp: onTapAt == null
              ? null
              : (details) => onTapAt(details.localPosition),
          child: Center(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: ring ?? context.palette.muted,
                  width: ringWidth,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
