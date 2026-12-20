import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';

typedef MapBox = ({double minLat, double minLon, double maxLat, double maxLon});

/// An area the map asked the server for: a box around the view, the zoom
/// it was asked at, and the largest box allowed when it was.
class MapArea {
  MapArea.around(
    MapCamera camera,
    this.maxLatSpan,
    this.maxLonSpan, {
    required double padding,
    this.limited = false,
  }) : box = boxAround(
         camera.visibleBounds,
         maxLatSpan,
         maxLonSpan,
         padding: padding,
       ),
       zoom = camera.zoom;

  /// How far past its edges a zoom must go to leave a band, so a pinch
  /// wobbling across an edge does not ask again and again.
  static const zoomBandSlack = 0.25;

  /// Keeps rounding in `max - min` from tipping a box at a span limit over
  /// it.
  static const _spanMargin = 0.999;

  final MapBox box;
  final double zoom;
  final double maxLatSpan;
  final double maxLonSpan;

  /// Whether a live area was held to the box the server takes without a
  /// line filter, so one asked for with lines must be asked for again
  /// without them.
  final bool limited;

  int get band => _zoomBand(zoom);

  /// Whether [need] lies inside [box].
  bool covers(MapBox need) =>
      need.minLat >= box.minLat &&
      need.minLon >= box.minLon &&
      need.maxLat <= box.maxLat &&
      need.maxLon <= box.maxLon;

  /// Whether [camera]'s view is outside [area], or has left its zoom band.
  static bool left(MapArea? area, MapCamera camera) =>
      area == null ||
      _leftBand(area.band, camera.zoom) ||
      !area.covers(
        boxAround(camera.visibleBounds, area.maxLatSpan, area.maxLonSpan),
      );

  /// Which band of two zoom levels [zoom] is in: … [14, 16), [16, 18) ….
  /// Zooming into another band asks again, for an area fitted to the
  /// closer view; zooming out far enough leaves the area anyway.
  static int _zoomBand(double zoom) => (zoom / 2).floor();

  /// Whether [zoom] has left [band], by more than [zoomBandSlack].
  static bool _leftBand(int band, double zoom) =>
      zoom < band * 2 - zoomBandSlack || zoom >= band * 2 + 2 + zoomBandSlack;

  /// [bounds] grown by [padding] of its size on each side, or a box of at
  /// most [latSpan] by [lonSpan] (just inside) around its centre, within
  /// the globe.
  static MapBox boxAround(
    LatLngBounds bounds,
    double latSpan,
    double lonSpan, {
    double padding = 0,
  }) {
    final grow = 1 + 2 * padding;
    final latCentre = (bounds.north + bounds.south) / 2;
    final lonCentre = (bounds.east + bounds.west) / 2;
    final latHalf =
        math.min((bounds.north - bounds.south) * grow, latSpan * _spanMargin) /
        2;
    final lonHalf =
        math.min((bounds.east - bounds.west) * grow, lonSpan * _spanMargin) / 2;
    return (
      minLat: math.max(latCentre - latHalf, -90),
      minLon: math.max(lonCentre - lonHalf, -180),
      maxLat: math.min(latCentre + latHalf, 90),
      maxLon: math.min(lonCentre + lonHalf, 180),
    );
  }
}
