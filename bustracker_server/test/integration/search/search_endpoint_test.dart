import 'package:bustracker_server/src/features/search/search_endpoint.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/network_seed.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  withServerpod('Given the search endpoint', (sessionBuilder, endpoints) {
    final token = runToken;

    setUp(useFreshNetworkIndex);

    Future<SearchResults> search(
      String query, {
      double? nearLat,
      double? nearLon,
    }) => endpoints.search.search(
      sessionBuilder,
      query,
      nearLat: nearLat,
      nearLon: nearLon,
    );

    List<String> stopNames(SearchResults r) => [
      for (final s in r.stops) s.stop.name,
    ];

    group('lines -', () {
      setUp(() async {
        final session = sessionBuilder.build();
        for (final suffix in ['10', '2', '1', '1a', '73']) {
          await seedLine(session, suffix);
        }
      });

      test('when searching a prefix then lines come back in route-number '
          'order', () async {
        final results = await search(token);

        expect(
          [for (final l in results.lines) l.name],
          [
            for (final s in ['1', '1A', '2', '10', '73'])
              '${token.toUpperCase()}$s',
          ],
        );
      });

      test('when searching a longer prefix then only lines starting with it '
          'match', () async {
        final results = await search('${token}1');

        expect(
          [for (final l in results.lines) l.name],
          [
            for (final s in ['1', '1A', '10']) '${token.toUpperCase()}$s',
          ],
        );
      });

      test('when searching in the other case then lines still match', () async {
        final lower = await search(token.toLowerCase());
        final upper = await search(token.toUpperCase());
        final mixed = await search(
          '${token.substring(0, 3).toUpperCase()}${token.substring(3)}',
        );

        expect(lower.lines, hasLength(5));
        expect(
          [for (final l in upper.lines) l.lineId],
          [
            for (final l in lower.lines) l.lineId,
          ],
        );
        expect(mixed.lines, hasLength(5));
      });

      test('when the query is only part-way into a name then no line '
          'matches', () async {
        // A prefix search: the middle of a name is not enough.
        final results = await search(token.substring(2));

        expect(results.lines, isEmpty);
      });

      test(
        'when the query has spaces around it then they are ignored',
        () async {
          final results = await search('  $token  ');

          expect(results.lines, hasLength(5));
        },
      );
    });

    group('stops -', () {
      test('when searching a name then stops containing it match in any '
          'case', () async {
        final session = sessionBuilder.build();
        await seedStop(session, idSuffix: 'a', name: '$token Green Park');
        await seedStop(session, idSuffix: 'b', name: 'North $token Green');
        await seedStop(session, idSuffix: 'c', name: 'Somewhere else');

        final results = await search('${token.toUpperCase()} GREEN PARK');

        expect(stopNames(results), ['$token Green Park']);
        final contains = await search('$token green park');
        expect(stopNames(contains), ['$token Green Park']);
        final middle = await search('north $token');
        expect(stopNames(middle), ['North $token Green']);
      });

      test('when searching an exact NaPTAN id then that stop is found '
          'whatever its name', () async {
        final session = sessionBuilder.build();
        final stop = await seedStop(
          session,
          idSuffix: 'exact',
          name: 'Nothing like the id',
        );
        await seedStop(session, idSuffix: 'exactly', name: 'Another');

        final results = await search(stop.naptanId);

        expect(
          [for (final s in results.stops) s.stop.naptanId],
          [
            stop.naptanId,
          ],
        );
      });

      test('when the exact NaPTAN id is typed in another case then the stop '
          'is still found', () async {
        final session = sessionBuilder.build();
        final stop = await seedStop(
          session,
          idSuffix: 'case',
          name: 'Nothing like the id',
        );

        final results = await search('  ${stop.naptanId.toLowerCase()} ');

        expect(
          [for (final s in results.stops) s.stop.naptanId],
          [
            stop.naptanId,
          ],
        );
      });

      test('when searching part of a NaPTAN id then it does not match by '
          'id', () async {
        final session = sessionBuilder.build();
        final stop = await seedStop(session, idSuffix: 'part', name: 'Plain');

        final results = await search(
          stop.naptanId.substring(0, stop.naptanId.length - 1),
        );

        expect(results.stops, isEmpty);
      });

      test(
        'when a stop is on a route then its summary names the line',
        () async {
          final session = sessionBuilder.build();
          final line = await seedLine(session, '73');
          final stop = await seedStop(
            session,
            idSuffix: 'served',
            name: '$token Interchange',
          );
          await seedRoute(session, line.lineId, [stop.naptanId]);

          final results = await search('$token Interchange');

          expect(results.stops.single.lineNames, [line.name]);
        },
      );

      test('when searching a stop name then without a position they come '
          'back by name', () async {
        final session = sessionBuilder.build();
        await seedStop(session, idSuffix: '1', name: '$token Charlie');
        await seedStop(session, idSuffix: '2', name: '$token Alpha');
        await seedStop(session, idSuffix: '3', name: '$token Bravo');

        final results = await search(token);

        expect(stopNames(results), [
          '$token Alpha',
          '$token Bravo',
          '$token Charlie',
        ]);
      });

      test('when given a position then the nearest stop comes first', () async {
        final session = sessionBuilder.build();
        await seedStop(
          session,
          idSuffix: '1',
          name: '$token Alpha far',
          lat: 51.60,
        );
        await seedStop(
          session,
          idSuffix: '2',
          name: '$token Bravo near',
          lat: 51.5001,
        );
        await seedStop(
          session,
          idSuffix: '3',
          name: '$token Charlie middle',
          lat: 51.52,
        );

        final results = await search(token, nearLat: 51.5, nearLon: -0.1);

        expect(stopNames(results), [
          '$token Bravo near',
          '$token Charlie middle',
          '$token Alpha far',
        ]);
      });

      test('when only one coordinate is given then the position is '
          'ignored', () async {
        final session = sessionBuilder.build();
        await seedStop(
          session,
          idSuffix: '1',
          name: '$token Alpha far',
          lat: 51.60,
        );
        await seedStop(
          session,
          idSuffix: '2',
          name: '$token Bravo near',
          lat: 51.5001,
        );

        final results = await search(token, nearLat: 51.5);

        expect(stopNames(results), ['$token Alpha far', '$token Bravo near']);
      });

      test('when more than 30 stops match then 30 come back, by name '
          'without a position', () async {
        final session = sessionBuilder.build();
        await seedStops(
          session,
          idPrefix: 'cap',
          stops: [
            for (var i = 0; i < 35; i++)
              (
                name: '$token Cap ${i.toString().padLeft(2, '0')}',
                lat: 51.5,
                lon: -0.1,
              ),
          ],
        );

        final results = await search(token);

        expect(results.stops, hasLength(30));
        expect(stopNames(results).first, '$token Cap 00');
        expect(stopNames(results).last, '$token Cap 29');
      });

      test('when more than 30 stops match and a position is given then the '
          '30 nearest are kept, not the first 30 by name', () async {
        final session = sessionBuilder.build();
        // The later the name, the nearer the stop.
        await seedStops(
          session,
          idPrefix: 'cap',
          stops: [
            for (var i = 0; i < 35; i++)
              (
                name: '$token Cap ${i.toString().padLeft(2, '0')}',
                lat: 51.5 + (34 - i) * 0.001,
                lon: -0.1,
              ),
          ],
        );

        final results = await search(token, nearLat: 51.5, nearLon: -0.1);

        expect(results.stops, hasLength(30));
        expect(stopNames(results).first, '$token Cap 34');
        expect(stopNames(results).last, '$token Cap 05');
      });
    });

    group('wildcards -', () {
      setUp(() async {
        final session = sessionBuilder.build();
        await seedLine(session, '1');
        await seedStop(session, idSuffix: 'p1', name: '$token Pct%Stop');
        await seedStop(session, idSuffix: 'p2', name: '$token PctXStop');
        await seedStop(session, idSuffix: 'u1', name: '$token Und_Stop');
        await seedStop(session, idSuffix: 'u2', name: '$token UndXStop');
        await seedStop(session, idSuffix: 'b1', name: '$token Back\\Stop');
        await seedStop(session, idSuffix: 'b2', name: '$token BackXStop');
      });

      final wildcards = <(String, String, List<String>)>[
        ('is only percent signs', '%%', []),
        ('is only underscores', '__', []),
        ('holds a percent sign', '$token Pct%S', ['$token Pct%Stop']),
        ('holds an underscore', '$token Und_S', ['$token Und_Stop']),
        ('holds a backslash', '$token Back\\S', ['$token Back\\Stop']),
      ];
      for (final (situation, query, names) in wildcards) {
        test(
          'when the query $situation then '
          '${names.isEmpty ? 'nothing matches' : 'only a literal one matches'}',
          () async {
            final results = await search(query);

            expect(stopNames(results), names);
            expect(results.lines, isEmpty);
          },
        );
      }

      test(
        'when a line prefix holds a wildcard then no line matches',
        () async {
          final results = await search('${token.substring(0, 2)}%');

          expect(results.lines, isEmpty);
        },
      );
    });

    group('query length -', () {
      // Names that differ throughout, so each query matches one stop.
      final longest =
          '$token ${'a' * (SearchEndpoint.maxQueryLength - token.length - 1)}';
      final tooLong =
          '$token ${'b' * (SearchEndpoint.maxQueryLength - token.length)}';

      setUp(() async {
        final session = sessionBuilder.build();
        await seedLine(session, '1');
        await seedStop(session, idSuffix: 'a', name: '$token Stop');
        await seedStop(session, idSuffix: 'b', name: longest);
        await seedStop(session, idSuffix: 'c', name: tooLong);
      });

      final lengths = <(String, String, List<String>)>[
        ('is empty', '', []),
        ('is a space', ' ', []),
        ('is one letter', 'a', []),
        ('is one letter once trimmed', '  a  ', []),
        ('is one percent sign', '%', []),
        ('is one underscore', '_', []),
        ('is as long as allowed', longest, [longest]),
        ('is as long as allowed once trimmed', '  $longest  ', [longest]),
        ('is one character too long', tooLong, []),
      ];
      for (final (situation, query, names) in lengths) {
        test(
          'when the query $situation then it '
          '${names.isEmpty ? 'finds nothing' : 'is answered'}',
          () async {
            final results = await search(query);

            expect(results.lines, isEmpty);
            expect(stopNames(results), names);
          },
        );
      }
    });
  });
}
