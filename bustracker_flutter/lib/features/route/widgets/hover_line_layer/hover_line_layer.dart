import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart' show RouteDirection;
import 'package:bustracker_core/bustracker_core.dart' show SimplifiedRoute;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/features/route/widgets/route_line_layer/route_line_layer.dart';
import 'package:bustracker_flutter/services/route_shape_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// A soft glow under the line of the bus a mouse pointer is over ([bus]),
/// when it is one of [lines], the route lines the map draws; nothing for a
/// line it does not draw. A `FlutterMap` child, under the route line
/// layers, that rebuilds only when [bus] changes.
///
/// [lineOf] says which line, and in which direction if known, the bus is
/// running. The glow follows the line's shape from [RouteShapeService],
/// the one the line layers load; a shape still loading is waited for, and
/// the glow drawn when it comes if the bus is still hovered.
class HoverLineLayer extends StatefulWidget {
  const HoverLineLayer({
    super.key,
    required this.lines,
    required this.bus,
    required this.lineOf,
  });

  final List<RouteLineSpec> lines;
  final ValueListenable<String?> bus;
  final ({String lineId, RouteDirection? direction})? Function(String plate)
  lineOf;

  /// The glow's width and opacity.
  static const width = 14.0;
  static const alpha = 0.35;

  @override
  State<HoverLineLayer> createState() => HoverLineLayerState();
}

class HoverLineLayerState extends State<HoverLineLayer> {
  final _shapes = locator<RouteShapeService>();

  /// The layer last built and what it was built from, so a rebuild for the
  /// same line hands flutter_map the same layer.
  Widget? _built;
  RouteLineSpec? _builtSpec;
  SimplifiedRoute? _builtRoute;

  /// The shape being waited for, so it is asked for once.
  (String, RouteDirection)? _awaiting;

  /// The line the glow was last drawn along, or null for none.
  @visibleForTesting
  RouteLineSpec? get debugGlowing => _builtSpec;

  /// [plate]'s line as one of [HoverLineLayer.lines]: in its direction when
  /// known, else the most strongly drawn.
  RouteLineSpec? _specOf(String plate) {
    final line = widget.lineOf(plate);
    if (line == null) return null;
    final lineId = line.lineId.toLowerCase();
    RouteLineSpec? best;
    for (final spec in widget.lines) {
      if (spec.lineId.toLowerCase() != lineId) continue;
      if (line.direction != null && spec.direction == line.direction) {
        return spec;
      }
      if (best == null || spec.weight.index < best.weight.index) best = spec;
    }
    return best;
  }

  /// Waits for [spec]'s shape, then draws the glow if it is still wanted.
  void _await(RouteLineSpec spec) {
    final key = (spec.lineId, spec.direction);
    if (_awaiting == key) return;
    _awaiting = key;
    unawaited(
      _shapes.shape(spec.lineId, spec.direction).then((route) {
        if (!mounted || _awaiting != key) return;
        _awaiting = null;
        if (route != null) setState(() {});
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: widget.bus,
      builder: (context, plate, _) {
        final spec = plate == null ? null : _specOf(plate);
        final route = spec == null
            ? null
            : _shapes.cached(spec.lineId, spec.direction);
        if (spec != null && route == null) _await(spec);
        if (spec == null || route == null) {
          _builtSpec = null;
          _builtRoute = null;
          return _built = const SizedBox.shrink();
        }
        final built = _built;
        if (built != null &&
            spec == _builtSpec &&
            identical(route, _builtRoute)) {
          return built;
        }
        _builtSpec = spec;
        _builtRoute = route;
        return _built = PolylineLayer(
          polylines: [
            Polyline(
              points: [
                for (final point in route.line.points)
                  LatLng(point.lat, point.lon),
              ],
              strokeWidth: HoverLineLayer.width,
              color: spec.colour.withValues(alpha: HoverLineLayer.alpha),
            ),
          ],
        );
      },
    );
  }
}
