import 'dart:convert';

import 'package:bustracker_lab/src/util/json_values.dart';
import 'package:bustracker_lab/src/util/time.dart';

/// A point on a captured line's road where TomTom's Flow Segment Data is
/// asked for the speed of the segment nearest to it.
class TrafficPoint {
  const TrafficPoint(this.id, this.lat, this.lon);

  /// A short name for the road, stable across captures.
  final String id;

  /// WGS84, as TomTom takes it.
  final double lat;
  final double lon;
}

/// Twenty points on the 20 lines the capture first recorded arrivals for,
/// spread from Whitehall to the outer boroughs. Each was snapped onto a
/// line's TfL route sequence (`/Line/{id}/Route/Sequence/outbound`,
/// December 2026); the comment names the captured lines within 60 m of it.
/// Central points sit where several captured lines share the road; the
/// outer ones give each remaining line one point away from town-centre
/// junctions where possible.
const trafficSamplePoints = [
  TrafficPoint('euston-road', 51.52647, -0.13345), // 18, 205, 390, 73
  TrafficPoint('whitehall', 51.50389, -0.12621), // 12, 24
  TrafficPoint('high-holborn', 51.51749, -0.12131), // 38
  TrafficPoint('old-street', 51.52580, -0.08676), // 55, 205
  TrafficPoint('essex-road', 51.54001, -0.09689), // 38, 73
  TrafficPoint('camden-road', 51.54908, -0.12885), // 29, 390, n29
  TrafficPoint('kingsland-road', 51.53503, -0.07697), // 149
  TrafficPoint('stoke-newington-road', 51.56116, -0.07068), // 149
  TrafficPoint('mile-end-road', 51.52099, -0.05020), // 25, 205
  TrafficPoint('romford-road', 51.54650, 0.02565), // 25, 86
  TrafficPoint('walworth-road', 51.48777, -0.09553), // 12
  TrafficPoint('green-lanes', 51.57740, -0.09880), // 29, n29
  TrafficPoint('tottenham-high-road', 51.59355, -0.06963), // 149
  TrafficPoint('harrow-road', 51.52466, -0.20255), // 18
  TrafficPoint('uxbridge-road-acton', 51.50667, -0.24983), // 207, n207
  TrafficPoint('uxbridge-road-southall', 51.51156, -0.38069), // 207, n207
  TrafficPoint('harrow-town-centre', 51.58172, -0.33308), // 140, 183
  TrafficPoint('ewell-road', 51.38991, -0.29796), // 281
  TrafficPoint('bromley-common', 51.37481, 0.04474), // 358
  TrafficPoint('bexleyheath-broadway', 51.45696, 0.14233), // 96
];

/// The longest free text kept from a road disruption's `comments`.
const maxCommentChars = 300;

/// The longest free text kept from a bus line status's `reason`.
const maxReasonChars = 1000;

/// The records of a decoded TfL `/Road/all/Disruption` body [json], one per
/// disruption, and how many entries were left out for having no `id`.
///
/// Throws [FormatException] when the body is not a list.
(List<Map<String, Object>>, int) roadDisruptionRecords(
  Object? json, {
  required DateTime polledAt,
}) => _each(json, 'road disruptions', (d) {
  final id = jsonText(d['id']);
  if (id == null) return null;
  return {
    'poll': isoUtc(polledAt),
    'id': id,
    'category': ?jsonText(d['category']),
    'subCategory': ?jsonText(d['subCategory']),
    'severity': ?jsonText(d['severity']),
    'ordinal': ?_number(d['ordinal']),
    'status': ?jsonText(d['status']),
    'levelOfInterest': ?jsonText(d['levelOfInterest']),
    'location': ?jsonText(d['location']),
    'point': ?_coordinates(d['point']),
    'geometry': ?_geometry(d['geometry']),
    'corridors': ?_strings(d['corridorIds']),
    'start': ?jsonText(d['startDateTime']),
    'end': ?jsonText(d['endDateTime']),
    'lastModified': ?jsonText(d['lastModifiedTime']),
    'currentUpdate': ?_truncate(jsonText(d['currentUpdate']), maxCommentChars),
    'currentUpdateAt': ?jsonText(d['currentUpdateDateTime']),
    'comments': ?_truncate(jsonText(d['comments']), maxCommentChars),
    'hasClosures': ?_bool(d['hasClosures']),
    'isProvisional': ?_bool(d['isProvisional']),
    'streets': ?_list(d['streets'], (s) {
      final name = jsonText(s['name']);
      if (name == null) return null;
      return {
        'name': name,
        'closure': ?jsonText(s['closure']),
        'directions': ?jsonText(s['directions']),
        'lines': ?_list(s['segments'], (g) => _coordinates(g['lineString'])),
      };
    }),
    'disruptionLines': ?_list(
      d['roadDisruptionLines'],
      (l) => {
        'isDiversion': ?_bool(l['isDiversion']),
        'geometry': ?_geometry(l['multiLineString']),
        'start': ?jsonText(l['startDate']),
        'end': ?jsonText(l['endDate']),
        'startTime': ?jsonText(l['startTime']),
        'endTime': ?jsonText(l['endTime']),
      },
    ),
    'schedules': ?_list(
      d['recurringSchedules'],
      (s) => {
        'start': ?jsonText(s['startTime']),
        'end': ?jsonText(s['endTime']),
      },
    ),
  };
});

/// The records of a decoded TfL `/Line/Mode/bus/Status` body [json], one
/// per line, and how many entries were left out for having no `id`.
///
/// Throws [FormatException] when the body is not a list.
(List<Map<String, Object>>, int) lineStatusRecords(
  Object? json, {
  required DateTime polledAt,
}) => _each(json, 'line statuses', (line) {
  final id = jsonText(line['id']);
  if (id == null) return null;
  final statuses = _list(line['lineStatuses'], (s) {
    final reason = jsonText(s['reason']);
    final disruption = s['disruption'];
    final description = disruption is Map
        ? jsonText(disruption['description'])
        : null;
    final text = '${reason ?? ''} ${description ?? ''}'.toLowerCase();
    return {
      'severity': ?_number(s['statusSeverity']),
      'description': ?jsonText(s['statusSeverityDescription']),
      'reason': ?_truncate(reason, maxReasonChars),
      'diversion': text.contains('divert') || text.contains('diversion'),
      'validity': ?_list(
        s['validityPeriods'],
        (v) => {
          'from': ?jsonText(v['fromDate']),
          'to': ?jsonText(v['toDate']),
          'isNow': ?_bool(v['isNow']),
        },
      ),
      if (disruption is Map) ...{
        'category': ?jsonText(disruption['category']),
        'type': ?jsonText(disruption['type']),
        'closureText': ?jsonText(disruption['closureText']),
        if (description != null && description != reason)
          'disruption': _truncate(description, maxReasonChars)!,
        'disruptionCreated': ?jsonText(disruption['created']),
        'disruptionUpdated': ?jsonText(disruption['lastUpdate']),
      },
    };
  });
  return {
    'poll': isoUtc(polledAt),
    'line': id,
    'modified': ?jsonText(line['modified']),
    'statuses': statuses ?? const <Object>[],
  };
});

/// The records of a decoded TfL `/Road` body [json], one per corridor, and
/// how many entries were left out for having no `id`.
///
/// Throws [FormatException] when the body is not a list.
(List<Map<String, Object>>, int) roadStatusRecords(
  Object? json, {
  required DateTime polledAt,
}) => _each(json, 'road corridors', (r) {
  final id = jsonText(r['id']);
  if (id == null) return null;
  return {
    'poll': isoUtc(polledAt),
    'id': id,
    'name': ?jsonText(r['displayName']),
    'group': ?jsonText(r['group']),
    'severity': ?jsonText(r['statusSeverity']),
    'description': ?jsonText(r['statusSeverityDescription']),
    'bounds': ?_coordinates(r['bounds']),
    'aggregationStart': ?jsonText(r['statusAggregationStartDate']),
    'aggregationEnd': ?jsonText(r['statusAggregationEndDate']),
  };
});

/// The `fields` value asking TomTom's Incident Details for everything
/// [tomTomIncidentRecords] keeps.
const tomTomIncidentFields =
    '{incidents{type,geometry{type,coordinates},properties{id,iconCategory,'
    'magnitudeOfDelay,events{description,code,iconCategory},startTime,'
    'endTime,from,to,length,delay,roadNumbers,timeValidity,'
    'probabilityOfOccurrence,numberOfReports,lastReportTime}}}';

/// The records of a decoded TomTom Incident Details v5 body [json], one per
/// incident, and how many were left out for having no `properties.id`.
///
/// Throws [FormatException] when the body has no `incidents` list.
(List<Map<String, Object>>, int) tomTomIncidentRecords(
  Object? json, {
  required DateTime polledAt,
}) {
  final incidents = json is Map ? json['incidents'] : null;
  return _each(incidents, 'incidents', (incident) {
    final p = incident['properties'];
    if (p is! Map) return null;
    final id = jsonText(p['id']);
    if (id == null) return null;
    return {
      'poll': isoUtc(polledAt),
      'id': id,
      'category': ?_number(p['iconCategory']),
      'magnitude': ?_number(p['magnitudeOfDelay']),
      'events': ?_list(
        p['events'],
        (e) => {
          'code': ?_number(e['code']),
          'description': ?jsonText(e['description']),
          'category': ?_number(e['iconCategory']),
        },
      ),
      'start': ?jsonText(p['startTime']),
      'end': ?jsonText(p['endTime']),
      'from': ?jsonText(p['from']),
      'to': ?jsonText(p['to']),
      'lengthM': ?_number(p['length']),
      'delayS': ?_number(p['delay']),
      'roads': ?_strings(p['roadNumbers']),
      'timeValidity': ?jsonText(p['timeValidity']),
      'probability': ?jsonText(p['probabilityOfOccurrence']),
      'reports': ?_number(p['numberOfReports']),
      'lastReport': ?jsonText(p['lastReportTime']),
      'geometry': ?_geometry(incident['geometry']),
    };
  });
}

/// The record of a decoded TomTom Flow Segment Data v4 body [json] for
/// [point].
///
/// Throws [FormatException] when the body has no `flowSegmentData`.
Map<String, Object> tomTomFlowRecord(
  Object? json, {
  required TrafficPoint point,
  required DateTime polledAt,
}) {
  final f = json is Map ? json['flowSegmentData'] : null;
  if (f is! Map) throw const FormatException('no flowSegmentData');
  final coordinates = f['coordinates'];
  return {
    'poll': isoUtc(polledAt),
    'point': point.id,
    'lat': point.lat,
    'lon': point.lon,
    'frc': ?jsonText(f['frc']),
    'currentSpeed': ?_number(f['currentSpeed']),
    'freeFlowSpeed': ?_number(f['freeFlowSpeed']),
    'currentTravelTime': ?_number(f['currentTravelTime']),
    'freeFlowTravelTime': ?_number(f['freeFlowTravelTime']),
    'confidence': ?_number(f['confidence']),
    'roadClosure': ?_bool(f['roadClosure']),
    'segment': ?(coordinates is Map
        ? _list(coordinates['coordinate'], (c) {
            final lat = _number(c['latitude']);
            final lon = _number(c['longitude']);
            return lat == null || lon == null ? null : [lon, lat];
          })
        : null),
  };
}

/// [json] as a list of maps, each made a record by [record] or left out
/// when it gives null; with the count left out.
(List<Map<String, Object>>, int) _each(
  Object? json,
  String what,
  Map<String, Object>? Function(Map<dynamic, dynamic>) record,
) {
  if (json is! List) throw FormatException('$what is not a list');
  final records = <Map<String, Object>>[];
  var skipped = 0;
  for (final entry in json) {
    final parsed = entry is Map ? record(entry) : null;
    if (parsed == null) {
      skipped++;
    } else {
      records.add(parsed);
    }
  }
  return (records, skipped);
}

/// The maps in [value] made into [T] by [item], those giving null left out;
/// null when [value] is not a list or nothing is left.
List<T>? _list<T extends Object>(
  Object? value,
  T? Function(Map<dynamic, dynamic>) item,
) {
  if (value is! List) return null;
  final out = [
    for (final entry in value)
      if (entry is Map) ?item(entry),
  ];
  return out.isEmpty ? null : out;
}

List<String>? _strings(Object? value) {
  if (value is! List) return null;
  final out = [for (final v in value) ?jsonText(v)];
  return out.isEmpty ? null : out;
}

/// A GeoJSON geometry's `type` and `coordinates`, its `crs` dropped; or an
/// Entity Framework `DbGeography`'s well-known text as `{"wkt": ...}`.
Map<String, Object>? _geometry(Object? value) {
  if (value is! Map) return null;
  final type = jsonText(value['type']);
  final coordinates = value['coordinates'];
  if (type != null && coordinates is List) {
    return {'type': type, 'coordinates': coordinates};
  }
  final inner = value['geography'];
  final wkt = jsonText(
    inner is Map ? inner['wellKnownText'] : value['wellKnownText'],
  );
  return wkt == null ? null : {'wkt': wkt};
}

/// TfL's coordinate strings, such as `"[-0.17,51.52]"` or
/// `"[[-0.25,51.53],[-0.10,51.65]]"`, decoded; null if not JSON numbers.
Object? _coordinates(Object? value) {
  final text = jsonText(value);
  if (text == null) return null;
  try {
    final decoded = jsonDecode(text);
    return decoded is List && decoded.isNotEmpty ? decoded : null;
  } on FormatException {
    return null;
  }
}

String? _truncate(String? text, int max) =>
    text == null || text.length <= max ? text : '${text.substring(0, max)}...';

num? _number(Object? value) => value is num && value.isFinite ? value : null;

bool? _bool(Object? value) => value is bool ? value : null;
