import 'dart:convert';

import 'package:bustracker_core/bustracker_core.dart'
    show GeoPoint, RouteDirection;
import 'package:bustracker_server/src/feeds/non_empty.dart';
import 'package:xml/xml.dart' show XmlException;
import 'package:xml/xml_events.dart';

import 'vehicle_position_source.dart';

/// The vehicles in a SIRI-VM response, read as a stream of XML events so the
/// document (about 6 MB for every TfL bus) is never held whole.
///
/// Elements are matched by local name, so a namespace prefix does not
/// matter. A vehicle missing its plate, line name, position or recorded time
/// is counted in [VehicleBatch.skipped] and left out.
///
/// Throws [FormatException] when the body is not well-formed XML or has no
/// `ResponseTimestamp`.
Future<VehicleBatch> parseSiriVm(Stream<List<int>> xmlBytes) async {
  DateTime? responseTimestamp;
  final fixes = <VehicleFix>[];
  var skipped = 0;
  Map<String, String>? activity;
  String? leaf;
  final text = StringBuffer();

  try {
    await for (final events in utf8.decoder.bind(xmlBytes).toXmlEvents()) {
      for (final event in events) {
        if (event is XmlStartElementEvent) {
          final name = event.localName;
          if (name == _activity) activity = {};
          text.clear();
          leaf = event.isSelfClosing ? null : name;
        } else if (event is XmlTextEvent) {
          if (leaf != null) text.write(event.value);
        } else if (event is XmlCDATAEvent) {
          if (leaf != null) text.write(event.value);
        } else if (event is XmlEndElementEvent) {
          final name = event.localName;
          final current = activity;
          if (name == _activity && current != null) {
            final fix = _fix(current);
            if (fix == null) {
              skipped++;
            } else {
              fixes.add(fix);
            }
            activity = null;
          } else if (name == leaf) {
            final value = text.toString().trim();
            if (current != null) {
              current.putIfAbsent(name, () => value);
            } else if (name == 'ResponseTimestamp') {
              responseTimestamp ??= DateTime.tryParse(value)?.toUtc();
            }
          }
          leaf = null;
        }
      }
    }
  } on XmlException catch (e) {
    throw FormatException('SIRI-VM body is not well-formed XML: ${e.message}');
  }

  final timestamp = responseTimestamp;
  if (timestamp == null) {
    throw const FormatException('SIRI-VM body has no ResponseTimestamp');
  }
  return VehicleBatch(
    responseTimestamp: timestamp,
    fixes: fixes,
    skipped: skipped,
  );
}

const String _activity = 'VehicleActivity';

VehicleFix? _fix(Map<String, String> f) {
  final plate = nonEmpty(f['VehicleRef']);
  final lineName = nonEmpty(f['PublishedLineName']);
  final lat = double.tryParse(f['Latitude'] ?? '');
  final lon = double.tryParse(f['Longitude'] ?? '');
  final recordedAt = DateTime.tryParse(f['RecordedAtTime'] ?? '')?.toUtc();
  if (plate == null ||
      lineName == null ||
      lat == null ||
      lon == null ||
      recordedAt == null ||
      !lat.isFinite ||
      !lon.isFinite ||
      lat.abs() > 90 ||
      lon.abs() > 180) {
    return null;
  }
  final bearing = double.tryParse(f['Bearing'] ?? '');
  return VehicleFix(
    plate: plate,
    lineId: lineName.toLowerCase(),
    lineName: lineName,
    position: GeoPoint(lat, lon),
    recordedAt: recordedAt,
    direction: _direction(f['DirectionRef']),
    bearing: bearing != null && bearing.isFinite ? bearing : null,
    destinationRef: nonEmpty(f['DestinationRef']),
    destinationName: nonEmpty(f['DestinationName']),
  );
}

/// BODS gives 1 or 2. Assumed 1 outbound and 2 inbound for every line, as
/// on route 73; the matcher treats it only as a hint. Some publishers write
/// the words instead.
RouteDirection? _direction(String? ref) => switch (ref?.toLowerCase()) {
  '1' || 'outbound' => RouteDirection.outbound,
  '2' || 'inbound' => RouteDirection.inbound,
  _ => null,
};
