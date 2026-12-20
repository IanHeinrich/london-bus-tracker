import 'dart:math' as math;

import 'package:bustracker_server/src/features/network/bounds.dart';
import 'package:bustracker_server/src/features/network/ids.dart';
import 'package:bustracker_server/src/generated/protocol.dart';

import 'live_frame.dart';

/// A map box the live endpoint accepts, and the buses drawn inside it.
class LiveViewport {
  /// Checks the box.
  ///
  /// Throws [InvalidBoundsException] for an inverted or out-of-range box, or,
  /// unless [limitSpan] is false, one larger than [maxLatSpan] by
  /// [maxLonSpan]. A viewport without the limit is for a set of lines, whose
  /// buses are few however far the map is zoomed out: it looks only inside
  /// [serviceArea].
  LiveViewport(
    this.minLat,
    this.minLon,
    this.maxLat,
    this.maxLon, {
    bool limitSpan = true,
  }) : _limitSpan = limitSpan {
    checkBounds(
      minLat,
      minLon,
      maxLat,
      maxLon,
      maxLatSpan: limitSpan ? maxLatSpan : double.infinity,
      maxLonSpan: limitSpan ? maxLonSpan : double.infinity,
    );
  }

  /// The most buses one viewport lists: as many as the app can be relied on
  /// to draw smoothly.
  static const int maxVehicles = 500;

  /// The largest viewport accepted, in degrees: about 22 km by 21 km in
  /// London, twice the stops limit each way, since buses are drawn at wider
  /// zooms than stops.
  static const double maxLatSpan = 0.2;
  static const double maxLonSpan = 0.3;

  /// The most lines one subscription may name.
  static const int maxLines = 20;

  /// Where an unlimited viewport looks, as (minLat, minLon, maxLat, maxLon):
  /// Greater London with a wide margin. Its box is cut down to this before
  /// selecting, so a world-sized box finds the same buses as a London one;
  /// were it ever selected without lines, this also bounds the [LiveFrame]
  /// cells walked.
  static const (double, double, double, double) serviceArea = (
    50.9,
    -1.3,
    52.1,
    1.0,
  );

  final bool _limitSpan;
  final double minLat;
  final double minLon;
  final double maxLat;
  final double maxLon;

  /// The [frame]'s buses drawn inside the box, nearest its centre first,
  /// at most [maxVehicles] of them; `truncated` says whether any were left
  /// out. With [lineIds] (already normalised by [normaliseLineIds]) and not
  /// empty, only those lines' buses.
  ({List<LiveVehicle> vehicles, bool truncated}) select(
    LiveFrame frame, {
    Set<String> lineIds = const {},
  }) {
    final (boxMinLat, boxMinLon, boxMaxLat, boxMaxLon) = _searchBox();
    final Iterable<LiveVehicle> inBox = lineIds.isEmpty
        ? frame.within(boxMinLat, boxMinLon, boxMaxLat, boxMaxLon)
        : frame
              .onLines(lineIds)
              .where(
                (v) =>
                    v.lat >= boxMinLat &&
                    v.lat <= boxMaxLat &&
                    v.lon >= boxMinLon &&
                    v.lon <= boxMaxLon,
              );
    final sorted = nearestFirst(
      inBox,
      (minLat + maxLat) / 2,
      (minLon + maxLon) / 2,
      latOf: (v) => v.lat,
      lonOf: (v) => v.lon,
      idOf: (v) => v.plate,
    );
    return (
      vehicles: sorted.take(maxVehicles).toList(),
      truncated: sorted.length > maxVehicles,
    );
  }

  (double, double, double, double) _searchBox() {
    if (_limitSpan) return (minLat, minLon, maxLat, maxLon);
    final (areaMinLat, areaMinLon, areaMaxLat, areaMaxLon) = serviceArea;
    return (
      math.max(minLat, areaMinLat),
      math.max(minLon, areaMinLon),
      math.min(maxLat, areaMaxLat),
      math.min(maxLon, areaMaxLon),
    );
  }
}

/// [lineId] and [lineIds] as the set of lines a subscription wants, each as
/// the store keys lines ([normaliseLineId]): the [lineIds] when non-empty,
/// otherwise [lineId] alone. Blank ones are dropped. Empty means no line
/// filter.
///
/// Throws [InvalidBoundsException] for more than [LiveViewport.maxLines]
/// [lineIds].
Set<String> normaliseLineIds(String? lineId, List<String>? lineIds) {
  if (lineIds != null && lineIds.length > LiveViewport.maxLines) {
    throw InvalidBoundsException(
      message: 'At most ${LiveViewport.maxLines} lines may be named.',
    );
  }
  return {
    for (final id in (lineIds == null || lineIds.isEmpty) ? [?lineId] : lineIds)
      if (normaliseLineId(id) case final line when line.isNotEmpty) line,
  };
}
