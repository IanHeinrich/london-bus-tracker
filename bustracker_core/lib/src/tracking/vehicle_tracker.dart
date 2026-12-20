import 'package:bustracker_core/src/estimation/along_track_estimator.dart';
import 'package:bustracker_core/src/estimation/kalman_along_track_estimator.dart';
import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/route_line.dart';
import 'package:bustracker_core/src/matching/map_matcher.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';
import 'package:bustracker_core/src/tracking/vehicle_flag.dart';

/// One GPS fix of one vehicle, as a [VehicleTracker] takes it.
class TrackedFix {
  /// Creates a fix taken at [recordedAt] at [position] on [lineId].
  const TrackedFix({
    required this.recordedAt,
    required this.position,
    required this.lineId,
    this.directionHint,
    this.bearing,
  });

  /// When the fix was taken (the feed's `RecordedAtTime`), not when it
  /// arrived.
  final DateTime recordedAt;

  /// Where the vehicle reported itself.
  final GeoPoint position;

  /// The line the vehicle reported it was running, as a network line id.
  final String lineId;

  /// The direction the feed reported, used only as a hint to the matcher.
  final RouteDirection? directionHint;

  /// The reported bearing in degrees clockwise from north, when given.
  final double? bearing;

  @override
  String toString() =>
      'TrackedFix($recordedAt, $position, $lineId, $directionHint)';
}

/// The live state of one vehicle: its latest fix, where it matched on its
/// route, the position estimate, and its flags.
///
/// Each fix is matched with [MapMatcher] against the line's direction lines,
/// carrying the previous match and the time since it, then fed to an
/// [KalmanAlongTrackEstimator]. The estimator restarts when the matched
/// direction changes, and the match history and estimator both restart when
/// the vehicle changes line or its line's shapes change (a different
/// `lines` map is passed).
///
/// It also keeps the fixes of the last [FlagThresholds.recentWindow] to
/// tell when the bus has stood still ([stuckSince]).
class VehicleTracker {
  /// Creates a tracker with no fixes yet.
  VehicleTracker({this.thresholds = const FlagThresholds()});

  /// The thresholds [flagsAt] applies.
  final FlagThresholds thresholds;

  final _estimator = KalmanAlongTrackEstimator();
  TrackedFix? _latestFix;
  Map<RouteDirection, RouteLine>? _lines;
  MapMatcher? _matcher;
  MatchResult? _match;

  // The estimator's belief at the latest fix, or null when it did not match.
  // Kept while the vehicle is off route, so the estimate carries on when it
  // rejoins; [s] and [speed] hide it meanwhile.
  AlongTrackEstimate? _estimate;
  final List<TrackedFix> _recent = [];
  DateTime? _stuckSince;
  GeoPoint? _stuckAnchor;

  /// Takes [fix], matched against [lines], one line per direction the
  /// vehicle's line runs. An empty [lines] means the line has no stored
  /// shape: the fix is kept but not matched.
  ///
  /// Pass the same map instance for as long as the line's shapes are
  /// unchanged; a different instance restarts matching and estimation.
  ///
  /// Returns false, changing nothing, when [fix] is not newer than the
  /// latest fix. If matching throws, the tracker is left as it was.
  bool observe(TrackedFix fix, Map<RouteDirection, RouteLine> lines) {
    final last = latestFix;
    if (last != null && !fix.recordedAt.isAfter(last.recordedAt)) {
      return false;
    }
    final sameRoute =
        last != null && last.lineId == fix.lineId && identical(lines, _lines);
    final matcher = sameRoute
        ? _matcher
        : (lines.isEmpty ? null : MapMatcher(lines));
    final previous = sameRoute ? _match : null;
    final match = matcher?.match(
      fix.position,
      hint: fix.directionHint,
      previous: previous?.state,
      sincePrevious: previous == null
          ? null
          : fix.recordedAt.difference(last!.recordedAt),
    );

    // Nothing below throws, so a failed match above changes nothing.
    if (!sameRoute) {
      _lines = lines;
      _matcher = matcher;
    }
    if (last != null && last.lineId != fix.lineId) {
      // A new line is a new trip: neither its history nor a still run
      // carries over.
      _recent.clear();
      _stuckSince = null;
      _stuckAnchor = null;
    }
    _recent.add(fix);
    // Bounded by time, so frequent reporters still hold [stuckAfter] of
    // history; the count cap only bounds memory.
    final oldest = fix.recordedAt.subtract(thresholds.recentWindow);
    _recent.removeWhere((kept) => kept.recordedAt.isBefore(oldest));
    while (_recent.length > thresholds.recentFixes) {
      _recent.removeAt(0);
    }
    _updateStuck(fix);
    _latestFix = fix;
    _match = match;
    if (match == null) {
      _estimator.reset();
      _estimate = null;
      return true;
    }
    if (previous == null || previous.direction != match.direction) {
      _estimator.reset();
    }
    _estimator.observe(AlongTrackObservation(fix.recordedAt, match.s));
    _estimate = _estimator.estimateAt(fix.recordedAt);
    return true;
  }

  /// Updates [stuckSince] for [fix], the newest of [_recent].
  ///
  /// A stuck bus stays stuck until a fix is more than
  /// [FlagThresholds.stuckClearMetres] from its anchor. Otherwise the
  /// trailing run of fixes, each within [FlagThresholds.stuckWithinMetres]
  /// of every other, makes it stuck once it has
  /// [FlagThresholds.stuckMinFixes] fixes spanning
  /// [FlagThresholds.stuckAfter].
  void _updateStuck(TrackedFix fix) {
    final anchor = _stuckAnchor;
    if (anchor != null) {
      if (distanceMetres(fix.position, anchor) > thresholds.stuckClearMetres) {
        _stuckSince = null;
        _stuckAnchor = null;
      }
      return;
    }
    final run = <TrackedFix>[fix];
    for (var i = _recent.length - 2; i >= 0; i--) {
      final candidate = _recent[i];
      final near = run.every(
        (f) =>
            distanceMetres(f.position, candidate.position) <=
            thresholds.stuckWithinMetres,
      );
      if (!near) break;
      run.add(candidate);
    }
    final oldest = run.last;
    if (run.length < thresholds.stuckMinFixes ||
        fix.recordedAt.difference(oldest.recordedAt) < thresholds.stuckAfter) {
      return;
    }
    var lat = 0.0;
    var lon = 0.0;
    for (final f in run) {
      lat += f.position.lat;
      lon += f.position.lon;
    }
    _stuckSince = oldest.recordedAt;
    _stuckAnchor = GeoPoint(lat / run.length, lon / run.length);
  }

  /// The newest fix taken, or null before any.
  TrackedFix? get latestFix => _latestFix;

  /// Where the latest fix matched, or null when its line has no shape.
  MatchResult? get match => _match;

  /// Whether the latest fix matched within the matcher's off-route distance.
  bool get onRoute => _match?.onRoute ?? false;

  /// The line of the matched direction, or null when there is no match.
  RouteLine? get line {
    final match = _match;
    return match == null ? null : _lines?[match.direction];
  }

  /// The matched direction, or the feed's hint when there is no match.
  RouteDirection? get direction =>
      _match?.direction ?? latestFix?.directionHint;

  /// The estimated arc length at the latest fix, within the matched line, in
  /// metres; null when the latest fix is not [onRoute], so a diverted bus is
  /// never drawn snapped onto its route.
  double? get s {
    final estimate = _estimate;
    final line = this.line;
    if (estimate == null || line == null || !onRoute) return null;
    return estimate.s.clamp(0.0, line.length);
  }

  /// The estimated speed along the line at the latest fix, in metres per
  /// second; null whenever [s] is, as speed along the line means nothing
  /// without a position on it.
  double? get speed => s == null ? null : _estimate?.v;

  /// Where to draw the vehicle: the point at [s] on the line while on route,
  /// otherwise the reported position. Null before any fix.
  GeoPoint? get position {
    final last = latestFix;
    if (last == null) return null;
    final s = this.s;
    return s == null ? last.position : line!.pointAt(s);
  }

  /// The heading to draw the vehicle at, in degrees clockwise from north:
  /// the line's heading at [s] while on route, otherwise the reported
  /// bearing.
  double? get headingDegrees {
    final s = this.s;
    return s == null ? latestFix?.bearing : line!.headingAt(s);
  }

  /// When the bus began standing still: the recorded time of the oldest
  /// fix of the still run that made it [VehicleFlag.stuck], or null when it
  /// is not stuck.
  ///
  /// Set once [FlagThresholds.stuckMinFixes] fixes spanning at least
  /// [FlagThresholds.stuckAfter] lie within
  /// [FlagThresholds.stuckWithinMetres] of each other, and cleared by the
  /// first fix more than [FlagThresholds.stuckClearMetres] from the run's
  /// centroid, however long the bus has stood. Says nothing about where
  /// the bus stands: see `stuckAllowedAt`.
  DateTime? get stuckSince => _stuckSince;

  /// The flags that hold at [now]: [VehicleFlag.stale] when the latest fix
  /// is older than [FlagThresholds.staleAfter], [VehicleFlag.offRoute] when
  /// the latest fix did not match on route, [VehicleFlag.stuck] when
  /// [stuckSince] is set and the bus is not stale. Empty before any fix.
  Set<VehicleFlag> flagsAt(DateTime now) {
    final last = latestFix;
    if (last == null) return const {};
    final match = _match;
    final stale = now.difference(last.recordedAt) > thresholds.staleAfter;
    return {
      if (stale) VehicleFlag.stale,
      if (match == null || !match.onRoute) VehicleFlag.offRoute,
      if (!stale && _stuckSince != null) VehicleFlag.stuck,
    };
  }
}
