import 'dart:math' as math;

import 'package:bustracker_core/src/display/display_state.dart';
import 'package:bustracker_core/src/display/display_track.dart';
import 'package:bustracker_core/src/display/display_tuning.dart';
import 'package:bustracker_core/src/drawing/simplify_route.dart';
import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/route_line.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';
import 'package:test/test.dart';

import '../support/plane.dart';
import '../support/time.dart';

export '../support/plane.dart';
export '../support/time.dart';

/// One 60 fps frame, in seconds.
const double frame = 1 / 60;

/// A straight line 5 km due east.
final RouteLine eastLine = lineThrough([
  (0, 0),
  (1000, 0),
  (2500, 0),
  (5000, 0),
]);

/// A line 5 km due west, 20 m north of [eastLine]: its other direction.
final RouteLine westLine = lineThrough([(5000, 20), (0, 20)]);

/// [eastLine], drawn as it is.
final SimplifiedRoute eastRoute = SimplifiedRoute.identity(eastLine);

/// [westLine], drawn as it is.
final SimplifiedRoute westRoute = SimplifiedRoute.identity(westLine);

/// An on-route update on line "73", recorded [seconds] after [origin].
TrackUpdate onRoute(
  num seconds,
  double s,
  double v, {
  String lineId = '73',
  RouteDirection direction = RouteDirection.outbound,
}) => TrackUpdate(
  lineId: lineId,
  direction: direction,
  recordedAt: at(seconds),
  lat: 0,
  lon: 0,
  s: s,
  v: v,
);

/// An off-route update at [point], recorded [seconds] after [origin].
TrackUpdate offRoute(num seconds, GeoPoint point, {double? heading}) =>
    TrackUpdate(
      lineId: '73',
      direction: RouteDirection.outbound,
      recordedAt: at(seconds),
      lat: point.lat,
      lon: point.lon,
      heading: heading,
    );

/// The states drawn from [from] to [to] seconds after [origin] at 60 fps.
List<DisplayState> frames(DisplayTrack track, num from, num to) {
  final count = ((to - from) / frame).round();
  return [for (var i = 0; i <= count; i++) track.stateAt(at(from + i * frame))];
}

/// The tuning a [DisplayTrack] works to unless given another.
const DisplayTuning tuning = DisplayTuning();

/// [duration] in seconds.
double secondsOf(Duration duration) =>
    duration.inMicroseconds / Duration.microsecondsPerSecond;

/// The seconds after [origin] of the [index]th state that [frames] draws
/// from [from] seconds after [origin].
double timeOf(num from, int index) => from + index * frame;

/// A track on [eastRoute] that has drawn every frame up to [seconds] after
/// taking `onRoute(0, s, v)`.
DisplayTrack runningTrack(double s, double v, {num seconds = 15}) {
  final track = DisplayTrack()..update(onRoute(0, s, v), route: eastRoute);
  frames(track, 0, seconds);
  return track;
}

/// Expects [states] to fade out and back in: opacity reaches (nearly) 0 and
/// ends at 1.
void expectFade(List<DisplayState> states) {
  final opacities = [for (final s in states) s.opacity];
  expect(opacities.reduce(math.min), lessThan(0.05));
  expect(opacities.last, 1);
}

/// Expects [states] never to fade.
void expectNoFade(List<DisplayState> states) {
  for (final s in states) {
    expect(s.opacity, 1);
  }
}

/// The metres moved between consecutive [states].
List<double> steps(List<DisplayState> states) => [
  for (var i = 1; i < states.length; i++) states[i].s! - states[i - 1].s!,
];
