import 'dart:async';
import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart' show RouteDirection;
import 'package:bustracker_core/bustracker_core.dart' show RouteLine;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/route_shape_service.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// How strongly one route line is drawn.
enum RouteLineWeight {
  /// The line the focus is about: wide, cased, on top.
  bold,

  /// One of several lines shown equally, as at a stop with no filter.
  normal,

  /// In the background: the other direction, or lines filtered out.
  faint,
}

/// One line in one direction to draw, in [colour].
@immutable
class RouteLineSpec {
  const RouteLineSpec({
    required this.lineId,
    required this.direction,
    required this.colour,
    this.weight = RouteLineWeight.bold,
    this.arrows = false,
  });

  final String lineId;
  final RouteDirection direction;
  final Color colour;
  final RouteLineWeight weight;

  /// Whether arrowheads show the direction of travel along it.
  final bool arrows;

  @override
  bool operator ==(Object other) =>
      other is RouteLineSpec &&
      other.lineId == lineId &&
      other.direction == direction &&
      other.colour == colour &&
      other.weight == weight &&
      other.arrows == arrows;

  @override
  int get hashCode => Object.hash(lineId, direction, colour, weight, arrows);
}

/// Route lines on the map, for a focused route, bus or stop: each of
/// [lines] in its colour and weight, faint ones underneath, with arrowheads
/// where asked. A `FlutterMap` child. Each is drawn once its shape has
/// loaded from [RouteShapeService]; one the server has no shape for is left
/// out, and one that failed to load is asked for again once the service's
/// wait is over.
class RouteLineLayer extends StatefulWidget {
  const RouteLineLayer({super.key, required this.lines});

  final List<RouteLineSpec> lines;

  /// How far apart the arrowheads are along the line, at most
  /// [maxArrows] of them.
  static const arrowSpacingMetres = 500.0;
  static const maxArrows = 40;

  @override
  State<RouteLineLayer> createState() => _RouteLineLayerState();
}

class _RouteLineLayerState extends State<RouteLineLayer> {
  final _shapes = locator<RouteShapeService>();
  final _loaded = <(String, RouteDirection), RouteLine?>{};
  final _asked = <(String, RouteDirection)>{};
  final _retries = <(String, RouteDirection), Timer>{};

  @override
  void initState() {
    super.initState();
    _loadMissing();
  }

  @override
  void didUpdateWidget(RouteLineLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wanted = {
      for (final spec in widget.lines) (spec.lineId, spec.direction),
    };
    _loaded.removeWhere((key, _) => !wanted.contains(key));
    _asked.removeWhere((key) => !wanted.contains(key));
    _retries.removeWhere((key, retry) {
      if (wanted.contains(key)) return false;
      retry.cancel();
      return true;
    });
    _loadMissing();
  }

  @override
  void dispose() {
    for (final retry in _retries.values) {
      retry.cancel();
    }
    super.dispose();
  }

  void _loadMissing() {
    for (final spec in widget.lines) {
      final key = (spec.lineId, spec.direction);
      if (_asked.add(key)) unawaited(_load(key));
    }
  }

  Future<void> _load((String, RouteDirection) key) async {
    final route = await _shapes.shape(key.$1, key.$2);
    // Dropped while it loaded: no longer drawn.
    if (!mounted || !_asked.contains(key)) return;
    if (route == null) {
      final wait = _shapes.shapeRetryIn(key.$1, key.$2);
      if (wait == null) {
        // Turned away as busy, or the server has none: asked for again on
        // the next rebuild.
        _asked.remove(key);
        return;
      }
      _retries[key]?.cancel();
      _retries[key] = Timer(wait, () {
        _retries.remove(key);
        unawaited(_load(key));
      });
      return;
    }
    setState(() => _loaded[key] = route.line);
  }

  static List<LatLng> _points(RouteLine line) => [
    for (final point in line.points) LatLng(point.lat, point.lon),
  ];

  /// The layers last built, and what they were built from, so that a
  /// rebuild of the map hands flutter_map the same widgets and it keeps
  /// its projected lines.
  Widget? _built;
  List<RouteLineSpec>? _builtSpecs;
  List<RouteLine?>? _builtLines;
  BusMarkerColors? _builtColors;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette.busMarkers;
    final specs = widget.lines;
    final lines = [
      for (final spec in specs) _loaded[(spec.lineId, spec.direction)],
    ];
    final built = _built;
    if (built != null &&
        listEquals(specs, _builtSpecs) &&
        listEquals(lines, _builtLines) &&
        identical(colors, _builtColors)) {
      return built;
    }
    _builtSpecs = specs;
    _builtLines = lines;
    _builtColors = colors;
    return _built = _layers(specs, lines, colors);
  }

  Widget _layers(
    List<RouteLineSpec> specs,
    List<RouteLine?> lines,
    BusMarkerColors colors,
  ) {
    final polylines = <Polyline>[];
    final arrows = <Marker>[];
    for (final weight in [
      RouteLineWeight.faint,
      RouteLineWeight.normal,
      RouteLineWeight.bold,
    ]) {
      for (var i = 0; i < specs.length; i++) {
        final spec = specs[i];
        final line = lines[i];
        if (line == null || spec.weight != weight) continue;
        polylines.add(_polyline(spec, line, colors));
        if (spec.arrows) arrows.addAll(_arrows(line, spec.colour));
      }
    }
    return Stack(
      children: [
        Positioned.fill(child: PolylineLayer(polylines: polylines)),
        if (arrows.isNotEmpty)
          Positioned.fill(child: MarkerLayer(markers: arrows)),
      ],
    );
  }

  static Polyline _polyline(
    RouteLineSpec spec,
    RouteLine line,
    BusMarkerColors colors,
  ) => switch (spec.weight) {
    RouteLineWeight.bold => Polyline(
      points: _points(line),
      strokeWidth: 6,
      color: spec.colour,
      borderStrokeWidth: 1.5,
      borderColor: colors.casing,
    ),
    RouteLineWeight.normal => Polyline(
      points: _points(line),
      strokeWidth: 4,
      color: spec.colour,
      borderStrokeWidth: 1,
      borderColor: colors.casing,
    ),
    RouteLineWeight.faint => Polyline(
      points: _points(line),
      strokeWidth: 3,
      color: spec.colour.withValues(alpha: 0.35),
    ),
  };

  List<Marker> _arrows(RouteLine line, Color colour) {
    final count = math.min(
      RouteLineLayer.maxArrows,
      (line.length / RouteLineLayer.arrowSpacingMetres).floor(),
    );
    if (count < 1) return const [];
    final step = line.length / (count + 1);
    final ink = LineColours.textOn(colour);
    return [for (var i = 1; i <= count; i++) _arrow(line, step * i, ink)];
  }

  static Marker _arrow(RouteLine line, double s, Color ink) {
    final point = line.pointAt(s);
    return Marker(
      point: LatLng(point.lat, point.lon),
      width: 12,
      height: 12,
      child: IgnorePointer(
        child: Transform.rotate(
          angle: line.headingAt(s) * math.pi / 180,
          child: Icon(Icons.navigation, size: 10, color: ink),
        ),
      ),
    );
  }
}
