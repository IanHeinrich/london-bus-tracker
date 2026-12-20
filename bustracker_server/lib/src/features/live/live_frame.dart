import 'package:bustracker_server/src/generated/protocol.dart';

/// Every live vehicle as the app sees it at one moment, built once and
/// shared by every viewport query and stream until the next.
///
/// Vehicles are indexed by plate, by line, and on a grid of cells about
/// 1 km square by their drawn position, so a viewport visits only the cells
/// it overlaps and a line filter only its lines' vehicles.
class LiveFrame {
  LiveFrame(this.builtAt, Iterable<LiveVehicle> vehicles) {
    for (final v in vehicles) {
      _byPlate[v.plate] = v;
      (_byLine[v.lineId] ??= []).add(v);
      (_cells[_key(_latCell(v.lat), _lonCell(v.lon))] ??= []).add(v);
    }
  }

  /// A cell's height and width in degrees: about 1.1 km by 1.0 km in
  /// London. A viewport within `LiveViewport`'s span limit overlaps at most
  /// 21 by 21 cells; one without it is filtered by line ([onLines]) instead.
  static const double cellLat = 0.01;
  static const double cellLon = 0.015;

  /// The pipeline clock's time the vehicles were built at: their flags are
  /// as of then.
  final DateTime builtAt;

  final Map<String, LiveVehicle> _byPlate = {};
  final Map<String, List<LiveVehicle>> _byLine = {};
  final Map<int, List<LiveVehicle>> _cells = {};

  /// How many vehicles the frame holds.
  int get length => _byPlate.length;

  /// The vehicle with [plate], or null when there is none.
  LiveVehicle? operator [](String plate) => _byPlate[plate];

  /// The vehicles on [lineIds] (as the store keys lines), in no particular
  /// order.
  Iterable<LiveVehicle> onLines(Set<String> lineIds) =>
      lineIds.expand((id) => _byLine[id] ?? const <LiveVehicle>[]);

  /// The vehicles drawn inside the box, in no particular order.
  Iterable<LiveVehicle> within(
    double minLat,
    double minLon,
    double maxLat,
    double maxLon,
  ) sync* {
    final lastLat = _latCell(maxLat);
    final lastLon = _lonCell(maxLon);
    for (var lat = _latCell(minLat); lat <= lastLat; lat++) {
      for (var lon = _lonCell(minLon); lon <= lastLon; lon++) {
        final cell = _cells[_key(lat, lon)];
        if (cell == null) continue;
        for (final v in cell) {
          if (v.lat >= minLat &&
              v.lat <= maxLat &&
              v.lon >= minLon &&
              v.lon <= maxLon) {
            yield v;
          }
        }
      }
    }
  }
}

int _latCell(double lat) => (lat / LiveFrame.cellLat).floor();

int _lonCell(double lon) => (lon / LiveFrame.cellLon).floor();

/// One int per cell: latitude cells span about ±9,000 and longitude cells
/// about ±12,000, so offsetting both keeps every key distinct.
int _key(int latCell, int lonCell) =>
    (latCell + 10000) * 100000 + (lonCell + 50000);
