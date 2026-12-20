import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show Brightness;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// The map's own Daylight and Night styles, drawn on our server into image
/// tiles.
///
/// The styles' JSON in `assets/map/` is what the server's tile pipeline
/// renders from; the phone only shows the images. Tiles are 512 px WebP
/// (the @2x of 256) at `<tiles>/tiles/v1/<light|dark>/{z}/{x}/{y}.webp`,
/// from [minNativeZoom] to [maxNativeZoom] within [coverage], and at
/// [detailZoom] within [detailCoverage]. A tile the server does not have
/// answers 404.
///
/// The tiles are public static files, so every build uses production's
/// unless `--dart-define=TILES_URL` says otherwise: the API server in
/// development has none.
class MapStyleService {
  MapStyleService({TileProvider Function()? tiles, String? tilesUrl})
    : _tiles = tiles ?? _network,
      _tilesUrl = tilesUrl ?? _definedTilesUrl;

  /// The map data's attribution: our tiles are rendered from OpenStreetMap
  /// data in the OpenMapTiles schema (deploy/tiles).
  static const attribution = '© OpenMapTiles © OpenStreetMap contributors';

  /// Where the tiles are when `TILES_URL` is not defined.
  static const productionTilesUrl = 'https://api.londonbustracker.co.uk/';

  /// The widest zoom drawn: below it, these tiles are shown smaller.
  static const minNativeZoom = 8;

  /// The closest zoom drawn everywhere: past it, these tiles are shown
  /// larger.
  static const maxNativeZoom = 16;

  /// The one zoom closer than [maxNativeZoom] that is drawn, and only
  /// within [detailCoverage]: past it, these tiles are shown larger.
  static const detailZoom = 17;

  /// The service area. No tile outside it exists at any zoom, so none is
  /// asked for.
  static final coverage = LatLngBounds(
    const LatLng(50.9, -1.3),
    const LatLng(52.1, 1.0),
  );

  /// Inner London, fare zones 1 and 2: the only tiles at [detailZoom].
  /// The `inner-london` band in deploy/tiles/render_tiles.py.
  static final detailCoverage = LatLngBounds(
    const LatLng(51.45, -0.26),
    const LatLng(51.575, 0.06),
  );

  /// The most the tiles kept on the phone between runs may take up.
  static const cacheSize = 200 * 1000 * 1000;

  final TileProvider Function() _tiles;
  final String _tilesUrl;

  static String get _definedTilesUrl {
    const fromEnvironment = String.fromEnvironment('TILES_URL');
    return fromEnvironment.isNotEmpty ? fromEnvironment : productionTilesUrl;
  }

  /// The path segment that names the style for [brightness].
  static String styleName(Brightness brightness) =>
      brightness == Brightness.dark ? 'dark' : 'light';

  /// The tile address for [brightness], in flutter_map's template form.
  String urlTemplate(Brightness brightness) {
    final base = _tilesUrl.endsWith('/') ? _tilesUrl : '$_tilesUrl/';
    return '${base}tiles/v1/${styleName(brightness)}/{z}/{x}/{y}.webp';
  }

  /// A new tile provider. Each tile layer disposes the one it is given, so
  /// every layer needs its own.
  TileProvider tileProvider() => _tiles();

  /// One disk cache for the whole run, shared by every provider.
  static final _cache = _GuardedDiskCache();

  /// Fetches over HTTP through the disk cache, which keeps each tile for as
  /// long as the server's Cache-Control allows. A tile that fails, a 404 or
  /// no network alike, becomes a transparent one without a log line, so
  /// the map's land colour shows through. It is not cached, in memory or on
  /// disk, so the map asks for it again when it next needs it.
  static TileProvider _network() => NetworkTileProvider(
    silenceExceptions: true,
    attemptDecodeOfHttpErrorResponses: false,
    cachingProvider: _cache,
  );
}

/// flutter_map's built-in disk cache, or no disk cache if it cannot start.
///
/// The built-in cache finds and creates its directory in the background,
/// and if that fails every read waits forever, so every tile would too.
/// This asks it for a tile that is never there before using it: if that
/// does not answer within [startTimeout], or fails, tiles skip the disk for
/// the rest of the run.
class _GuardedDiskCache implements MapCachingProvider {
  static const startTimeout = Duration(seconds: 3);

  /// The cache once it has answered, or null if it never will.
  late final Future<MapCachingProvider?> _ready = _start();

  static Future<MapCachingProvider?> _start() async {
    try {
      final cache = BuiltInMapCachingProvider.getOrCreateInstance(
        maxCacheSize: MapStyleService.cacheSize,
      );
      await cache.getTile('bustracker:startup-probe').timeout(startTimeout);
      return cache;
    } on Object {
      return null;
    }
  }

  @override
  bool get isSupported => true;

  @override
  Future<CachedMapTile?> getTile(String url) async {
    final cache = await _ready;
    if (cache == null) return null;
    return cache.getTile(url);
  }

  @override
  Future<void> putTile({
    required String url,
    required CachedMapTileMetadata metadata,
    Uint8List? bytes,
  }) async {
    final cache = await _ready;
    if (cache == null) return;
    return cache.putTile(url: url, metadata: metadata, bytes: bytes);
  }
}
