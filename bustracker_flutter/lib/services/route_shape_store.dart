import 'dart:convert';

import 'package:bustracker_client/bustracker_client.dart' show RouteDirection;
import 'package:bustracker_core/bustracker_core.dart' show GeoPoint;
import 'package:bustracker_flutter/services/isolate_run.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The route shapes kept on the device: at most [maxStored], the least
/// recently used going first. Each is a [StoredShape] under its
/// [storageKey].
///
/// Nothing here throws: a shape that cannot be read is not there, and one
/// that cannot be written is not kept.
class RouteShapeStore {
  RouteShapeStore({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferences;

  /// The most shapes stored.
  static const maxStored = 150;

  /// The storage key of the stored shapes' keys, least recently used first.
  static const indexKey = 'routeShapes/index';

  /// The storage key for one shape.
  static String storageKey(String lineId, RouteDirection direction) =>
      'routeShape/${lineId.toLowerCase()}/${direction.name}';

  /// The index writes, one after another: two shapes stored at once would
  /// otherwise each write back an index without the other's key, which
  /// would then never be dropped.
  Future<void> _indexWrites = Future.value();

  /// The stored shape of [lineId] in [direction], or null.
  Future<StoredShape?> read(String lineId, RouteDirection direction) async {
    try {
      final preferences = await _preferences();
      return await _decode(
        preferences.getString(storageKey(lineId, direction)),
      );
    } on Object {
      return null;
    }
  }

  static Future<StoredShape?> _decode(String? json) {
    if (json == null) return Future.value();
    // About six characters a point once encoded.
    return runForPoints(json.length ~/ 6, () => StoredShape.decode(json));
  }

  /// Marks the shape of [lineId] in [direction] most recently used, first
  /// storing it as [encoded] ([StoredShape.encode]) unless that is null, as
  /// when the stored copy is current.
  Future<void> write(
    String lineId,
    RouteDirection direction,
    String? encoded,
  ) async {
    final storage = storageKey(lineId, direction);
    try {
      final preferences = await _preferences();
      if (encoded != null) await preferences.setString(storage, encoded);
      await _touch(preferences, storage);
    } on Object {
      // Not stored this time; the shape is still drawn.
    }
  }

  /// Marks [storage] most recently used, dropping the least recently used
  /// shapes beyond [maxStored], after any index write under way.
  Future<void> _touch(SharedPreferences preferences, String storage) {
    final write = _indexWrites.then((_) => _touchNow(preferences, storage));
    _indexWrites = write.then((_) {}, onError: (Object _) {});
    return write;
  }

  static Future<void> _touchNow(
    SharedPreferences preferences,
    String storage,
  ) async {
    final index = _readIndex(preferences.getString(indexKey))
      ..remove(storage)
      ..add(storage);
    while (index.length > maxStored) {
      await preferences.remove(index.removeAt(0));
    }
    await preferences.setString(indexKey, jsonEncode(index));
  }

  static List<String> _readIndex(String? json) {
    if (json == null) return [];
    try {
      final decoded = jsonDecode(json);
      return decoded is List ? [...decoded.whereType<String>()] : [];
    } on FormatException {
      return [];
    }
  }
}

/// One stored shape: its version and its points, stored as an encoded
/// polyline at 10⁻⁶ degrees (about 0.1 m).
class StoredShape {
  StoredShape(this.version, this.points);

  final String version;
  final List<GeoPoint> points;

  static const _scale = 1e6;

  String encode() {
    final out = StringBuffer();
    var lastLat = 0;
    var lastLon = 0;
    for (final p in points) {
      final lat = (p.lat * _scale).round();
      final lon = (p.lon * _scale).round();
      _encodeValue(lat - lastLat, out);
      _encodeValue(lon - lastLon, out);
      lastLat = lat;
      lastLon = lon;
    }
    return jsonEncode({'v': version, 'p': out.toString()});
  }

  static StoredShape? decode(String? json) {
    if (json == null) return null;
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map) return null;
      final version = decoded['v'];
      final encoded = decoded['p'];
      if (version is! String || encoded is! String) return null;
      return StoredShape(version, _decodePoints(encoded));
    } on FormatException {
      return null;
    }
  }

  /// One signed value in Google's encoded polyline form.
  ///
  /// The sign is folded with arithmetic, not `~`: compiled to JavaScript,
  /// `~` gives an unsigned 32-bit number, so a negative step would come back
  /// as a huge positive one and the shape would be thrown away.
  static void _encodeValue(int value, StringBuffer out) {
    var v = value < 0 ? -2 * value - 1 : 2 * value;
    while (v >= 0x20) {
      out.writeCharCode((0x20 | (v & 0x1f)) + 63);
      v >>= 5;
    }
    out.writeCharCode(v + 63);
  }

  static List<GeoPoint> _decodePoints(String encoded) {
    final points = <GeoPoint>[];
    var index = 0;
    var lat = 0;
    var lon = 0;
    int next() {
      var result = 0;
      var shift = 0;
      int b;
      do {
        if (index >= encoded.length) {
          throw const FormatException('Truncated polyline');
        }
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      // Not `~`: see [_encodeValue].
      return (result & 1) != 0 ? -(result >> 1) - 1 : result >> 1;
    }

    while (index < encoded.length) {
      lat += next();
      lon += next();
      points.add(GeoPoint(lat / _scale, lon / _scale));
    }
    return points;
  }
}
