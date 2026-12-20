/// A box on the map from its edges, in degrees.
class LatLonBox {
  const LatLonBox(this.minLat, this.minLon, this.maxLat, this.maxLon);

  /// Parses `minLat,minLon,maxLat,maxLon`.
  ///
  /// Throws [FormatException] for anything else. The server's limits (an
  /// inverted box, or one over 0.2 by 0.3 degrees) are left to the server, so
  /// the smoke client can also show how it refuses them.
  factory LatLonBox.parse(String text) {
    final parts = text
        .split(',')
        .map((p) => double.tryParse(p.trim()))
        .toList();
    if (parts.length != 4 || parts.any((p) => p == null || !p.isFinite)) {
      throw FormatException(
        'Expected minLat,minLon,maxLat,maxLon, four numbers.',
        text,
      );
    }
    return LatLonBox(parts[0]!, parts[1]!, parts[2]!, parts[3]!);
  }

  final double minLat;
  final double minLon;
  final double maxLat;
  final double maxLon;

  /// The middle half of this box: smaller than it, so it is valid whenever
  /// this one is.
  LatLonBox get inner {
    final dLat = (maxLat - minLat) / 4;
    final dLon = (maxLon - minLon) / 4;
    return LatLonBox(
      minLat + dLat,
      minLon + dLon,
      maxLat - dLat,
      maxLon - dLon,
    );
  }

  @override
  String toString() => '$minLat,$minLon,$maxLat,$maxLon';
}
