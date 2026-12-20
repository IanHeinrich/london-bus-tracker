import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bustracker_client/bustracker_client.dart' show RouteDirection;
import 'package:bustracker_core/bustracker_core.dart'
    show
        BundleLine,
        LineBundle,
        SimplifiedRoute,
        bundleLines,
        offsetPolylineCapacity,
        offsetPolylineInto,
        strandOffset;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/features/route/widgets/route_line_layer/route_line_layer.dart';
import 'package:bustracker_flutter/services/route_shape_service.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/repaint_notifier.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// A line in one direction, as a bundle names it.
typedef BundleKey = (String lineId, RouteDirection direction);

/// Several route lines on the map at once, as a stop's are: where they run
/// between the same two stops they are drawn once, side by side in their
/// colours like a Tube map, rather than over each other (core's
/// [bundleLines]). A `FlutterMap` child, for two or more [lines]; one line
/// alone is a [RouteLineLayer]'s.
///
/// The strand order is the order of [lines], so the same line keeps the
/// same side of the same other line. Each line is drawn as soon as its
/// shape has loaded from [RouteShapeService], on its own until its stops
/// have loaded too, and then in the bundles it shares; one with no shape is
/// left out. A shape or stops that failed to load are asked for again once
/// the service's wait is over. When the set of lines changes, the lines
/// drawn before go at once.
///
/// The bundles are worked out when the lines drawn change or one of them
/// loads, at most once per [rebundleDelay] while they load, not as the
/// camera moves, on another isolate when the lines have more than
/// [isolateAbove] points between them. Their strands are projected, offset
/// and built into paths once per [zoomStep] of zoom; panning only moves the
/// paths, and a pinch between steps scales them.
class LineBundleLayer extends StatefulWidget {
  const LineBundleLayer({super.key, required this.lines});

  final List<RouteLineSpec> lines;

  /// A strand's width, and how far apart strands are, in logical pixels.
  static const strandWidth = 4.0;

  /// The dark edge on each side of a bundle, in logical pixels.
  static const casingWidth = 1.0;

  /// The zoom steps at which the strands are built again.
  static const zoomStep = 0.25;

  /// The most points the lines may have between them to be bundled on the
  /// UI isolate. A dozen lines through a busy stop, about 1,500 simplified
  /// points, took 1-3 ms on a desktop, several times that on a phone, and
  /// starting an isolate costs about 2 ms.
  static const isolateAbove = 1000;

  /// How long after a line loads the bundles are worked out again, so a
  /// burst of lines loading together is bundled once.
  static const rebundleDelay = Duration(milliseconds: 50);

  @override
  State<LineBundleLayer> createState() => LineBundleLayerState();
}

class LineBundleLayerState extends State<LineBundleLayer> {
  final _shapes = locator<RouteShapeService>();

  /// The lines the bundles are for, in strand order, and the bundles.
  List<BundleKey> _keys = const [];
  List<LineBundle<BundleKey>> _bundles = const [];

  /// What has loaded of each of [_keys], what is being asked for, and when
  /// what failed is asked for again.
  final _routes = <BundleKey, SimplifiedRoute>{};
  final _stops = <BundleKey, LineStops?>{};
  final _askingShape = <BundleKey>{};
  final _askingStops = <BundleKey>{};
  final _retries = <BundleKey, Timer>{};

  /// The pending rebundle, and a count that drops the answer of any
  /// bundling started before the latest change.
  Timer? _rebundle;
  int _bundling = 0;

  /// Each line's colour, from [LineBundleLayer.lines].
  Map<BundleKey, Color> _colours = const {};

  /// The strands as last built: at [_pathZoom], relative to [_pathOrigin]
  /// (world pixels at that zoom), for [_pathsOf].
  double? _pathZoom;
  Offset _pathOrigin = Offset.zero;
  List<_BundlePaths> _paths = const [];
  List<LineBundle<BundleKey>>? _pathsOf;
  int _pathBuilds = 0;

  /// What the painter draws with, set at each build.
  MapCamera? _camera;
  late Color _casing;
  BusMarkerColors? _casingFrom;

  final _repaint = RepaintNotifier();
  late final _painter = _BundlePainter(this, repaint: _repaint);
  Widget? _built;

  /// The lines of each bundle drawn, in strand order.
  @visibleForTesting
  List<List<BundleKey>> get debugBundles => [
    for (final bundle in _bundles) bundle.lines,
  ];

  /// Every strand's path, bundle by bundle.
  @visibleForTesting
  List<ui.Path> get debugStrandPaths => [
    for (final bundle in _paths) ...bundle.strands,
  ];

  /// How many times the paths have been built.
  @visibleForTesting
  int get debugPathBuilds => _pathBuilds;

  @override
  void initState() {
    super.initState();
    _takeLines();
  }

  @override
  void didUpdateWidget(LineBundleLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _takeLines();
  }

  @override
  void dispose() {
    _bundling++;
    _rebundle?.cancel();
    for (final retry in _retries.values) {
      retry.cancel();
    }
    _repaint.dispose();
    super.dispose();
  }

  /// Takes the colours of [LineBundleLayer.lines], and bundles them again
  /// if the lines or their order changed. Lines no longer drawn are
  /// dropped at once.
  void _takeLines() {
    final specs = widget.lines;
    _colours = {
      for (final spec in specs) (spec.lineId, spec.direction): spec.colour,
    };
    final keys = [for (final spec in specs) (spec.lineId, spec.direction)];
    if (listEquals(keys, _keys)) return;
    final wanted = keys.toSet();
    if (!_sameSet(wanted, _keys)) {
      _bundling++;
      _bundles = const [];
      _routes.removeWhere((key, _) => !wanted.contains(key));
      _stops.removeWhere((key, _) => !wanted.contains(key));
      _retries.removeWhere((key, retry) {
        if (wanted.contains(key)) return false;
        retry.cancel();
        return true;
      });
    }
    _keys = keys;
    for (final key in keys) {
      _fetch(key);
    }
    _scheduleBundle();
  }

  static bool _sameSet(Set<BundleKey> a, List<BundleKey> b) =>
      a.length == b.length && b.every(a.contains);

  /// Asks for whatever of [key] has not loaded and is not being asked for.
  void _fetch(BundleKey key) {
    if (!_routes.containsKey(key) && _askingShape.add(key)) {
      unawaited(_fetchShape(key));
    }
    if (!_stops.containsKey(key) && _askingStops.add(key)) {
      unawaited(_fetchStops(key));
    }
  }

  Future<void> _fetchShape(BundleKey key) async {
    final route = await _shapes.shape(key.$1, key.$2);
    _askingShape.remove(key);
    if (!mounted || !_keys.contains(key)) return;
    if (route == null) {
      _retryLater(key, _shapes.shapeRetryIn(key.$1, key.$2));
      return;
    }
    _routes[key] = route;
    _scheduleBundle();
  }

  Future<void> _fetchStops(BundleKey key) async {
    final stops = await _shapes.stops(key.$1, key.$2);
    _askingStops.remove(key);
    if (!mounted || !_keys.contains(key)) return;
    final retry = stops == null ? _shapes.stopsRetryIn(key.$1, key.$2) : null;
    if (retry != null) {
      _retryLater(key, retry);
      return;
    }
    // Null here: the server has none, and the line is drawn on its own.
    _stops[key] = stops;
    if (_routes.containsKey(key)) _scheduleBundle();
  }

  /// Asks for what of [key] failed again after [wait]; never when null,
  /// for what the server has none of.
  void _retryLater(BundleKey key, Duration? wait) {
    if (wait == null) return;
    _retries[key]?.cancel();
    _retries[key] = Timer(wait, () {
      _retries.remove(key);
      if (mounted && _keys.contains(key)) _fetch(key);
    });
  }

  void _scheduleBundle() {
    _rebundle ??= Timer(LineBundleLayer.rebundleDelay, () {
      _rebundle = null;
      unawaited(_bundleLoaded());
    });
  }

  /// Bundles the lines whose shapes have loaded, with their stops where
  /// those have. A later call wins.
  Future<void> _bundleLoaded() async {
    final run = ++_bundling;
    final lines = [
      for (final key in _keys)
        if (_routes[key] case final route?)
          BundleLine(
            key: key,
            line: route.line,
            stops: _stops[key]?.bundleStops ?? const [],
          ),
    ];
    final List<LineBundle<BundleKey>> bundles;
    try {
      bundles = lines.isEmpty ? const [] : await _bundle(lines);
    } on Object catch (error) {
      debugPrint('Map: the shared roads could not be worked out: $error');
      return;
    }
    if (!mounted || run != _bundling) return;
    setState(() => _bundles = bundles);
  }

  /// [bundleLines] of [lines], on another isolate if they have more than
  /// [LineBundleLayer.isolateAbove] points, or here if that isolate fails.
  static Future<List<LineBundle<BundleKey>>> _bundle(
    List<BundleLine<BundleKey>> lines,
  ) async {
    var points = 0;
    for (final line in lines) {
      points += line.line.points.length;
    }
    if (points <= LineBundleLayer.isolateAbove) return bundleLines(lines);
    try {
      return await Isolate.run(() => bundleLines(lines));
    } on Object {
      return bundleLines(lines);
    }
  }

  /// Builds the strands again if the bundles changed or [camera]'s zoom is
  /// on another [LineBundleLayer.zoomStep].
  void _syncPaths(MapCamera camera) {
    const step = LineBundleLayer.zoomStep;
    final zoom = (camera.zoom / step).round() * step;
    if (zoom == _pathZoom && identical(_bundles, _pathsOf)) return;
    _pathZoom = zoom;
    _pathsOf = _bundles;
    _pathBuilds++;
    final bundles = _bundles;
    if (bundles.isEmpty) {
      _paths = const [];
      return;
    }
    final anchor = bundles.first.points.first;
    // Points are kept relative to an origin near them: world pixels run to
    // tens of millions, past what a path's single floats hold to a pixel.
    final origin = _pathOrigin = camera.projectAtZoom(
      LatLng(anchor.lat, anchor.lon),
      zoom,
    );
    var longest = 0;
    for (final bundle in bundles) {
      if (bundle.points.length > longest) longest = bundle.points.length;
    }
    final world = Float64List(longest * 2);
    final offset = Float64List(offsetPolylineCapacity(longest));
    _paths = [
      for (final bundle in bundles)
        _bundlePaths(bundle, camera, zoom, origin, world, offset),
    ];
  }

  static _BundlePaths _bundlePaths(
    LineBundle<BundleKey> bundle,
    MapCamera camera,
    double zoom,
    Offset origin,
    Float64List world,
    Float64List offset,
  ) {
    final points = bundle.points;
    for (var i = 0; i < points.length; i++) {
      final p = camera.projectAtZoom(
        LatLng(points[i].lat, points[i].lon),
        zoom,
      );
      world[2 * i] = p.dx - origin.dx;
      world[2 * i + 1] = p.dy - origin.dy;
    }
    final road = Float64List.sublistView(world, 0, points.length * 2);
    final count = bundle.lines.length;
    final strands = <ui.Path>[];
    final starts = <Offset?>[];
    for (var i = 0; i < count; i++) {
      final written = offsetPolylineInto(
        road,
        strandOffset(i, count, LineBundleLayer.strandWidth),
        offset,
      );
      strands.add(_path(offset, written));
      starts.add(written == 0 ? null : Offset(offset[0], offset[1]));
    }
    return _BundlePaths(
      bundle.lines,
      _path(road, road.length >> 1),
      strands,
      starts,
    );
  }

  /// How the paths are drawn under the current camera: scaled by the
  /// zoom's ratio to the one they were built at, then moved by the offset.
  ({Offset translate, double scale})? _transform() {
    final camera = _camera;
    final zoom = _pathZoom;
    if (camera == null || zoom == null) return null;
    final scale = camera.getZoomScale(camera.zoom, zoom);
    final pixelOrigin =
        camera.projectAtZoom(camera.center) -
        camera.nonRotatedSize.center(Offset.zero);
    return (translate: _pathOrigin * scale - pixelOrigin, scale: scale);
  }

  /// Where on screen the last frame drew the first point of strand
  /// [strand] of bundle [bundle], or null if it drew none.
  @visibleForTesting
  Offset? debugStrandStart(int bundle, int strand) {
    final transform = _transform();
    if (transform == null || bundle >= _paths.length) return null;
    final starts = _paths[bundle].starts;
    if (strand >= starts.length) return null;
    final start = starts[strand];
    if (start == null) return null;
    return start * transform.scale + transform.translate;
  }

  /// The first [count] points of [xy] as a path.
  static ui.Path _path(Float64List xy, int count) {
    final path = ui.Path();
    if (count == 0) return path;
    path.moveTo(xy[0], xy[1]);
    for (var i = 1; i < count; i++) {
      path.lineTo(xy[2 * i], xy[2 * i + 1]);
    }
    return path;
  }

  /// The darker of the marker colours' badge and casing, which edges the
  /// bundles in either theme.
  static Color _casingOf(BusMarkerColors colors) =>
      colors.badge.computeLuminance() < colors.casing.computeLuminance()
      ? colors.badge
      : colors.casing;

  @override
  Widget build(BuildContext context) {
    final camera = _camera = MapCamera.of(context);
    final colors = context.palette.busMarkers;
    if (!identical(colors, _casingFrom)) {
      _casingFrom = colors;
      _casing = _casingOf(colors);
    }
    _syncPaths(camera);
    _repaint.repaint();
    return _built ??= IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox.expand(child: CustomPaint(painter: _painter)),
      ),
    );
  }
}

/// One bundle's paths: the road for its casing, and a strand per line.
class _BundlePaths {
  _BundlePaths(this.lines, this.road, this.strands, this.starts);

  final List<BundleKey> lines;
  final ui.Path road;
  final List<ui.Path> strands;

  /// Each strand's first point, as in [strands]; null for an empty one.
  final List<Offset?> starts;
}

/// Paints a [LineBundleLayerState]'s paths where its camera puts them:
/// every bundle's casing, then every strand over them, so no casing cuts
/// a strand where bundles meet.
class _BundlePainter extends CustomPainter {
  _BundlePainter(this.layer, {required Listenable super.repaint});

  final LineBundleLayerState layer;

  final _paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final paths = layer._paths;
    final transform = layer._transform();
    if (transform == null || paths.isEmpty) return;
    canvas
      ..save()
      ..translate(transform.translate.dx, transform.translate.dy)
      ..scale(transform.scale);
    const strand = LineBundleLayer.strandWidth;
    _paint.color = layer._casing;
    for (final bundle in paths) {
      _paint.strokeWidth =
          bundle.strands.length * strand + 2 * LineBundleLayer.casingWidth;
      canvas.drawPath(bundle.road, _paint);
    }
    _paint.strokeWidth = strand;
    final colours = layer._colours;
    for (final bundle in paths) {
      for (var i = 0; i < bundle.strands.length; i++) {
        final colour = colours[bundle.lines[i]];
        if (colour == null) continue;
        _paint.color = colour;
        canvas.drawPath(bundle.strands[i], _paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BundlePainter oldDelegate) => false;
}
