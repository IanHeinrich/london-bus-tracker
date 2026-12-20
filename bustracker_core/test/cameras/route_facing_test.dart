import 'package:bustracker_core/src/cameras/route_facing.dart';
import 'package:test/test.dart';

import '../support/plane.dart';

void main() {
  test('on a straight road a camera looking along it gives 0 and one '
      'looking across gives 90', () {
    final east = lineThrough([(0, 0), (1000, 0)]);

    expect(facingAngleToRoute(east, 500, 90), closeTo(0, 0.5));
    expect(facingAngleToRoute(east, 500, 0), closeTo(90, 0.5));
    expect(facingAngleToRoute(east, 500, 135), closeTo(45, 0.5));
  });

  test('a camera looking against the traffic gives 0, as with it', () {
    final east = lineThrough([(0, 0), (1000, 0)]);

    expect(facingAngleToRoute(east, 500, 270), closeTo(0, 0.5));
  });

  test('at a right-angle turn a camera looking along the road the line '
      'leaves by gives 0', () {
    // East to (1000, 0), then north.
    final turn = lineThrough([(0, 0), (1000, 0), (1000, 1000)]);

    // A metre before the corner: the segment and incoming leg run east,
    // only the outgoing leg turns north.
    expect(facingAngleToRoute(turn, 999, 0), closeTo(0, 2));
    expect(facingAngleToRoute(turn, 999, 0, legMetres: 0.5), closeTo(90, 0.5));
    // A metre after it the line arrived from the west.
    expect(facingAngleToRoute(turn, 1001, 90), closeTo(0, 2));
    // Well before the corner every way is east.
    expect(facingAngleToRoute(turn, 900, 0), closeTo(90, 0.5));
  });

  test('at the ends of the line the legs are what is left of it', () {
    final east = lineThrough([(0, 0), (1000, 0)]);

    expect(facingAngleToRoute(east, 0, 270), closeTo(0, 0.5));
    expect(facingAngleToRoute(east, 0, 0), closeTo(90, 0.5));
    expect(facingAngleToRoute(east, 1000, 90), closeTo(0, 0.5));
    expect(facingAngleToRoute(east, 1000, 180), closeTo(90, 0.5));
    final short = lineThrough([(0, 0), (10, 0)]);
    expect(facingAngleToRoute(short, 5, 270), closeTo(0, 0.5));
  });
}
