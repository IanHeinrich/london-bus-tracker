import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';

/// Our tile server at the app's edge. Records every tile address the map
/// asks for. A tile it has never arrives, so the map stays on its land
/// colour. When [missing], every tile fails as the server's 404 for a tile
/// it does not have would reach an image; while not [online], every tile
/// fails as a phone without signal would.
class FakeMapTiles {
  FakeMapTiles({this.missing = false, this.online = true});

  final bool missing;
  bool online;

  /// Every tile address asked for, in order.
  final requests = <String>[];

  /// A new provider, as the map takes one per tile layer.
  TileProvider provider() => _FakeTileProvider(this);
}

class _FakeTileProvider extends TileProvider {
  _FakeTileProvider(this._server);

  final FakeMapTiles _server;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final url = getTileUrl(coordinates, options);
    _server.requests.add(url);
    return _FakeTile(
      url,
      error: !_server.online
          ? const SocketException('No network in tests')
          : _server.missing
          ? NetworkImageLoadException(statusCode: 404, uri: Uri.parse(url))
          : null,
    );
  }
}

/// Compared by identity, so the image cache never hands one test's tile to
/// another.
class _FakeTile extends ImageProvider<_FakeTile> {
  _FakeTile(this.url, {required this.error});

  final String url;

  /// What loading fails with, or null for an image that never arrives.
  final Object? error;

  @override
  Future<_FakeTile> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_FakeTile key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        error != null ? Future.error(error!) : Completer<ImageInfo>().future,
      );
}
