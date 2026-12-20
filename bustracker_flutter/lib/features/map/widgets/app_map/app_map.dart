import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/app/app.router.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/map_style_service.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:stacked_services/stacked_services.dart';

/// What moved the camera.
enum CameraMove {
  /// The app, through the map's controller, or the map getting ready.
  app,

  /// The rider dragging the map with one finger (and its fling), or with
  /// two without zooming.
  pan,

  /// The rider zooming: a pinch, a double tap, a double-tap drag, the
  /// scroll wheel.
  zoom,
}

/// Our style's pre-rendered tiles under [children], filling its space,
/// with the attribution over them.
///
/// The tiles are the Daylight or Night style for the theme's brightness,
/// and switch when it changes. Where a tile has not arrived, or the server
/// has none (offline, outside London at close zoom, or in widget tests),
/// [children] sit on the style's plain land colour.
///
/// A tile that failed is asked for again when the app comes back to the
/// foreground, and when the live stream reconnects after failing, the
/// app's sign that the network is back.
///
/// The camera is moved through [controller] when one is given; its owner
/// disposes it. Without one the map makes and disposes its own.
class AppMap extends StatefulWidget {
  const AppMap({
    super.key,
    required this.initialCenter,
    required this.initialZoom,
    this.controller,
    this.children = const [],
    this.onCameraChanged,
  });

  final LatLng initialCenter;
  final double initialZoom;
  final MapController? controller;
  final List<Widget> children;

  /// Told the camera once the map is ready, and again on every move, with
  /// what moved it.
  final void Function(MapCamera camera, CameraMove move)? onCameraChanged;

  /// Every gesture but turning: the map stays north up.
  static const interaction = InteractionOptions(
    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
  );

  @override
  State<AppMap> createState() => _AppMapState();

  /// What [event], a move by the rider, was.
  static CameraMove moveOf(MapEventWithMove event) => switch (event.source) {
    MapEventSource.onDrag ||
    MapEventSource.dragStart ||
    MapEventSource.dragEnd ||
    MapEventSource.flingAnimationController => CameraMove.pan,
    MapEventSource.onMultiFinger ||
    MapEventSource.multiFingerGestureStart ||
    MapEventSource.multiFingerEnd
        when event.oldCamera.zoom == event.camera.zoom =>
      CameraMove.pan,
    _ => CameraMove.zoom,
  };
}

class _AppMapState extends State<AppMap> {
  final _styles = locator<MapStyleService>();
  final _live = locator<LiveService>();
  late final MapController _controller = widget.controller ?? MapController();
  late final AppLifecycleListener _lifecycle;
  Brightness? _brightness;

  /// The base and detail layers for [_brightness]. Kept from one build to
  /// the next, as each owns its tile provider, [_baseTiles] and
  /// [_detailTiles], and disposes it when it goes.
  TileLayer? _base;
  TileLayer? _detail;
  TileProvider? _baseTiles;
  TileProvider? _detailTiles;

  /// How many times the layers have been told to ask again for their
  /// failed tiles.
  int _reloads = 0;

  /// The live stream's state when last heard.
  late LiveConnection _connection = _live.connection;

  /// What moved the camera last, from the map event that comes just before
  /// each position change.
  CameraMove? _gestureMove;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _reloadFailedTiles);
    _live.addListener(_onLiveChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = context.palette.brightness;
    if (brightness != _brightness) {
      _brightness = brightness;
      _baseTiles = _styles.tileProvider();
      _detailTiles = _styles.tileProvider();
      _base = _baseLayer();
      _detail = _detailLayer();
    }
  }

  @override
  void dispose() {
    _live.removeListener(_onLiveChanged);
    _lifecycle.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  void _onLiveChanged() {
    final connection = _live.connection;
    if (connection == LiveConnection.live &&
        _connection == LiveConnection.reconnecting) {
      _reloadFailedTiles();
    }
    _connection = connection;
  }

  /// Gives the layers new options, which makes flutter_map load every
  /// tile's image again. A tile that loaded is still in the image cache
  /// under the same address, so it stays as it is; one that failed was
  /// never kept, so it is fetched again.
  void _reloadFailedTiles() {
    if (!mounted) return;
    setState(() {
      _reloads++;
      _base = _baseLayer();
      _detail = _detailLayer();
    });
  }

  /// The layer for [_brightness] at the zooms drawn everywhere, with
  /// [_baseTiles].
  TileLayer _baseLayer() => _layer(
    key: ValueKey(_brightness),
    tiles: _baseTiles,
    minNativeZoom: MapStyleService.minNativeZoom,
    maxNativeZoom: MapStyleService.maxNativeZoom,
    bounds: MapStyleService.coverage,
  );

  /// The layer for [_brightness] at [MapStyleService.detailZoom], with
  /// [_detailTiles], over the base layer. Within
  /// [MapStyleService.detailCoverage] its tiles cover the base layer's
  /// enlarged ones; outside it, it asks for nothing and the base layer
  /// shows. It shows from half a zoom short of the detail zoom, where that
  /// becomes the nearest one.
  ///
  /// It has no minimum native zoom: flutter_map checks [TileLayer.minZoom]
  /// against the zoom it loads, clamped to the native zooms, so a minimum
  /// of the detail zoom would load detail tiles at every zoom, unseen.
  /// Below the minimum zoom the native zoom is below it too, so nothing is
  /// loaded.
  TileLayer _detailLayer() => _layer(
    key: ValueKey(('detail', _brightness)),
    tiles: _detailTiles,
    minZoom: MapStyleService.detailZoom - 0.5,
    maxNativeZoom: MapStyleService.detailZoom,
    bounds: MapStyleService.detailCoverage,
  );

  /// A layer of our tiles for [_brightness] with [tiles], keyed by [key],
  /// which names the brightness so that a change of style replaces it, and
  /// with it its tile provider.
  ///
  /// The images are 512 px and drawn 256 logical px across, the standard
  /// XYZ size, so the zoom levels are the usual ones: pixel for pixel on a
  /// 2x screen, scaled up by half on a 3x one. Retina mode stays off: with no
  /// `{r}` in the address it would ask for four tiles of the next zoom in
  /// place of each one.
  TileLayer _layer({
    required Key key,
    required TileProvider? tiles,
    double minZoom = 0,
    int minNativeZoom = 0,
    required int maxNativeZoom,
    required LatLngBounds bounds,
  }) => TileLayer(
    key: key,
    urlTemplate: _styles.urlTemplate(_brightness!),
    tileProvider: tiles,
    // Not in the address: changing it is only what asks for a reload.
    additionalOptions: {'reload': '$_reloads'},
    tileDimension: 256,
    minZoom: minZoom,
    minNativeZoom: minNativeZoom,
    maxNativeZoom: maxNativeZoom,
    tileBounds: bounds,
    userAgentPackageName: 'uk.org.heinrich.bustracker',
  );

  void _onMapReady() =>
      widget.onCameraChanged?.call(_controller.camera, CameraMove.app);

  void _onMapEvent(MapEvent event) {
    if (event is MapEventWithMove) _gestureMove = AppMap.moveOf(event);
  }

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    final move = hasGesture
        ? (_gestureMove ?? CameraMove.zoom)
        : CameraMove.app;
    _gestureMove = null;
    widget.onCameraChanged?.call(camera, move);
  }

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        backgroundColor: context.palette.mapLand,
        initialCenter: widget.initialCenter,
        initialZoom: widget.initialZoom,
        interactionOptions: AppMap.interaction,
        // Methods, not closures, so the options compare equal from one
        // build to the next.
        onMapReady: _onMapReady,
        onMapEvent: _onMapEvent,
        onPositionChanged: _onPositionChanged,
      ),
      children: [_base!, _detail!, ...widget.children, const MapAttribution()],
    );
  }
}

/// The map data's attribution in one short line, always visible. Tapping it
/// opens the attribution screen.
class MapAttribution extends StatelessWidget {
  const MapAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomRight,
        child: Semantics(
          button: true,
          link: true,
          label: 'Attribution',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => locator<NavigationService>().navigateTo<void>(
              Routes.attributionView,
            ),
            // A full tap target round the small chip, which sits in its
            // bottom right corner.
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: kMinInteractiveDimension,
                minHeight: kMinInteractiveDimension,
              ),
              child: Align(
                alignment: Alignment.bottomRight,
                widthFactor: 1,
                heightFactor: 1,
                child: Container(
                  margin: const EdgeInsets.all(4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: palette.card.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    MapStyleService.attribution,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: palette.muted),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
