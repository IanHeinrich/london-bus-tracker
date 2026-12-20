import 'dart:math' as math;

import 'package:bustracker_core/src/drawing/line_bundles.dart';
import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/local_projection.dart';
import 'package:test/test.dart';

import '../support/plane.dart';

BundleStop stop(String id, double x, [double y = 5]) =>
    BundleStop(id, xy(x, y));

BundleLine<String> line(
  String key,
  List<(double, double)> points,
  List<BundleStop> stops,
) => BundleLine(key: key, line: lineThrough(points), stops: stops);

List<LocalPoint> local(LineBundle<String> bundle) => [
  for (final p in bundle.points) plane.toLocal(p),
];

double lengthOf(LineBundle<String> bundle) {
  var total = 0.0;
  for (var i = 1; i < bundle.points.length; i++) {
    total += distanceMetres(bundle.points[i - 1], bundle.points[i]);
  }
  return total;
}

/// The bundle's first and last points, rounded to the metre.
List<(int, int)> ends(LineBundle<String> bundle) {
  final points = local(bundle);
  return [
    for (final p in [points.first, points.last]) (p.x.round(), p.y.round()),
  ];
}

/// Checks what holds of every result: each bundle has two or more points,
/// none repeated back to back, and each line's bundles add up to its own
/// length to within [slackMetres].
void expectWellFormed(
  List<BundleLine<String>> input,
  List<LineBundle<String>> bundles, {
  double slackMetres = 0.01,
}) {
  for (final bundle in bundles) {
    expect(bundle.points.length, greaterThanOrEqualTo(2));
    expect(bundle.lines, isNotEmpty);
    for (var i = 1; i < bundle.points.length; i++) {
      expect(bundle.points[i], isNot(bundle.points[i - 1]));
    }
  }
  for (final l in input) {
    final drawn = bundles
        .where((b) => b.lines.contains(l.key))
        .fold(0.0, (sum, b) => sum + lengthOf(b));
    expect(drawn, closeTo(l.line.length, slackMetres), reason: l.key);
  }
}

void main() {
  group('two lines sharing a run of stops', () {
    // X runs A to D along y = 0; Y runs B to E traced 2 m north of it.
    final x = line(
      'X',
      [(0, 0), (1500, 0), (3000, 0)],
      [stop('A', 0), stop('B', 1000), stop('C', 2000), stop('D', 3000)],
    );
    final y = line(
      'Y',
      [(1000, 2), (2500, 2), (4000, 2)],
      [stop('B', 1000), stop('C', 2000), stop('D', 3000), stop('E', 4000)],
    );

    test('are one bundle where they share and alone either side', () {
      final bundles = bundleLines([x, y]);

      expect(
        [for (final b in bundles) b.lines],
        [
          ['X'],
          ['X', 'Y'],
          ['Y'],
        ],
      );
      expect(
        [for (final b in bundles) ends(b)],
        [
          [(0, 0), (1000, 0)],
          [(1000, 0), (3000, 0)],
          [(3000, 2), (4000, 2)],
        ],
      );
      expectWellFormed([x, y], bundles);
    });

    test('order their strands by input order and take the first line\'s '
        'shape', () {
      final bundles = bundleLines([y, x]);

      final shared = bundles.singleWhere((b) => b.lines.length == 2);
      expect(shared.lines, ['Y', 'X']);
      expect(ends(shared), [(1000, 2), (3000, 2)]);
      // The shared stretch keeps Y's vertex, not X's, and the cut at C.
      expect(local(shared).map((p) => p.x.round()), [
        1000,
        2000,
        2500,
        3000,
      ]);
    });
  });

  test('a line that shares nothing is one bundle along its whole shape, '
      'beyond its first and last stops', () {
    final x = line(
      'X',
      [(0, 0), (400, 0), (1000, 0)],
      [stop('A', 200), stop('B', 500), stop('C', 800)],
    );

    final bundles = bundleLines([x]);

    expect(bundles, hasLength(1));
    expect(bundles.single.lines, ['X']);
    expect(local(bundles.single).map((p) => p.x.round()), [
      0,
      200,
      400,
      500,
      800,
      1000,
    ]);
    expectWellFormed([x], bundles);
  });

  test('a line with no stops that land is drawn whole', () {
    final x = line('X', [(0, 0), (1000, 0)], [stop('A', 500, 300)]);
    final empty = line('E', [(0, 50), (1000, 50)], const []);

    final bundles = bundleLines([x, empty]);

    expect(
      [for (final b in bundles) b.lines],
      [
        ['X'],
        ['E'],
      ],
    );
    expectWellFormed([x, empty], bundles);
  });

  test('a stretch where three lines meet splits the bundle where one '
      'leaves', () {
    final stops = [for (var i = 0; i <= 4; i++) stop('S$i', i * 500.0)];
    final p = line('P', [(0, 0), (2000, 0)], stops);
    final q = line('Q', [(0, 0), (2000, 0)], stops);
    final r = line('R', [(0, 0), (1000, 0)], stops.sublist(0, 3));

    final bundles = bundleLines([p, q, r]);

    expect(
      [
        for (final b in bundles) [b.lines, ends(b)],
      ],
      [
        [
          ['P', 'Q', 'R'],
          [(0, 0), (1000, 0)],
        ],
        [
          ['P', 'Q'],
          [(1000, 0), (2000, 0)],
        ],
      ],
    );
    expectWellFormed([p, q, r], bundles);
  });

  test('a stop one line skips means the two share nothing there', () {
    final x = line(
      'X',
      [(0, 0), (2000, 0)],
      [stop('A', 0), stop('B', 1000), stop('C', 2000)],
    );
    final y = line('Y', [(0, 0), (2000, 0)], [stop('A', 0), stop('C', 2000)]);

    final bundles = bundleLines([x, y]);

    expect(
      [for (final b in bundles) b.lines],
      [
        ['X'],
        ['Y'],
      ],
    );
    expectWellFormed([x, y], bundles);
  });

  test('the two directions of a road do not bundle', () {
    final east = line(
      'east',
      [(0, 0), (2000, 0)],
      [stop('A1', 0, -5), stop('B1', 2000, -5)],
    );
    final west = line(
      'west',
      [(2000, 10), (0, 10)],
      [stop('B2', 2000, 15), stop('A2', 0, 15)],
    );

    final bundles = bundleLines([east, west]);

    expect(
      [for (final b in bundles) b.lines],
      [
        ['east'],
        ['west'],
      ],
    );
    expectWellFormed([east, west], bundles);
  });

  test('a line calling at stops twice keys each pass by occurrence', () {
    // L runs east along y = 0, round a block and east along y = 0 again,
    // calling at A and B on both passes; S calls at A and B once.
    final loop = line(
      'L',
      [(0, 0), (1000, 0), (1000, 500), (0, 500), (0, 0), (1000, 0)],
      [
        stop('A', 200),
        stop('B', 800),
        stop('C', 1000, 250),
        stop('D', 500, 500),
        stop('E', 0, 250),
        stop('A', 200),
        stop('B', 800),
      ],
    );
    final once = line(
      'S',
      [(0, 0), (1000, 0)],
      [stop('A', 200), stop('B', 800)],
    );

    final bundles = bundleLines([once, loop]);

    expect(
      [
        for (final b in bundles) [b.lines, lengthOf(b).round()],
      ],
      [
        [
          ['S'],
          200,
        ],
        [
          ['S', 'L'],
          600,
        ],
        [
          ['S'],
          200,
        ],
        [
          ['L'],
          200,
        ],
        [
          ['L'],
          3200,
        ],
      ],
    );
    expectWellFormed([once, loop], bundles);
  });

  group('stops out of order along the line', () {
    test('a stop a little behind the one before it cuts nothing '
        'backwards', () {
      final stops = [stop('A', 500), stop('B', 497), stop('C', 1000)];
      final x = line('X', [(0, 0), (2000, 0)], stops);
      final y = line('Y', [(0, 0), (2000, 0)], stops);

      final bundles = bundleLines([x, y]);

      for (final bundle in bundles) {
        final xs = [for (final p in local(bundle)) p.x];
        for (var i = 1; i < xs.length; i++) {
          expect(xs[i], greaterThan(xs[i - 1]));
        }
      }
      expect(
        [
          for (final b in bundles) [b.lines, ends(b)],
        ],
        [
          [
            ['X'],
            [(0, 0), (500, 0)],
          ],
          [
            ['X', 'Y'],
            [(500, 0), (1000, 0)],
          ],
          [
            ['X'],
            [(1000, 0), (2000, 0)],
          ],
          [
            ['Y'],
            [(0, 0), (500, 0)],
          ],
          [
            ['Y'],
            [(1000, 0), (2000, 0)],
          ],
        ],
      );
      expectWellFormed([x, y], bundles);
    });

    test('a stop that cannot be placed is left out and its neighbours '
        'pair up', () {
      final x = line(
        'X',
        [(0, 0), (2000, 0)],
        [stop('A', 200), stop('B', 800), stop('J', 300, 20), stop('C', 1200)],
      );
      final y = line(
        'Y',
        [(0, 0), (2000, 0)],
        [stop('A', 200), stop('B', 800), stop('C', 1200)],
      );

      final bundles = bundleLines([x, y]);

      final shared = bundles.singleWhere((b) => b.lines.length == 2);
      expect(ends(shared), [(200, 0), (1200, 0)]);
      expectWellFormed([x, y], bundles);
    });
  });

  test('20 lines of 80 stops bundle in milliseconds', () {
    // A wiggling trunk road with a stop on it every 50 m, so every line
    // cuts a stop at the same place. Line i runs 80 stops from stop 4i, so
    // neighbouring lines share most of their run.
    const stopCount = 156;
    double wiggle(double x) => 30 * math.sin(x / 400);
    final trunk = [
      for (var i = 0; i < stopCount; i++)
        BundleStop('S$i', xy(i * 50.0, wiggle(i * 50.0))),
    ];
    final lines = [
      for (var i = 0; i < 20; i++)
        BundleLine(
          key: 'L$i',
          line: lineThrough([
            for (var x = i * 200.0; x <= i * 200.0 + 79 * 50; x += 5)
              (x, wiggle(x)),
          ]),
          stops: trunk.sublist(i * 4, i * 4 + 80),
        ),
    ];

    final stopwatch = Stopwatch()..start();
    final bundles = bundleLines(lines);
    stopwatch.stop();

    expect(bundles.map((b) => b.lines.length).reduce(math.max), 20);
    expectWellFormed(lines, bundles);
    // Measured at about 15 ms in the test VM and 6 ms compiled. 2 s leaves
    // a slow machine over 100 times that, and still catches a slowdown of
    // that order.
    expect(
      stopwatch.elapsed,
      lessThan(const Duration(seconds: 2)),
      reason: 'took ${stopwatch.elapsedMilliseconds} ms',
    );
  });
}
