import 'dart:convert';

import 'package:bustracker_lab/src/capture/capture_options.dart';
import 'package:bustracker_lab/src/capture/error_log.dart';
import 'package:bustracker_lab/src/capture/poller.dart';
import 'package:bustracker_lab/src/capture/schedule.dart';
import 'package:bustracker_lab/src/capture/traffic_records.dart';

/// The records in the decoded body of request number `request` of a round,
/// and how many entries were left out.
typedef SourceRecords =
    (List<Map<String, Object>>, int) Function(
      Object? json,
      int request,
      DateTime polledAt,
    );

/// A source polled on wall-clock slots: a round of [requests] every
/// [interval], each answer made into [records] for [kind]'s file.
///
/// A failed request is counted and logged at most once an hour per error
/// type, and never retried before the next slot, so a failing source costs
/// no extra calls.
class SourcePoller implements Poller {
  SourcePoller(
    this._context, {
    required this.kind,
    required this.interval,
    required this.requests,
    required this.records,
    required DateTime start,
  }) : next = slotFrom(start, interval, inclusive: true);

  final CaptureContext _context;
  final String kind;
  final Duration interval;
  final List<Uri> Function() requests;
  final SourceRecords records;

  @override
  DateTime next;

  @override
  bool ready(DateTime now) => !now.isBefore(next);

  @override
  Future<void> poll() async {
    final context = _context;
    for (final (i, url) in requests().indexed) {
      if (context.stopping) break;
      final polledAt = context.env.clock();
      try {
        final (found, skipped) = records(
          decodeJsonBody(await context.get(url)),
          i,
          polledAt,
        );
        context.hour.source(kind)
          ..ok += 1
          ..skipped += skipped;
        final lines = [for (final r in found) jsonEncode(r)];
        context.write(
          kind,
          lines,
          (hour) => hour.source(kind).records += lines.length,
        );
      } on Object catch (e, stack) {
        context.hour.source(kind).failed++;
        context.error(kind, e, stack, window: sourceErrorLogWindow);
      }
    }
    next = slotFrom(context.env.clock(), interval, inclusive: false);
  }
}

/// The TfL status sources, and TomTom's when there is a key, each first due
/// on the first slot from [start].
List<SourcePoller> extraSources(CaptureContext context, DateTime start) {
  final options = context.options;
  final tfl = context.tfl;
  final sources = [
    SourcePoller(
      context,
      kind: roadDisruptionsKind,
      interval: options.tflStatusInterval,
      requests: () => [
        tfl(['Road', 'all', 'Disruption']),
      ],
      records: (json, _, polledAt) =>
          roadDisruptionRecords(json, polledAt: polledAt),
      start: start,
    ),
    SourcePoller(
      context,
      kind: busLineStatusKind,
      interval: options.tflStatusInterval,
      requests: () => [
        tfl(['Line', 'Mode', 'bus', 'Status']),
      ],
      records: (json, _, polledAt) =>
          lineStatusRecords(json, polledAt: polledAt),
      start: start,
    ),
    SourcePoller(
      context,
      kind: roadStatusKind,
      interval: options.tflStatusInterval,
      requests: () => [
        tfl(['Road']),
      ],
      records: (json, _, polledAt) =>
          roadStatusRecords(json, polledAt: polledAt),
      start: start,
    ),
  ];
  final tomTomKey = options.tomTomApiKey;
  if (tomTomKey == null) return sources;
  final points = options.trafficPoints;
  return [
    ...sources,
    SourcePoller(
      context,
      kind: trafficIncidentsKind,
      interval: options.tomTomIncidentsInterval,
      requests: () => [
        tomTomApiUri.replace(
          pathSegments: ['traffic', 'services', '5', 'incidentDetails'],
          queryParameters: {
            'bbox': londonBoundingBox,
            'fields': tomTomIncidentFields,
            'language': 'en-GB',
            'timeValidityFilter': 'present',
            'key': tomTomKey,
          },
        ),
      ],
      records: (json, _, polledAt) =>
          tomTomIncidentRecords(json, polledAt: polledAt),
      start: start,
    ),
    if (points.isNotEmpty)
      SourcePoller(
        context,
        kind: trafficFlowKind,
        interval: options.tomTomFlowInterval,
        requests: () => [
          for (final point in points)
            tomTomApiUri.replace(
              pathSegments: [
                'traffic',
                'services',
                '4',
                'flowSegmentData',
                'absolute',
                '$tomTomFlowZoom',
                'json',
              ],
              queryParameters: {
                'point': '${point.lat},${point.lon}',
                'unit': 'KMPH',
                'key': tomTomKey,
              },
            ),
        ],
        records: (json, request, polledAt) => (
          [tomTomFlowRecord(json, point: points[request], polledAt: polledAt)],
          0,
        ),
        start: start,
      ),
  ];
}

/// The start line's account of the extra sources, with TomTom's calls a
/// day so its monthly free quota can be checked against the intervals.
String describeExtraSources(CaptureOptions options) {
  final tfl =
      'TfL road disruptions, bus line status and road corridors every '
      '${compactDuration(options.tflStatusInterval)}';
  if (options.tomTomApiKey == null) {
    return '$tfl; no TomTom traffic (TOMTOM_API_KEY not set)';
  }
  double perDay(Duration d) => const Duration(days: 1).inSeconds / d.inSeconds;
  final incidents = perDay(options.tomTomIncidentsInterval);
  final flow =
      perDay(options.tomTomFlowInterval) * options.trafficPoints.length;
  return '$tfl; TomTom incidents every '
      '${compactDuration(options.tomTomIncidentsInterval)} '
      '(${incidents.round()} calls a day) and flow at '
      '${options.trafficPoints.length} points every '
      '${compactDuration(options.tomTomFlowInterval)} '
      '(${flow.round()} calls a day)';
}
