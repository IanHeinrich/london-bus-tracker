import 'package:bustracker_lab/src/util/time.dart';

/// One vehicle's fix from a SIRI-VM response, the feed's text kept as it
/// came except for the numbers.
class SiriVmFix {
  const SiriVmFix({
    required this.vehicleRef,
    required this.recordedAt,
    required this.lat,
    required this.lon,
    this.line,
    this.lineRef,
    this.directionRef,
    this.operatorRef,
    this.bearing,
    this.journeyRef,
    this.originRef,
    this.originName,
    this.originAimedDeparture,
    this.destinationRef,
    this.destinationName,
  });

  /// `VehicleRef`. On TfL's buses this is the registration plate, the same
  /// value as TfL's `vehicleId`.
  final String vehicleRef;

  /// `RecordedAtTime`, as the feed wrote it.
  final String recordedAt;

  final double lat;
  final double lon;

  /// `PublishedLineName`, such as "73" or "N29".
  final String? line;

  /// `LineRef`, an internal number rather than the route.
  final String? lineRef;

  /// `DirectionRef`, "1" or "2" on TfL's buses.
  final String? directionRef;

  final String? operatorRef;

  /// `Bearing` in degrees, quantised to 45 by the feed.
  final double? bearing;

  /// `VehicleJourneyRef`, usually TfL's `tripId`.
  final String? journeyRef;

  /// `OriginRef`, the NaPTAN id of the trip's first stop.
  final String? originRef;

  final String? originName;

  /// `OriginAimedDepartureTime`.
  final String? originAimedDeparture;

  /// `DestinationRef`, the NaPTAN id of the trip's last stop.
  final String? destinationRef;

  /// `DestinationName`, sometimes truncated by the feed.
  final String? destinationName;

  /// The fix as one line of the capture's `fixes-*.ndjson.gz` files, with
  /// the time we polled and the response's `ResponseTimestamp`. Absent
  /// fields are left out.
  Map<String, Object> toJson({
    required DateTime polledAt,
    required String responseTimestamp,
  }) => {
    'poll': isoUtc(polledAt),
    'responseTs': responseTimestamp,
    'vehicle': vehicleRef,
    'line': ?line,
    'lineRef': ?lineRef,
    'direction': ?directionRef,
    'operator': ?operatorRef,
    'lat': lat,
    'lon': lon,
    'bearing': ?bearing,
    'recordedAt': recordedAt,
    'journey': ?journeyRef,
    'origin': ?originRef,
    'originName': ?originName,
    'originDeparture': ?originAimedDeparture,
    'destination': ?destinationRef,
    'destinationName': ?destinationName,
  };
}

/// The fixes in one SIRI-VM response.
class SiriVmPoll {
  const SiriVmPoll(this.responseTimestamp, this.fixes, this.skipped);

  /// `ResponseTimestamp`, as the feed wrote it.
  final String responseTimestamp;

  /// Every vehicle with a plate, a recorded time and a position.
  final List<SiriVmFix> fixes;

  /// Vehicles left out for a missing or unreadable required field.
  final int skipped;
}

// Every element is matched by its local name, with any namespace prefix
// allowed, as BODS may or may not write one. A leaf's text holds no `<`, so
// it never spans a child element, and its closing tag must repeat the
// opening tag's local name (the `\1`), so it never closes on another
// element's tag.
final _responseTimestamp = RegExp(
  r'<(?:[\w.-]+:)?ResponseTimestamp(?:\s[^>]*)?>([^<]*)<',
);
final _activityOpen = RegExp(r'<(?:[\w.-]+:)?VehicleActivity(?:\s[^>]*)?>');
final _activityClose = RegExp(r'</(?:[\w.-]+:)?VehicleActivity\s*>');
final _leaf = RegExp(
  r'<(?:[\w.-]+:)?([\w.-]+)(?:\s[^>]*)?>([^<]*)</(?:[\w.-]+:)?\1\s*>',
);

/// The vehicles in the SIRI-VM document [xml].
///
/// A small scanner rather than an XML parser: SIRI-VM is machine-written,
/// and every field the capture keeps is a leaf element. Elements are matched
/// by local name, the first of each name in a `VehicleActivity` wins, and
/// the five predefined entities and character references are decoded.
///
/// Throws [FormatException] when there is no `ResponseTimestamp`.
SiriVmPoll parseSiriVm(String xml) {
  final timestamp = _responseTimestamp.firstMatch(xml)?[1]?.trim();
  if (timestamp == null || timestamp.isEmpty) {
    throw const FormatException('SIRI-VM body has no ResponseTimestamp');
  }
  final fixes = <SiriVmFix>[];
  var skipped = 0;
  var position = 0;
  while (true) {
    final open = _firstFrom(_activityOpen, xml, position);
    if (open == null) break;
    final close = _firstFrom(_activityClose, xml, open.end);
    if (close == null) break;
    final fields = <String, String>{};
    for (final leaf in _leaf.allMatches(xml.substring(open.end, close.start))) {
      fields.putIfAbsent(leaf[1]!, () => _decodeEntities(leaf[2]!.trim()));
    }
    final fix = _fix(fields);
    if (fix == null) {
      skipped++;
    } else {
      fixes.add(fix);
    }
    position = close.end;
  }
  return SiriVmPoll(_decodeEntities(timestamp), fixes, skipped);
}

RegExpMatch? _firstFrom(RegExp pattern, String input, int start) {
  final matches = pattern.allMatches(input, start).iterator;
  return matches.moveNext() ? matches.current : null;
}

SiriVmFix? _fix(Map<String, String> f) {
  final vehicleRef = _nonEmpty(f['VehicleRef']);
  final recordedAt = _nonEmpty(f['RecordedAtTime']);
  final lat = double.tryParse(f['Latitude'] ?? '');
  final lon = double.tryParse(f['Longitude'] ?? '');
  if (vehicleRef == null ||
      recordedAt == null ||
      DateTime.tryParse(recordedAt) == null ||
      lat == null ||
      lon == null ||
      !lat.isFinite ||
      !lon.isFinite ||
      lat.abs() > 90 ||
      lon.abs() > 180) {
    return null;
  }
  final bearing = double.tryParse(f['Bearing'] ?? '');
  return SiriVmFix(
    vehicleRef: vehicleRef,
    recordedAt: recordedAt,
    lat: lat,
    lon: lon,
    line: _nonEmpty(f['PublishedLineName']),
    lineRef: _nonEmpty(f['LineRef']),
    directionRef: _nonEmpty(f['DirectionRef']),
    operatorRef: _nonEmpty(f['OperatorRef']),
    bearing: bearing != null && bearing.isFinite ? bearing : null,
    journeyRef: _nonEmpty(f['VehicleJourneyRef']),
    originRef: _nonEmpty(f['OriginRef']),
    originName: _nonEmpty(f['OriginName']),
    originAimedDeparture: _nonEmpty(f['OriginAimedDepartureTime']),
    destinationRef: _nonEmpty(f['DestinationRef']),
    destinationName: _nonEmpty(f['DestinationName']),
  );
}

String? _nonEmpty(String? value) =>
    value == null || value.isEmpty ? null : value;

final _entity = RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|amp|lt|gt|quot|apos);');

String _decodeEntities(String text) {
  if (!text.contains('&')) return text;
  return text.replaceAllMapped(_entity, (m) {
    final name = m[1]!;
    switch (name) {
      case 'amp':
        return '&';
      case 'lt':
        return '<';
      case 'gt':
        return '>';
      case 'quot':
        return '"';
      case 'apos':
        return "'";
    }
    final code = name.startsWith('#x')
        ? int.tryParse(name.substring(2), radix: 16)
        : int.tryParse(name.substring(1));
    return code == null || code > 0x10FFFF ? m[0]! : String.fromCharCode(code);
  });
}
