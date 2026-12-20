import 'dart:math' as math;

import 'package:bustracker_core/src/display/curves.dart';
import 'package:bustracker_core/src/display/display_state.dart';
import 'package:bustracker_core/src/display/display_tuning.dart';
import 'package:bustracker_core/src/drawing/simplify_route.dart';
import 'package:bustracker_core/src/display/stop_trajectory.dart';
import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/route_line.dart';
import 'package:bustracker_core/src/geo/sorted_search.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';

/// The drawn position of one vehicle between server updates: dead reckoning
/// along its route line, with corrections blended in so the bus never moves
/// visibly backwards.
///
/// Times passed to [stateAt] are server times: a [MonotonicClock] reading
/// through [ClockSkew.toServerTime].
///
/// On route, an update gives the target trajectory
/// `s(t) = s + v·(t − recordedAt)` on the server's line, capped at
/// [DisplayTuning.maxExtrapolation] past `recordedAt`, clamped to the line
/// and mapped onto the drawn line by [SimplifiedRoute.toDisplayS]. Given
/// the line's stops, the trajectory is stop-aware instead: it runs at
/// [DisplayTuning.movingSpeedFactor] times `v` and pauses for
/// [DisplayTuning.stopDwell] at each stop ahead it reaches, slowing into
/// and out of each pause over [DisplayTuning.stopEase] so its speed never
/// jumps, and an update within [DisplayTuning.atStopRadiusMetres] of a stop
/// starts in that pause, at `s`, from `recordedAt`. Either way `s(t)`
/// depends only on the time since `recordedAt` and never decreases. A new
/// update changes the target; the drawn position moves to it from wherever
/// it is drawn at the first [stateAt] after the update:
/// - when the target will be at or past the drawn position at the end of
///   [DisplayTuning.blendDuration], the bus eases onto it along a monotone
///   cubic Hermite curve that starts at the drawn speed and ends at the
///   target's, so its speed never jumps (unless Fritsch–Carlson limiting
///   has to cut the starting speed to keep it from moving backwards) and
///   never goes negative;
/// - when the target stays behind, the bus holds still until the target
///   passes it, then follows, easing over [DisplayTuning.holdJoinMetres].
///   It holds only if that takes at most [DisplayTuning.maxHold], or the
///   target is within [DisplayTuning.negligibleBehindMetres]; otherwise it
///   fades;
/// - when the target is more than [DisplayTuning.largeBackwardsMetres]
///   behind or [DisplayTuning.largeForwardMetres] ahead, the bus catches up:
///   it slides along the line, backwards if need be, over a time from
///   [DisplayTuning.catchUpMin] to [DisplayTuning.catchUpMax] that grows
///   with the distance. The slide is a cubic Hermite like the ease, so it
///   eases in and out, starts at the part of the drawn speed towards the
///   target (never setting off the wrong way) and lands on the target at
///   the target's speed; it ignores the stops it passes;
/// - a change of line or direction, the first update after [reset], or a
///   large correction while the bus is still fading in, is a
///   discontinuity: the bus fades out where it is drawn and fades in on
///   the new trajectory ([DisplayTuning.fadeDuration] each way).
///
/// [DisplayState.recalibration] pulses as a catch-up slide lands, and when
/// an update recorded more than [DisplayTuning.recalibrationGap] after the
/// one before is first drawn without fading.
///
/// Off route (no `s`, or no route given), the bus glides in a straight line
/// from where it is drawn to the reported fix over
/// [DisplayTuning.blendDuration], then holds there at the reported bearing.
/// Moving between off route and on route glides the same way when the two
/// positions are within [DisplayTuning.maxGlideMetres], and fades when they
/// are further apart.
///
/// An update that starts more than [DisplayTuning.maxUnseenGap] after the
/// track was last drawn snaps to its target without easing, holding or
/// gliding, as nobody saw where it would have started from; it still fades
/// for a discontinuity, and still slides to catch up, as a bus held past
/// its horizon is often left undrawn but is still on screen where it was.
///
/// [stateAt] allocates only the state it returns, so the app can call it
/// for every bus every frame.
class DisplayTrack {
  /// Creates a track with no updates, working to [tuning].
  DisplayTrack({this.tuning = const DisplayTuning()})
    : _horizonMicros = tuning.maxExtrapolation.inMicroseconds,
      _blendMicros = math.max(1, tuning.blendDuration.inMicroseconds),
      _fadeMicros = math.max(1, tuning.fadeDuration.inMicroseconds),
      _unseenMicros = tuning.maxUnseenGap.inMicroseconds,
      _catchUpMinMicros = math.max(1, tuning.catchUpMin.inMicroseconds),
      _catchUpMaxMicros = math.max(
        math.max(1, tuning.catchUpMin.inMicroseconds),
        tuning.catchUpMax.inMicroseconds,
      ),
      _gapMicros = tuning.recalibrationGap.inMicroseconds,
      _pulseMicros = math.max(1, tuning.recalibrationPulse.inMicroseconds),
      _cur = _Motion(tuning),
      _out = _Motion(tuning),
      _pending = _Motion(tuning);

  /// The thresholds this track works to.
  final DisplayTuning tuning;

  final int _horizonMicros;
  final int _blendMicros;
  final int _fadeMicros;
  final int _unseenMicros;
  final int _catchUpMinMicros;
  final int _catchUpMaxMicros;
  final int _gapMicros;
  final int _pulseMicros;

  // The step used to measure the drawn speed and the target's.
  static const int _slopeMicros = 10000;

  // Below this a glide's direction is GPS noise, so with no reported
  // bearing the bus keeps the heading it is drawn at.
  static const double _minBearingMetres = 1;

  // What is drawn after any fade-out, what fades out, and the next target.
  _Motion _cur;
  _Motion _out;
  _Motion _pending;
  bool _hasPending = false;
  // Whether a pending update came after a gap of more than _gapMicros.
  bool _pendingAfterGap = false;
  bool _started = false;
  bool _resetRequested = false;
  TrackUpdate? _latest;

  // The fade-out runs from _fadeStart for _fadeMicros, then the fade-in for
  // as long again. Zero (1970) means long past.
  int _fadeStart = 0;

  // The recalibration pulse runs from _pulseStart for _pulseMicros. Zero
  // (1970) means long past.
  int _pulseStart = 0;

  // The latest time passed to stateAt; time never runs backwards here.
  int _now = 0;

  // The output of _evaluate.
  double _lat = 0;
  double _lon = 0;
  double _s = double.nan;
  double _heading = 0;
  bool _animating = false;
  bool _pastHorizon = false;
  bool _catchingUp = false;

  /// The latest update taken, or null before any.
  TrackUpdate? get latest => _latest;

  /// Takes the server update [u]. Pass the route of `u.direction` as
  /// [route] while the vehicle is on route: a [SimplifiedRoute] from
  /// [simplifyRoute], or `SimplifiedRoute.identity(line)` to draw on the
  /// server's own line. Without it, the bus is drawn at the reported fix as
  /// if off route.
  ///
  /// Pass the arc lengths of the stops of `u.direction` as [stops] to make
  /// the extrapolation stop-aware: metres along the server's line, the line
  /// `u.s` is measured on (not the drawn one), in ascending order. Without
  /// them, or with none, the bus is extrapolated at `u.v` without pausing.
  /// They are used only with a [route], and are not copied, so do not change
  /// the list afterwards.
  ///
  /// Pass the same [route] and [stops] instances for as long as they are
  /// unchanged: an identical update (a flags-only delta) is then recognised
  /// and changes only [latest].
  ///
  /// Returns false, changing nothing, when [u] was recorded before the
  /// latest update.
  bool update(TrackUpdate u, {SimplifiedRoute? route, List<double>? stops}) {
    final latest = _latest;
    if (latest != null && u.recordedAt.isBefore(latest.recordedAt)) {
      return false;
    }
    _latest = u;
    _pending.setTarget(u, route, stops);
    _hasPending = !_started || _resetRequested || !_pending.sameTarget(_cur);
    if (latest != null &&
        u.recordedAt.microsecondsSinceEpoch -
                latest.recordedAt.microsecondsSinceEpoch >
            _gapMicros) {
      _pendingAfterGap = true;
    }
    return true;
  }

  /// Makes the next update a discontinuity: the bus fades out where it is
  /// drawn and fades in at the update's position, whatever the distance.
  void reset() {
    _resetRequested = true;
  }

  /// Where to draw the vehicle at [serverNow], by the server's clock.
  ///
  /// A [serverNow] before one already passed is taken as that one, so the
  /// bus never steps back when the clock does.
  ///
  /// Throws a [StateError] before the first [update].
  DisplayState stateAt(DateTime serverNow) {
    if (_latest == null) {
      throw StateError('stateAt called before the first update');
    }
    var t = serverNow.microsecondsSinceEpoch;
    if (t < _now) t = _now;
    final unseen = t - _now > _unseenMicros;
    _now = t;
    if (_hasPending) _begin(t, unseen);

    final sinceFade = t - _fadeStart;
    final fadingOut = sinceFade < _fadeMicros;
    _evaluate(fadingOut ? _out : _cur, t);
    final sincePulse = t - _pulseStart;
    return DisplayState(
      position: GeoPoint(_lat, _lon),
      headingDegrees: _heading,
      s: _s.isNaN ? null : _s,
      isAnimating:
          _animating ||
          sinceFade < 2 * _fadeMicros ||
          sincePulse < _pulseMicros,
      opacity: fadingOut
          ? 1 - sinceFade / _fadeMicros
          : _fadeInOpacity(sinceFade),
      pastHorizon: _pastHorizon,
      catchingUp: _catchingUp,
      recalibration: sincePulse >= 0 && sincePulse < _pulseMicros
          ? sincePulse / _pulseMicros
          : null,
    );
  }

  /// The opacity [sinceFade] microseconds after a fade started, once its
  /// fade-out half is over.
  double _fadeInOpacity(int sinceFade) => sinceFade >= 2 * _fadeMicros
      ? 1.0
      : (sinceFade - _fadeMicros) / _fadeMicros;

  /// Starts the move from what is drawn at [t] to the pending target;
  /// [unseen] when the track was not drawn for a while before [t].
  void _begin(int t, bool unseen) {
    _hasPending = false;
    final afterGap = _pendingAfterGap;
    _pendingAfterGap = false;
    final next = _pending
      ..blend = _Blend.none
      ..startMicros = t
      ..segmentHint = 0;

    if (!_started) {
      _started = true;
      _resetRequested = false;
      next.setOffRouteHeading(0);
      _swapCurrent();
      _fadeStart = t - _fadeMicros;
      return;
    }

    final sinceFade = t - _fadeStart;
    if (sinceFade < _fadeMicros) {
      // Mid fade-out: the new target replaces the one waiting to fade in.
      _evaluate(_cur, t);
      _resetRequested = false;
      next.setOffRouteHeading(_heading);
      _swapCurrent();
      return;
    }

    final opacity = _fadeInOpacity(sinceFade);
    _evaluate(_cur, t);
    final fromHeading = _heading;
    final continuous =
        !_resetRequested &&
        _plan(next, _cur, t, unseen, canSlide: opacity >= 1);
    _resetRequested = false;
    if (continuous) {
      _schedulePulse(next, t, afterGap);
      _swapCurrent();
    } else {
      _startFade(next, t, opacity, fromHeading);
    }
  }

  /// Plans how [next] takes over from [cur], drawn in the output fields at
  /// [t]; a large correction slides only if [canSlide]. Returns false when
  /// it must fade instead.
  bool _plan(
    _Motion next,
    _Motion cur,
    int t,
    bool unseen, {
    required bool canSlide,
  }) {
    if (next.lineId != cur.lineId) return false;
    if (!next.isRoute) return _planOffRoute(next, unseen);
    if (!cur.isRoute) return _planOntoLine(next, t, unseen);
    if (next.direction != cur.direction) return false;
    if (_s.isNaN) return _planOntoLine(next, t, unseen);
    return _planAlongLine(next, cur, t, _s, unseen, canSlide: canSlide);
  }

  /// Plans a glide in a straight line from the drawn position to [next]'s
  /// fix. Returns false when the two are too far apart.
  bool _planOffRoute(_Motion next, bool unseen) {
    final from = GeoPoint(_lat, _lon);
    final to = GeoPoint(next.lat, next.lon);
    final distance = distanceMetres(from, to);
    if (distance > tuning.maxGlideMetres) return false;
    if (!unseen) next.glideFrom(_lat, _lon);
    next.setOffRouteHeading(
      distance >= _minBearingMetres ? bearingDegrees(from, to) : _heading,
    );
    return true;
  }

  /// Plans a glide from the drawn position, off [next]'s line, onto
  /// [next]'s target at [t]. Returns false when the two are too far apart.
  bool _planOntoLine(_Motion next, int t, bool unseen) {
    final fromLat = _lat;
    final fromLon = _lon;
    _pointOnLine(next, _target(next, t));
    final distance = distanceMetres(
      GeoPoint(fromLat, fromLon),
      GeoPoint(_lat, _lon),
    );
    if (distance > tuning.maxGlideMetres) return false;
    if (!unseen) next.glideFrom(fromLat, fromLon);
    return true;
  }

  /// Plans how [next] takes over from [cur], drawn at [fromS] at [t] on the
  /// same line and direction; a large correction slides only if
  /// [canSlide]. Returns false when it must fade instead.
  bool _planAlongLine(
    _Motion next,
    _Motion cur,
    int t,
    double fromS,
    bool unseen, {
    required bool canSlide,
  }) {
    final gap = _target(next, t) - fromS;
    if (gap < -tuning.largeBackwardsMetres || gap > tuning.largeForwardMetres) {
      if (!canSlide) return false;
      final micros = _catchUpMicros(gap.abs());
      _planHermite(next, cur, t, fromS, micros);
      next
        ..blend = _Blend.slide
        ..slideMicros = micros;
      return true;
    }
    if (unseen) return true;

    final end = t + _blendMicros;
    final endS = _target(next, end);
    if (endS >= fromS) {
      _planHermite(next, cur, t, fromS, _blendMicros);
      next.blend = _Blend.ease;
      return true;
    }

    // The target stays behind for the whole blend: hold, if not for long.
    final behind = -gap;
    if (behind > tuning.negligibleBehindMetres) {
      final trajectory = next.trajectory;
      if (trajectory.v <= 0) return false;
      final fromRecorded = trajectory.secondsToReach(
        next.route!.toSourceS(fromS),
      );
      if (fromRecorded * Duration.microsecondsPerSecond > _horizonMicros) {
        return false;
      }
      final passAt =
          next.recordedMicros + fromRecorded * Duration.microsecondsPerSecond;
      if (passAt - t > tuning.maxHold.inMicroseconds) return false;
    }
    next
      ..blend = _Blend.hold
      ..holdS = fromS
      ..join = math.min(tuning.holdJoinMetres, behind);
    return true;
  }

  /// Sets [next]'s Hermite from [fromS], drawn by [cur] at [t], to where
  /// [next]'s target is [micros] later. It starts at the part of the drawn
  /// speed that points towards that end, so it never sets off away from
  /// it, and ends at the target's speed, never negative.
  void _planHermite(
    _Motion next,
    _Motion cur,
    int t,
    double fromS,
    int micros,
  ) {
    final end = t + micros;
    final endS = _target(next, end);
    _evaluate(cur, t + _slopeMicros);
    final drawnSpeed = _s.isNaN ? 0.0 : (_s - fromS) / _slopeMicros;
    final targetSpeed =
        (_target(next, end + _slopeMicros) - endS) / _slopeMicros;
    final towards = endS < fromS
        ? math.min(0.0, drawnSpeed)
        : math.max(0.0, drawnSpeed);
    var m0 = towards * micros;
    var m1 = math.max(0.0, targetSpeed) * micros;
    final rise = (endS - fromS).abs();
    if (rise <= 0) {
      m0 = 0;
      m1 = 0;
    } else {
      // Fritsch–Carlson: tangents within a circle of radius 3 (in units of
      // the rise) keep a curve monotone when both point towards its end. A
      // falling one (a slide back) still ends at the target's forward
      // speed, so it turns just before it lands, by a sliver of the rise.
      final a = m0 / rise;
      final b = m1 / rise;
      final r = a * a + b * b;
      if (r > 9) {
        final scale = 3 / math.sqrt(r);
        m0 *= scale;
        m1 *= scale;
      }
    }
    next
      ..p0 = fromS
      ..p1 = endS
      ..m0 = m0
      ..m1 = m1;
  }

  /// How long a catch-up slide over [metres] takes, in microseconds: the
  /// square root of its share of [DisplayTuning.catchUpMetresForMax], within
  /// [DisplayTuning.catchUpMin] and [DisplayTuning.catchUpMax].
  int _catchUpMicros(double metres) {
    final share = math.sqrt(metres / tuning.catchUpMetresForMax);
    final micros = (_catchUpMaxMicros * share).round();
    if (micros < _catchUpMinMicros) return _catchUpMinMicros;
    if (micros > _catchUpMaxMicros) return _catchUpMaxMicros;
    return micros;
  }

  /// Times the recalibration pulse for [next], taking over at [t] without
  /// a fade: as its slide lands, or now after a gap.
  void _schedulePulse(_Motion next, int t, bool afterGap) {
    if (next.blend == _Blend.slide) {
      _pulseStart = t + next.slideMicros;
    } else if (afterGap) {
      _pulseStart = t;
    } else if (_pulseStart > t) {
      // An interrupted slide never lands, so its pulse never runs.
      _pulseStart = 0;
    }
  }

  /// Fades out what is drawn at [t], at [opacity] and heading
  /// [fromHeading], and fades [next] in after it.
  void _startFade(_Motion next, int t, double opacity, double fromHeading) {
    _pulseStart = 0;
    next
      ..blend = _Blend.none
      ..setOffRouteHeading(fromHeading);
    final spare = _out;
    _out = _cur;
    _cur = _pending;
    _pending = spare;
    // Start the fade-out at the current opacity, should a fade-in be under
    // way, so the opacity never jumps.
    _fadeStart = t - ((1 - opacity) * _fadeMicros).round();
  }

  void _swapCurrent() {
    final spare = _cur;
    _cur = _pending;
    _pending = spare;
  }

  /// The target trajectory's arc length on the drawn line at [t].
  double _target(_Motion m, int t) => m.route!.toDisplayS(_sourceTarget(m, t));

  /// The target trajectory's arc length on the server's line at [t].
  double _sourceTarget(_Motion m, int t) =>
      m.trajectory.sourceAt(t - m.recordedMicros);

  /// Writes what [m] draws at [t] into the output fields.
  void _evaluate(_Motion m, int t) {
    final age = t - m.recordedMicros;
    _pastHorizon = age > _horizonMicros;
    var tau = (t - m.startMicros) / _blendMicros;
    if (tau < 0) tau = 0;
    final blending = m.blend != _Blend.none && tau < 1;
    _catchingUp = false;

    if (!m.isRoute) {
      if (blending) {
        final w = smoothstep(tau);
        _lat = m.fromLat + (m.lat - m.fromLat) * w;
        _lon = m.fromLon + (m.lon - m.fromLon) * w;
      } else {
        _lat = m.lat;
        _lon = m.lon;
      }
      _s = double.nan;
      _heading = m.heading;
      _animating = blending;
      return;
    }

    final trajectory = m.trajectory;
    final source = _sourceTarget(m, t);
    final target = m.route!.toDisplayS(source);
    final moving =
        trajectory.v > 0 && !_pastHorizon && source < trajectory.sourceLength;
    var s = target;
    var easing = false;
    switch (m.blend) {
      case _Blend.none:
        break;
      case _Blend.ease:
        if (tau < 1) {
          easing = true;
          s = hermite(m.p0, m.m0, m.p1, m.m1, tau);
          // The curve is monotone between its ends; keep rounding inside.
          if (s < m.p0) {
            s = m.p0;
          } else if (s > m.p1) {
            s = m.p1;
          }
        }
      case _Blend.slide:
        var x = (t - m.startMicros) / m.slideMicros;
        if (x < 0) x = 0;
        if (x < 1) {
          easing = true;
          _catchingUp = true;
          s = hermite(m.p0, m.m0, m.p1, m.m1, x);
        }
      case _Blend.hold:
        final x = target - m.holdS;
        if (x < m.join) s = m.holdS + softPositive(x, m.join);
      case _Blend.glide:
        if (tau < 1) {
          final w = smoothstep(tau);
          _pointOnLine(m, target);
          _lat = m.fromLat + (_lat - m.fromLat) * w;
          _lon = m.fromLon + (_lon - m.fromLon) * w;
          _s = double.nan;
          _heading = m.line.headingAt(target);
          _animating = true;
          return;
        }
    }
    if (s < 0) {
      s = 0;
    } else if (s > m.length) {
      s = m.length;
    }
    _pointOnLine(m, s);
    _s = s;
    _heading = m.line.headingAt(s);
    _animating = moving || easing;
  }

  /// Writes the point at arc length [s] on [m]'s line into [_lat], [_lon],
  /// starting the segment search from the last one found.
  void _pointOnLine(_Motion m, double s) {
    final line = m.line;
    final cumulative = line.cumulativeDistances;
    final last = cumulative.length - 2;
    var i = m.segmentHint;
    if (i > last) i = last;
    if (s < cumulative[i] || (i < last && s >= cumulative[i + 1])) {
      if (i < last && s >= cumulative[i + 1] && s < cumulative[i + 2]) {
        i++;
      } else {
        final found = lastIndexAtOrBelow(cumulative, s, hi: last);
        i = found < 0 ? 0 : found;
      }
      m.segmentHint = i;
    }
    final start = cumulative[i];
    final length = cumulative[i + 1] - start;
    var f = length > 0 ? (s - start) / length : 0.0;
    if (f < 0) {
      f = 0;
    } else if (f > 1) {
      f = 1;
    }
    final a = line.points[i];
    final b = line.points[i + 1];
    _lat = a.lat + f * (b.lat - a.lat);
    _lon = a.lon + f * (b.lon - a.lon);
  }
}

enum _Blend { none, ease, slide, hold, glide }

/// One drawn motion: a target (a trajectory along a route, or a fixed
/// point) and how the drawn position reaches it from where it was.
class _Motion {
  _Motion(DisplayTuning tuning) : trajectory = StopTrajectory(tuning);

  String lineId = '';
  RouteDirection? direction;
  int recordedMicros = 0;

  // On route: the route, its drawn length, and the target along the
  // server's line.
  SimplifiedRoute? route;
  double length = 0;
  final StopTrajectory trajectory;

  // Off route: the fix, its reported heading (NaN when none) and the
  // heading drawn.
  double lat = 0;
  double lon = 0;
  double reportedHeading = double.nan;
  double heading = 0;

  // How the drawn position reaches the target, from startMicros: the
  // Hermite ends p0, p1 (metres on the drawn line) and tangents m0, m1
  // (metres per blend, or per slide), a slide's length, the held position
  // and its join distance, or the glide's start.
  _Blend blend = _Blend.none;
  int startMicros = 0;
  int slideMicros = 1;
  double p0 = 0;
  double p1 = 0;
  double m0 = 0;
  double m1 = 0;
  double holdS = 0;
  double join = 0;
  double fromLat = 0;
  double fromLon = 0;

  int segmentHint = 0;

  bool get isRoute => route != null;

  /// The drawn line; only on route.
  RouteLine get line => route!.line;

  void setTarget(TrackUpdate update, SimplifiedRoute? r, List<double>? stops) {
    lineId = update.lineId;
    direction = update.direction;
    recordedMicros = update.recordedAt.microsecondsSinceEpoch;
    lat = update.lat;
    lon = update.lon;
    reportedHeading = update.heading ?? double.nan;
    final s = update.s;
    if (s == null || r == null) {
      route = null;
      length = 0;
      trajectory.clear();
      return;
    }
    route = r;
    length = r.line.length;
    trajectory.set(s, update.v, r.sourceLength, stops);
  }

  /// Off route, heads at the reported heading, or at [fallback] when none
  /// was reported. On route the line gives the heading.
  void setOffRouteHeading(double fallback) {
    if (isRoute) return;
    heading = reportedHeading.isNaN ? fallback : reportedHeading;
  }

  void glideFrom(double fromLat, double fromLon) {
    blend = _Blend.glide;
    this.fromLat = fromLat;
    this.fromLon = fromLon;
  }

  /// Whether [other] has the same target, ignoring how it is reached.
  bool sameTarget(_Motion other) =>
      lineId == other.lineId &&
      direction == other.direction &&
      recordedMicros == other.recordedMicros &&
      identical(route, other.route) &&
      (isRoute
          ? trajectory.sameAs(other.trajectory)
          : lat == other.lat &&
                lon == other.lon &&
                (reportedHeading == other.reportedHeading ||
                    (reportedHeading.isNaN && other.reportedHeading.isNaN)));
}
