import 'package:bustracker_core/src/display/display_track.dart';
import 'package:bustracker_core/src/display/display_tuning.dart';
import 'package:bustracker_core/src/drawing/simplify_route.dart';
import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';

/// One server update for one vehicle, as a [DisplayTrack] takes it.
///
/// Mirrors the server's per-vehicle payload: on route it carries [s] and
/// [v]; off route, or when the line has no shape, [s] and [v] are null and
/// [lat], [lon] and [heading] are the raw fix.
class TrackUpdate {
  /// Creates an update for a vehicle on [lineId] whose fix was taken at
  /// [recordedAt] at [lat], [lon].
  const TrackUpdate({
    required this.lineId,
    required this.recordedAt,
    required this.lat,
    required this.lon,
    this.direction,
    this.s,
    this.v,
    this.heading,
  });

  /// The line the vehicle is running, as a network line id.
  final String lineId;

  /// The direction of [lineId] the vehicle is matched to, when known.
  final RouteDirection? direction;

  /// When the fix behind this update was taken, by the server's clock.
  final DateTime recordedAt;

  /// The fix's latitude in degrees.
  final double lat;

  /// The fix's longitude in degrees.
  final double lon;

  /// Metres along the server's (unsimplified) line at [recordedAt]; null
  /// when the vehicle is off route or the line has no shape.
  final double? s;

  /// Speed along the server's line in metres per second, never negative;
  /// null whenever [s] is.
  final double? v;

  /// The reported bearing in degrees clockwise from north, when given.
  final double? heading;

  @override
  String toString() =>
      'TrackUpdate($lineId, $direction, $recordedAt, s: $s, v: $v, '
      'lat: $lat, lon: $lon, heading: $heading)';
}

/// Where and how to draw one vehicle in one frame.
class DisplayState {
  /// Creates a state drawn at [position].
  const DisplayState({
    required this.position,
    required this.headingDegrees,
    required this.s,
    required this.isAnimating,
    required this.opacity,
    required this.pastHorizon,
    required this.catchingUp,
    required this.recalibration,
  });

  /// Where to draw the vehicle.
  final GeoPoint position;

  /// The heading to draw the pointer at, in degrees clockwise from north:
  /// the line's tangent at [s] on route, the reported bearing off route.
  final double headingDegrees;

  /// Metres along the drawn line ([SimplifiedRoute.line]) of the drawn
  /// position, within [0, its length]; null when the drawn position is not
  /// on the line (off route, or gliding onto or off it). Map it back to the
  /// server's line with [SimplifiedRoute.toSourceS].
  final double? s;

  /// Whether the state can change as time passes without another update.
  /// False once the bus holds still: stopped, past the horizon, at the end
  /// of its line, or settled off route, and no [recalibration] pulse runs.
  final bool isAnimating;

  /// How opaque to draw the vehicle, from 0 to 1. Below 1 only during a
  /// fade: a discontinuity or the bus's first appearance.
  final double opacity;

  /// Whether the drawn trajectory is more than
  /// [DisplayTuning.maxExtrapolation] past its update's recorded time, so
  /// the bus holds where it is and the app can show it as stale.
  final bool pastHorizon;

  /// Whether the bus is sliding along its line to catch up with a large
  /// correction (see [DisplayTuning.catchUpMin]). Meanwhile it moves much
  /// faster than a bus can, and backwards when the correction is behind.
  final bool catchingUp;

  /// How far through the recalibration pulse the bus is, from 0 to 1 over
  /// [DisplayTuning.recalibrationPulse]; null when no pulse is running.
  ///
  /// It starts as a catch-up slide lands, or when a fix recorded more than
  /// [DisplayTuning.recalibrationGap] after the one before is first drawn
  /// without fading, so the app can mark the moment the bus is found
  /// again. A fade has no pulse.
  final double? recalibration;

  @override
  String toString() =>
      'DisplayState($position, heading: $headingDegrees, s: $s, '
      'animating: $isAnimating, opacity: $opacity, pastHorizon: $pastHorizon, '
      'catchingUp: $catchingUp, recalibration: $recalibration)';
}
