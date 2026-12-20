import 'dart:convert';
import 'dart:io';

import 'package:bustracker_server/src/feeds/bods/siri_vm_parsing.dart';
import 'package:bustracker_server/src/feeds/bods/vehicle_position_source.dart';
import 'package:xml/xml.dart';

/// One recorded BODS poll: when it was fetched, the feed's response time,
/// and one row per vehicle as `[vehicleRef, publishedLineName,
/// recordedAtTime, latitude, longitude, bearing, directionRef,
/// destinationRef]`.
class RecordedPoll {
  RecordedPoll(this.fetched, this.responseTimestamp, this.rows);

  final DateTime fetched;
  final DateTime responseTimestamp;
  final List<List<String?>> rows;
}

/// 30 consecutive real polls, 10 s apart from 09:48 UTC on a Sunday: every
/// route 73 and N73 row (parked buses included) and two line 38 buses that
/// share route 73's roads. From `test/fixtures/bods/route73_polls.json`.
List<RecordedPoll> route73Polls() {
  final json =
      jsonDecode(
            File('test/fixtures/bods/route73_polls.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  return [
    for (final poll in json['polls'] as List)
      RecordedPoll(
        DateTime.parse(poll['fetched'] as String),
        DateTime.parse(poll['responseTimestamp'] as String),
        [
          for (final row in poll['rows'] as List)
            [for (final cell in row as List) cell as String?],
        ],
      ),
  ];
}

/// [poll] as the SIRI-VM XML BODS would have sent.
String renderSiriVm(RecordedPoll poll) {
  final builder = XmlBuilder();
  void leaf(String name, String? value) {
    if (value != null) builder.element(name, nest: value);
  }

  builder.element(
    'Siri',
    attributes: {'version': '2.0', 'xmlns': 'http://www.siri.org.uk/siri'},
    nest: () {
      builder.element(
        'ServiceDelivery',
        nest: () {
          leaf('ResponseTimestamp', poll.responseTimestamp.toIso8601String());
          builder.element(
            'VehicleMonitoringDelivery',
            nest: () {
              for (final [plate, line, recordedAt, lat, lon, bearing, dir, dest]
                  in poll.rows) {
                builder.element(
                  'VehicleActivity',
                  nest: () {
                    leaf('RecordedAtTime', recordedAt);
                    builder.element(
                      'MonitoredVehicleJourney',
                      nest: () {
                        leaf('DirectionRef', dir);
                        leaf('PublishedLineName', line);
                        leaf('OperatorRef', 'TFLO');
                        leaf('DestinationRef', dest);
                        builder.element(
                          'VehicleLocation',
                          nest: () {
                            leaf('Longitude', lon);
                            leaf('Latitude', lat);
                          },
                        );
                        leaf('Bearing', bearing);
                        leaf('VehicleRef', plate);
                      },
                    );
                  },
                );
              }
            },
          );
        },
      );
    },
  );
  return builder.buildDocument().toXmlString();
}

/// A [VehiclePositionSource] that answers with whichever recorded poll the
/// test last set, rendered as SIRI-VM XML and read by the real parser.
class ReplayVehicleSource implements VehiclePositionSource {
  /// The poll the next [fetch] answers with.
  RecordedPoll? current;

  /// When set, [fetch] throws it, as BODS failing would.
  Exception? failure;

  /// How many times [fetch] was called.
  int fetches = 0;

  @override
  Future<VehicleBatch> fetch() async {
    fetches++;
    final failing = failure;
    if (failing != null) throw failing;
    final poll = current;
    if (poll == null) throw StateError('No poll set to replay');
    return parseSiriVm(Stream.value(utf8.encode(renderSiriVm(poll))));
  }
}
