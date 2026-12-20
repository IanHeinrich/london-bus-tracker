import 'dart:math' as math;

import 'package:bustracker_core/src/display/display_track.dart';
import 'package:bustracker_core/src/display/display_tuning.dart';
import 'package:bustracker_core/src/geo/sorted_search.dart';

/// The target trajectory of one on-route update to a [DisplayTrack]: arc
/// length on the server's line as a function of the time since the update
/// was recorded, capped at [DisplayTuning.maxExtrapolation] and clamped to
/// the line.
///
/// Without stops it runs at the update's speed `v`. With them it runs at
/// [DisplayTuning.movingSpeedFactor] times `v` between stops and stands at
/// each one it reaches for [DisplayTuning.stopDwell], easing into and out
/// of each pause (see [sourceAt]).
///
/// It is set in place and evaluated without allocating, so a track can
/// evaluate it for every bus every frame.
class StopTrajectory {
  /// Creates a trajectory standing at the start of an empty line, working
  /// to [tuning].
  StopTrajectory(DisplayTuning tuning)
    : _movingSpeedFactor = tuning.movingSpeedFactor,
      _atStopRadiusMetres = tuning.atStopRadiusMetres,
      _horizonMicros = tuning.maxExtrapolation.inMicroseconds,
      _dwellSeconds = math.max(
        0.0,
        tuning.stopDwell.inMicroseconds / Duration.microsecondsPerSecond,
      ),
      _easeHalfSeconds =
          math.max(
            0,
            math.min(
              tuning.stopEase.inMicroseconds,
              tuning.stopDwell.inMicroseconds,
            ),
          ) /
          Duration.microsecondsPerSecond /
          2;

  final double _movingSpeedFactor;
  final double _atStopRadiusMetres;
  final int _horizonMicros;
  final double _dwellSeconds;
  final double _easeHalfSeconds;

  /// The length of the server's line, at which the trajectory stops.
  double sourceLength = 0;

  /// Where the update put the bus, within [0, [sourceLength]].
  double s0 = 0;

  /// The update's speed, never negative.
  double v = 0;

  /// The arc lengths of the line's stops, ascending; null when none were
  /// given.
  List<double>? stops;

  // The speed between stops, whether the update starts in a pause at a
  // stop, and the index of the first stop ahead of that.
  double _u = 0;
  bool _atStop = false;
  int _firstStop = 0;

  // The leg cursor: the leg from _legFrom to _legTo (the next stop, or
  // infinity past the last), unsmoothed leaving at _departAt and arriving
  // at _arriveAt, each corner eased over the half-width beside it (zero
  // where there is no corner), and the index of the stop after _legTo.
  int _nextStop = 0;
  bool _fromRest = false;
  double _legFrom = 0;
  double _legTo = 0;
  double _departAt = 0;
  double _arriveAt = 0;
  double _hDepart = 0;
  double _hArrive = 0;

  /// Sets the trajectory of an update [s] metres along a line
  /// [sourceLength] long at speed [v], with the line's [stops] in ascending
  /// order (not copied), or none.
  ///
  /// An update within [DisplayTuning.atStopRadiusMetres] of a stop starts
  /// in its pause there.
  void set(double s, double? v, double sourceLength, List<double>? stops) {
    this.sourceLength = sourceLength;
    s0 = s.clamp(0.0, sourceLength);
    final speed = v ?? 0;
    this.v = speed > 0 ? speed : 0;
    _atStop = false;
    _firstStop = 0;
    if (stops == null || stops.isEmpty) {
      this.stops = null;
      _u = this.v;
      return;
    }
    this.stops = stops;
    _u = this.v * _movingSpeedFactor;
    // The first stop beyond the radius ahead; any before it is passed, or
    // the one the bus stands at if within the radius behind.
    final first = lastIndexAtOrBelow(stops, s0 + _atStopRadiusMetres) + 1;
    _firstStop = first;
    _atStop = first > 0 && stops[first - 1] >= s0 - _atStopRadiusMetres;
  }

  /// Makes this the trajectory of no update: standing at 0 on an empty line.
  void clear() {
    sourceLength = 0;
    s0 = 0;
    v = 0;
    stops = null;
    _u = 0;
    _atStop = false;
    _firstStop = 0;
  }

  /// Whether [other] is the same trajectory, given the same [stops] list.
  bool sameAs(StopTrajectory other) =>
      s0 == other.s0 && v == other.v && identical(stops, other.stops);

  /// The arc length on the server's line [sinceMicros] after the update was
  /// recorded, held from [DisplayTuning.maxExtrapolation] on.
  ///
  /// With stops, the unsmoothed model runs at `u` between them and stands at
  /// each one reached for the dwell. Around each moment it arrives or
  /// departs, a window of half-width `h` replaces its corner with a constant
  /// deceleration or acceleration covering the same `u·h` metres in the
  /// same `2h` seconds, so the two agree outside the windows and the speed
  /// is continuous. `h` is half of [DisplayTuning.stopEase] (at most half
  /// the dwell), cut to half the time between the stops either side, so no
  /// two windows overlap.
  double sourceAt(int sinceMicros) {
    var dt = sinceMicros;
    if (dt < 0) {
      dt = 0;
    } else if (dt > _horizonMicros) {
      dt = _horizonMicros;
    }
    final seconds = dt / Duration.microsecondsPerSecond;
    final stops = this.stops;
    final s = stops == null ? s0 + v * seconds : _alongStops(stops, seconds);
    return s > sourceLength ? sourceLength : s;
  }

  /// The seconds after the update at which the trajectory first reaches
  /// [sourceS], ignoring the horizon: the inverse of [sourceAt]. Only for a
  /// moving trajectory (`v > 0`).
  double secondsToReach(double sourceS) {
    final stops = this.stops;
    if (stops == null) return (sourceS - s0) / v;
    if (sourceS <= s0) return 0;
    final u = _u;
    _firstLeg(stops);
    do {
      if (sourceS <= _legTo) {
        final d = sourceS - _legFrom;
        if (d <= u * _hDepart) {
          // Speeding up: d = u·τ²/(4h).
          return _departAt - _hDepart + math.sqrt(4 * _hDepart * d / u);
        }
        final left = _legTo - sourceS;
        if (left >= u * _hArrive) return _departAt + d / u;
        // Slowing down: next − left = next − u·h + u·τ − u·τ²/(4h).
        final rest = left / (u * _hArrive);
        return _arriveAt - _hArrive + 2 * _hArrive * (1 - math.sqrt(rest));
      }
    } while (_nextLeg(stops));
    return double.infinity;
  }

  /// The stop-aware arc length [seconds] after the update, before clamping
  /// to the line.
  double _alongStops(List<double> stops, double seconds) {
    final u = _u;
    if (u <= 0) return s0;
    _firstLeg(stops);
    do {
      final s = _legFrom;
      final next = _legTo;
      if (seconds <= _departAt - _hDepart) return s;
      if (seconds < _departAt + _hDepart) {
        final tau = seconds - (_departAt - _hDepart);
        return math.min(s + u * tau * tau / (4 * _hDepart), next);
      }
      if (seconds <= _arriveAt - _hArrive) {
        return math.min(s + u * (seconds - _departAt), next);
      }
      if (seconds < _arriveAt + _hArrive) {
        final tau = seconds - (_arriveAt - _hArrive);
        final along =
            next - u * _hArrive + u * tau - u * tau * tau / (4 * _hArrive);
        return along < next ? along : next;
      }
    } while (_nextLeg(stops));
    return _legTo;
  }

  /// Puts the leg cursor on the leg from [s0], leaving once what is left of
  /// any pause at a stop there is over.
  void _firstLeg(List<double> stops) {
    _nextStop = _firstStop;
    _legFrom = s0;
    _departAt = _atStop ? _dwellSeconds : 0.0;
    _fromRest = _atStop;
    _loadLeg(stops);
  }

  /// Moves the leg cursor on to the leg leaving the stop the current one
  /// arrives at, after the dwell; false, moving nothing, when the current
  /// leg runs past the last stop.
  bool _nextLeg(List<double> stops) {
    if (_legTo == double.infinity) return false;
    _legFrom = _legTo;
    _departAt = _arriveAt + _dwellSeconds;
    _fromRest = true;
    _loadLeg(stops);
    return true;
  }

  void _loadLeg(List<double> stops) {
    var to = double.infinity;
    while (_nextStop < stops.length) {
      final stop = stops[_nextStop++];
      // A stop listed twice is one stop.
      if (stop <= _legFrom) continue;
      to = stop;
      break;
    }
    _legTo = to;
    final travel = (to - _legFrom) / _u;
    final h = math.min(_easeHalfSeconds, travel / 2);
    _hDepart = _fromRest ? h : 0.0;
    _hArrive = to.isFinite ? h : 0.0;
    _arriveAt = _departAt + travel;
  }
}
