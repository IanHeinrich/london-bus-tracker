import 'dart:math' as math;

import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/route_line.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';

/// What [MapMatcher.match] remembers about a vehicle between fixes.
class MatchState {
  /// Creates a state: the vehicle was at [s] metres along [direction].
  const MatchState({required this.direction, required this.s});

  /// The direction of the last match.
  final RouteDirection direction;

  /// Arc length of the last match along [direction]'s line, in metres.
  final double s;

  @override
  String toString() => 'MatchState($direction, s: $s)';
}

/// The outcome of matching one fix to a route.
class MatchResult {
  /// Creates a result.
  const MatchResult({
    required this.direction,
    required this.projection,
    required this.onRoute,
    required this.state,
  });

  /// The direction the fix was matched to.
  final RouteDirection direction;

  /// Where the fix lands on [direction]'s line.
  final LineProjection projection;

  /// Whether [offsetMetres] is within the matcher's `offRouteMetres`. A bus
  /// further off is diverted, or not on this route at all.
  final bool onRoute;

  /// The state to pass as `previous` with the vehicle's next fix.
  final MatchState state;

  /// Arc length along [direction]'s line, in metres.
  double get s => projection.s;

  /// Distance from the fix to the line, in metres.
  double get offsetMetres => projection.offsetMetres;

  @override
  String toString() =>
      'MatchResult($direction, s: $s, offsetMetres: $offsetMetres, '
      'onRoute: $onRoute)';
}

/// Snaps GPS fixes onto one route's direction lines and picks the direction.
///
/// Each direction is scored as the fix's offset from its line plus penalties
/// in metres, and the lowest score wins. An offset counts for at most
/// `offRouteMetres`: beyond that the bus is off the line, as on a diversion,
/// at a terminus stand or in a GPS glitch, and how far off says little about
/// which direction it is running.
///
/// * With a previous match, the same direction is searched only from
///   `backtrackToleranceMetres` behind the previous `s` to as far ahead as
///   the bus could have gone at `maxSpeedMetresPerSecond`, so a looping line
///   cannot jump to its other pass. That candidate has no penalty. If it is
///   pinned to an edge of the window, the bus is really behind or beyond
///   it, so its offset counts in full rather than capped.
/// * A closest point outside that window costs `backwardPenaltyMetres` if
///   it is behind and `inconsistencyPenaltyMetres` if it is ahead.
/// * The opposite direction costs `turnaroundPenaltyMetres` if the fix is
///   near its start and the previous match near the end of its own line,
///   close enough to have driven in the time; otherwise
///   `inconsistencyPenaltyMetres`. Going backwards costs more than having
///   had the wrong direction, so a bus that seems to reverse along an
///   overlap is switched to the other direction.
/// * A direction other than the hint costs `hintPenaltyMetres`, which is
///   less than the inconsistency penalty: the hint settles a first fix where
///   the directions overlap, but does not override consistent progress.
/// * `inconsistencyPenaltyMetres` is above `offRouteMetres`, so a bus
///   diverted off its line, still progressing along it, keeps its direction
///   (off route) even when it runs along the other direction's line.
/// * Equal scores go to the smaller offset, then the hint, then the
///   previous direction.
/// * Where a fix is within `terminusMetres` of the end of one line and the
///   start of the other, the bus could be finishing one trip or starting
///   the next. There the hint decides, or without one the previous
///   direction, and the direction switches only once the fix makes sense
///   only as the new direction.
class MapMatcher {
  /// Creates a matcher over [lines], one line per direction the route runs.
  ///
  /// Throws an [ArgumentError] if [lines] is empty.
  MapMatcher(
    Map<RouteDirection, RouteLine> lines, {
    this.offRouteMetres = 60,
    this.maxSpeedMetresPerSecond = 25,
    this.backtrackToleranceMetres = 50,
    this.hintPenaltyMetres = 15,
    this.turnaroundPenaltyMetres = 10,
    this.inconsistencyPenaltyMetres = 70,
    this.backwardPenaltyMetres = 90,
    this.terminusMetres = 200,
  }) : lines = Map.unmodifiable(lines) {
    if (lines.isEmpty) {
      throw ArgumentError.value(lines, 'lines', 'must not be empty');
    }
  }

  /// The elapsed time assumed when `match` gets a previous state but no
  /// `sincePrevious`.
  static const Duration assumedElapsed = Duration(seconds: 120);

  /// The line for each direction.
  final Map<RouteDirection, RouteLine> lines;

  /// The largest offset, in metres, at which a fix still counts as on route.
  final double offRouteMetres;

  /// The fastest a bus is assumed to travel along its line, in metres per
  /// second.
  final double maxSpeedMetresPerSecond;

  /// How far, in metres, a fix may land behind the previous one before it
  /// counts as going backwards. Also the slack added to the reachable
  /// distance for GPS noise.
  final double backtrackToleranceMetres;

  /// The score added to a direction that disagrees with the hint.
  final double hintPenaltyMetres;

  /// The score added to switching direction at the end of a line.
  final double turnaroundPenaltyMetres;

  /// The score added to switching direction away from a line end, or to
  /// jumping further ahead than the bus could have driven. Keep it above
  /// [offRouteMetres], or a diverted bus can flip direction.
  final double inconsistencyPenaltyMetres;

  /// The score added to landing more than [backtrackToleranceMetres] behind
  /// the previous match in the same direction.
  final double backwardPenaltyMetres;

  /// How close, in metres, a fix must be to a line's first or last point to
  /// count as at that terminus.
  final double terminusMetres;

  /// Matches [fix] to a direction and an arc length.
  ///
  /// [hint] is the direction the feed reports (from BODS `DirectionRef`).
  /// [previous] is the state from this vehicle's last result, and
  /// [sincePrevious] the time between that fix and this one; without it,
  /// [assumedElapsed] is used. A hint or previous direction that has no line
  /// here is ignored.
  MatchResult match(
    GeoPoint fix, {
    RouteDirection? hint,
    MatchState? previous,
    Duration? sincePrevious,
  }) {
    final usableHint = lines.containsKey(hint) ? hint : null;
    final prior = previous != null && lines.containsKey(previous.direction)
        ? previous
        : null;
    final candidates = _candidates(fix, prior, sincePrevious);

    double scoreOf(_Candidate c) =>
        (c.capped
            ? math.min(c.projection.offsetMetres, offRouteMetres)
            : c.projection.offsetMetres) +
        c.penalty +
        (usableHint != null && c.direction != usableHint
            ? hintPenaltyMetres
            : 0);
    _Candidate? bestOf(Iterable<_Candidate> options) {
      _Candidate? best;
      var bestScore = double.infinity;
      for (final c in options) {
        final score = scoreOf(c);
        if (score < bestScore ||
            (score == bestScore &&
                _preferOnTie(c, best!, usableHint, prior?.direction))) {
          best = c;
          bestScore = score;
        }
      }
      return best;
    }

    var chosen = bestOf(candidates)!;
    final preferred = usableHint ?? prior?.direction;
    if (preferred != null &&
        chosen.direction != preferred &&
        _atSharedTerminus(fix, preferred, chosen.direction)) {
      chosen = bestOf(candidates.where((c) => c.direction == preferred))!;
    }
    return MatchResult(
      direction: chosen.direction,
      projection: chosen.projection,
      onRoute: chosen.projection.offsetMetres <= offRouteMetres,
      state: MatchState(direction: chosen.direction, s: chosen.projection.s),
    );
  }

  /// The places [fix] could match, each with its penalty: the closest
  /// point on each line, and with a [prior] match also the closest within
  /// the reach of where it was (see [MapMatcher]).
  List<_Candidate> _candidates(
    GeoPoint fix,
    MatchState? prior,
    Duration? sincePrevious,
  ) {
    if (prior == null) {
      return [
        for (final MapEntry(key: direction, value: line) in lines.entries)
          _Candidate(direction, line.project(fix), 0),
      ];
    }
    final elapsed = sincePrevious ?? assumedElapsed;
    final seconds = elapsed.isNegative
        ? 0.0
        : elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final reach = maxSpeedMetresPerSecond * seconds + backtrackToleranceMetres;
    final candidates = <_Candidate>[];
    for (final MapEntry(key: direction, value: line) in lines.entries) {
      final free = line.project(fix);
      if (direction == prior.direction) {
        final from = prior.s - backtrackToleranceMetres;
        final to = prior.s + reach;
        candidates.add(_windowed(direction, line, fix, from, to, 0));
        if (free.s < from) {
          candidates.add(_Candidate(direction, free, backwardPenaltyMetres));
        } else if (free.s > to) {
          candidates.add(
            _Candidate(direction, free, inconsistencyPenaltyMetres),
          );
        }
      } else {
        final remaining = lines[prior.direction]!.length - prior.s;
        final budget = reach - remaining;
        if (budget >= 0) {
          candidates.add(
            _windowed(direction, line, fix, 0, budget, turnaroundPenaltyMetres),
          );
        }
        if (budget < 0 || free.s > budget) {
          candidates.add(
            _Candidate(direction, free, inconsistencyPenaltyMetres),
          );
        }
      }
    }
    return candidates;
  }

  /// A candidate searched between [fromS] and [toS] on [line]. Its offset is
  /// capped unless the closest point is pinned to a window edge that is not
  /// an end of the line.
  static _Candidate _windowed(
    RouteDirection direction,
    RouteLine line,
    GeoPoint fix,
    double fromS,
    double toS,
    double penalty,
  ) {
    const pinnedMetres = 0.5;
    final projection = line.projectWithin(fix, fromS, toS);
    final pinned =
        (fromS > 0 && projection.s - fromS < pinnedMetres) ||
        (toS < line.length && toS - projection.s < pinnedMetres);
    return _Candidate(direction, projection, penalty, capped: !pinned);
  }

  /// Whether [fix] is at the end of one of [a] and [b] and the start of the
  /// other.
  bool _atSharedTerminus(GeoPoint fix, RouteDirection a, RouteDirection b) {
    final lineA = lines[a]!;
    final lineB = lines[b]!;
    bool near(GeoPoint terminus) =>
        distanceMetres(fix, terminus) <= terminusMetres;
    return (near(lineA.points.last) && near(lineB.points.first)) ||
        (near(lineA.points.first) && near(lineB.points.last));
  }

  static bool _preferOnTie(
    _Candidate challenger,
    _Candidate holder,
    RouteDirection? hint,
    RouteDirection? previous,
  ) {
    final a = challenger.projection.offsetMetres;
    final b = holder.projection.offsetMetres;
    if (a != b) return a < b;
    if (challenger.direction == holder.direction) return false;
    if (hint != null) return challenger.direction == hint;
    return challenger.direction == previous;
  }
}

class _Candidate {
  _Candidate(
    this.direction,
    this.projection,
    this.penalty, {
    this.capped = true,
  });

  final RouteDirection direction;
  final LineProjection projection;
  final double penalty;
  final bool capped;
}
