import 'dart:async';
import 'dart:io';

import 'package:bustracker_lab/bustracker_lab.dart';
import 'package:test/test.dart';

import '../support/capture_harness.dart';

void main() {
  final start = DateTime.utc(2026, 12, 7, 10);

  group('traffic sources', () {
    test('records TfL road disruptions, bus line status and road corridors '
        'on 5-minute clock slots', () async {
      final h = Harness(
        DateTime.utc(2026, 12, 7, 10, 2, 30),
        answers: {Feed.status: tflStatusOk},
      );

      await h.run(duration: '7m');

      expect(
        h.http[Feed.status].map((r) => '${r.$1.minute} ${r.$2.path}'),
        ['5 /Road/all/Disruption', '5 /Line/Mode/bus/Status', '5 /Road'],
      );
      expect(
        h.http[Feed.status].map((r) => r.$2.queryParameters['app_key']),
        everyElement(tflKey),
      );
      expect(h.http[Feed.tomTom], isEmpty);
      expect(h.info.first, contains('TOMTOM_API_KEY not set'));

      final disruptions = h.records('road-disruptions-2026-12-07T10.ndjson.gz');
      expect(disruptions, hasLength(2));
      expect(disruptions.first, {
        'poll': '2026-12-07T10:05:00.000Z',
        'id': 'TIMS-236361',
        'category': 'Works',
        'subCategory': 'TfL works',
        'severity': 'Moderate',
        'ordinal': 7,
        'status': 'Active',
        'levelOfInterest': 'High',
        'location':
            '[A102] BLACKWALL TUNNEL (E14 ,SE10 ) (Greenwich,Tower '
            'Hamlets)',
        'point': [-0.004133, 51.506783],
        'geometry': {
          'type': 'Polygon',
          'coordinates': [
            [
              [-0.0072960186, 51.5090736218],
              [-0.0072448706, 51.5089039548],
              [-0.0069830282, 51.5086114278],
              [-0.0048432194, 51.506598288],
              [-0.0072960186, 51.5090736218],
            ],
          ],
        },
        'corridors': ['blackwall tunnel'],
        'start': '2026-12-11T22:00:00Z',
        'end': '2026-12-15T05:00:00Z',
        'lastModified': '2026-12-12T23:20:57Z',
        'currentUpdate':
            'Use an alternative route. Diverted traffic is flowing well.',
        'currentUpdateAt': '2026-12-12T23:20:56Z',
        'comments':
            '${'[A102] Blackwall Tunnel (Southbound) at the junction '
                'of [A12] Blackwall Tunnel Northern Approach - The tunnel is '
                'closed southbound due to works, from 22:00 on Friday until 05:00 '
                'on the following Tuesday on the following dates: Friday 04 '
                'December to Tuesday 08 December, Friday 11 December to Tuesday '
                '15 December.'.substring(0, maxCommentChars)}...',
        'hasClosures': false,
        'isProvisional': false,
        'streets': [
          {
            'name': '[A102] BLACKWALL TUNNEL (E14 ,SE10)',
            'closure': 'Closed',
            'directions': 'Southbound',
            'lines': [
              [
                [-0.005539, 51.508073],
                [-0.005455, 51.507999],
              ],
              [
                [-0.005187, 51.507744],
                [-0.004595, 51.507197],
              ],
            ],
          },
        ],
        'schedules': [
          {'start': '2026-12-11T22:00:00Z', 'end': '2026-12-15T05:00:00Z'},
        ],
      });
      expect(disruptions[1].keys, isNot(contains('geometry')));

      final lines = h.records('bus-line-status-2026-12-07T10.ndjson.gz');
      final reason =
          'EUSTON ROAD, NW1: Between 21:00 and 05:00 nightly from Friday 11 '
          'December until Tuesday 15 December, route 1 is on diversion in '
          'both directions due to works. Buses will not be serving stops '
          "from 'Upper Woburn Place (M)' to 'Southampton Row (B)', and from "
          "'Southampton Row/Theobalds Road (Y)' to 'Mornington Crescent "
          "Station/Camden Town Library (F)'.";
      expect(lines, [
        {
          'poll': '2026-12-07T10:05:00.000Z',
          'line': '1',
          'modified': '2026-12-02T11:19:57.767Z',
          'statuses': [
            {
              'severity': 0,
              'description': 'Special Service',
              'reason': reason,
              'diversion': true,
              'validity': [
                {
                  'from': '2026-12-12T21:00:00Z',
                  'to': '2026-12-12T23:59:00Z',
                  'isNow': false,
                },
              ],
              'category': 'PlannedWork',
              'disruptionCreated': '2026-11-28T18:41:00Z',
            },
          ],
        },
        {
          'poll': '2026-12-07T10:05:00.000Z',
          'line': '10',
          'modified': '2026-12-02T11:19:57.767Z',
          'statuses': [
            {
              'severity': 10,
              'description': 'Good Service',
              'diversion': false,
            },
          ],
        },
      ]);

      expect(h.records('road-status-2026-12-07T10.ndjson.gz').first, {
        'poll': '2026-12-07T10:05:00.000Z',
        'id': 'a1',
        'name': 'A1',
        'severity': 'Good',
        'description': 'No Exceptional Delays',
        'bounds': [
          [-0.25616, 51.5319],
          [-0.10234, 51.6562],
        ],
      });

      expect(h.manifest.single['sources'], {
        'road-disruptions': {'ok': 1, 'failed': 0, 'records': 2, 'skipped': 1},
        'bus-line-status': {'ok': 1, 'failed': 0, 'records': 2, 'skipped': 0},
        'road-status': {'ok': 1, 'failed': 0, 'records': 2, 'skipped': 0},
      });
    });

    test('records TomTom incidents and flow with a key', () async {
      final h = Harness(
        start,
        answers: {
          Feed.tomTom: (url, call) => call == 3
              ? throw HttpException('Connection closed', uri: url)
              : tomTomOk(url, call),
        },
      );
      h.variables['TOMTOM_API_KEY'] = tomTomKey;

      await h.run(duration: '1s', arguments: ['--tomtom-flow-interval', '30m']);

      final requests = h.http[Feed.tomTom].map((r) => r.$2).toList();
      expect(requests, hasLength(1 + trafficSamplePoints.length));
      expect(requests.first.path, '/traffic/services/5/incidentDetails');
      expect(requests.first.queryParameters, {
        'bbox': londonBoundingBox,
        'fields': tomTomIncidentFields,
        'language': 'en-GB',
        'timeValidityFilter': 'present',
        'key': tomTomKey,
      });
      expect(
        requests[1].path,
        '/traffic/services/4/flowSegmentData/absolute/16/json',
      );
      expect(requests[1].queryParameters, {
        'point': '51.52647,-0.13345',
        'unit': 'KMPH',
        'key': tomTomKey,
      });

      expect(h.records('traffic-incidents-2026-12-07T10.ndjson.gz'), [
        {
          'poll': '2026-12-07T10:00:00.000Z',
          'id': '4819f7bc7b3de4f8b4e3b39f1e9b9c43',
          'category': 6,
          'magnitude': 2,
          'events': [
            {'code': 101, 'description': 'Queuing traffic', 'category': 6},
          ],
          'start': '2026-12-07T09:41:30Z',
          'end': '2026-12-07T10:30:00Z',
          'from': 'Gower Street',
          'to': 'Upper Woburn Place',
          'lengthM': 412.6,
          'delayS': 95,
          'roads': ['A501'],
          'timeValidity': 'present',
          'probability': 'certain',
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [-0.13345, 51.52647],
              [-0.13201, 51.5269],
              [-0.1301, 51.52741],
            ],
          },
        },
      ]);

      final flow = h.records('traffic-flow-2026-12-07T10.ndjson.gz');
      expect(flow, hasLength(trafficSamplePoints.length - 1));
      expect(flow.first, {
        'poll': '2026-12-07T10:00:00.000Z',
        'point': 'euston-road',
        'lat': 51.52647,
        'lon': -0.13345,
        'frc': 'FRC2',
        'currentSpeed': 14,
        'freeFlowSpeed': 29,
        'currentTravelTime': 51,
        'freeFlowTravelTime': 25,
        'confidence': 0.93,
        'roadClosure': false,
        'segment': [
          [-0.133712, 51.526412],
          [-0.133201, 51.526528],
        ],
      });
      expect(
        flow.map((f) => f['point']),
        isNot(contains(trafficSamplePoints[2].id)),
      );
      expect(
        h.manifest.single['sources'],
        containsPair('traffic-flow', {
          'ok': trafficSamplePoints.length - 1,
          'failed': 1,
          'records': trafficSamplePoints.length - 1,
          'skipped': 0,
        }),
      );
      expect(h.warn, contains(contains('traffic-flow: HttpException')));
    });

    test('a failing source neither stops nor delays BODS and arrivals, costs '
        'no extra calls and logs once an hour', () async {
      final h = Harness(
        start,
        answers: {
          Feed.status: (url, _) => url.path == '/Road' ? ok('[]') : status(503),
          Feed.tomTom: (_, _) =>
              throw const SocketException('Connection refused'),
        },
      );
      h.variables['TOMTOM_API_KEY'] = tomTomKey;

      await h.run(duration: '61m', lines: '73');

      expect(h.http[Feed.bods], hasLength(61 * 4));
      expect(h.http[Feed.arrivals], hasLength(61));
      expect(
        h.http[Feed.status].where((r) => r.$2.path == '/Line/Mode/bus/Status'),
        hasLength(13),
      );
      expect(
        h.http[Feed.tomTom].where((r) => r.$2.path.contains('incident')),
        hasLength(3),
      );
      expect(h.fileNames, [
        'arrivals-2026-12-07T10.ndjson.gz',
        'fixes-2026-12-07T10.ndjson.gz',
        'manifest.ndjson',
      ]);
      expect(h.manifest.map((m) => m['bodsOk']), [240, 4]);
      expect(h.manifest.map((m) => m['tflOk']), [60, 1]);
      expect(
        h.manifest.first['sources'],
        containsPair('road-disruptions', {
          'ok': 0,
          'failed': 12,
          'records': 0,
          'skipped': 0,
        }),
      );
      expect(
        h.manifest.first['errors'],
        containsPair('bus-line-status HTTP 503', 12),
      );
      expect(
        h.warn.where((l) => l.contains('road-disruptions: HTTP 503')),
        hasLength(2),
      );
      expect(
        h.warn.where((l) => l.contains('traffic-incidents: SocketException')),
        hasLength(2),
      );
    });

    test('a source slow to answer never holds up a BODS poll', () async {
      final answered = Completer<void>();
      final h = Harness(
        start,
        answers: {
          Feed.bods: (_, call) {
            if (call == 2) answered.complete();
            return ok(siriXml);
          },
          Feed.status: (url, _) => url.path == '/Road/all/Disruption'
              ? answered.future.then((_) => ok('[]'))
              : ok('[]'),
        },
      );

      await h.run(duration: '1m');

      expect(h.seconds(Feed.bods, start), [0, 15, 30, 45]);
      expect(
        h.http[Feed.status].map(
          (r) => '${r.$1.difference(start).inSeconds} ${r.$2.path}',
        ),
        ['0 /Road/all/Disruption', '30 /Line/Mode/bus/Status', '30 /Road'],
      );
      expect(h.manifest.single['sources'], {
        'road-disruptions': {'ok': 1, 'failed': 0, 'records': 0, 'skipped': 0},
        'bus-line-status': {'ok': 1, 'failed': 0, 'records': 0, 'skipped': 0},
        'road-status': {'ok': 1, 'failed': 0, 'records': 0, 'skipped': 0},
      });
    });
  });
}
