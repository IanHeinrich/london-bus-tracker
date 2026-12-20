import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/matching/map_matcher.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';
import 'package:test/test.dart';

import '../fixtures/route73.dart';

void main() {
  final matcher = MapMatcher(route73Lines());

  /// Whether [fix] is in an overlap: both lines within [MapMatcher.hintPenaltyMetres]
  /// of each other's offset, so without a hint the first fix is a coin toss.
  bool inOverlap(GeoPoint fix) {
    final [a, b] = [
      for (final line in matcher.lines.values) line.project(fix).offsetMetres,
    ];
    return (a - b).abs() < matcher.hintPenaltyMetres;
  }

  /// Whether [fix] is within [MapMatcher.terminusMetres] of where one line
  /// ends and the other starts: a bus there may be on either trip.
  bool atTerminus(GeoPoint fix) {
    final out = matcher.lines[RouteDirection.outbound]!.points;
    final inb = matcher.lines[RouteDirection.inbound]!.points;
    bool near(GeoPoint p) => distanceMetres(fix, p) <= matcher.terminusMetres;
    return (near(out.last) && near(inb.first)) ||
        (near(inb.last) && near(out.first));
  }

  test('one fix per bus, unhinted, snaps close to the line', () {
    final fixes = route73Fixes();
    expect(fixes, hasLength(14));
    final offsets = <double>[];
    for (final fix in fixes) {
      final result = matcher.match(fix.position);
      if (!inOverlap(fix.position) && !atTerminus(fix.position)) {
        expect(result.direction, fix.direction, reason: fix.vehicle);
      }
      offsets.add(result.offsetMetres);
    }
    offsets.sort();
    expect((offsets[6] + offsets[7]) / 2, lessThan(15));
  });

  test('ten minutes of fixes, unhinted, follow DirectionRef', () {
    final byVehicle = route73CaptureByVehicle();
    var total = 0;
    final offsets = <double>[];
    final disagreements = <String>[];
    var allowedCount = 0;
    byVehicle.forEach((vehicle, fixes) {
      MatchState? previous;
      DateTime? previousAt;
      var settled = false;
      for (final (i, fix) in fixes.indexed) {
        final result = matcher.match(
          fix.position,
          previous: previous,
          sincePrevious: previousAt == null
              ? null
              : fix.recordedAt.difference(previousAt),
        );
        total++;
        offsets.add(result.offsetMetres);
        if (result.direction == fix.direction) {
          settled = true;
        } else {
          final allowed =
              atTerminus(fix.position) ||
              (!settled && inOverlap(fixes.first.position));
          if (allowed) allowedCount++;
          if (!allowed) disagreements.add('$vehicle #$i ${fix.recordedAt}');
        }
        previous = result.state;
        previousAt = fix.recordedAt;
      }
    });
    expect(total, 187);
    expect(disagreements, isEmpty);
    // One first fix in an overlap and four fixes at terminus stands.
    expect(allowedCount, lessThanOrEqualTo(5));
    offsets.sort();
    expect(offsets[offsets.length ~/ 2], lessThan(15));
  });
}
