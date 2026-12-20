import 'dart:convert';

import 'package:bustracker_lab/src/capture/capture_options.dart';
import 'package:bustracker_lab/src/capture/poller.dart';
import 'package:bustracker_lab/src/capture/schedule.dart';
import 'package:bustracker_lab/src/capture/siri_vm_fixes.dart';

/// Far more than the ~9,000 buses TfL runs.
const _maxVehicles = 50000;

/// The BODS SIRI-VM feed, every [CaptureOptions.bodsInterval], backing off
/// after failures. Writes a fix only when its vehicle's recorded time is
/// new.
class BodsPoller implements Poller {
  BodsPoller(this._context, DateTime start) : next = start;

  final CaptureContext _context;

  @override
  DateTime next;

  var _failures = 0;

  // Each vehicle's last recorded time, least recently updated first.
  final _lastFix = <String, String>{};

  @override
  bool ready(DateTime now) => !now.isBefore(next);

  @override
  Future<void> poll() async {
    final context = _context;
    final options = context.options;
    final polledAt = context.env.clock();
    final url = bodsFeedUri.replace(
      queryParameters: {
        'operatorRef': options.operatorRef,
        'api_key': options.bodsApiKey,
      },
    );
    final SiriVmPoll siri;
    try {
      siri = parseSiriVm(decodeBody(await context.get(url)));
    } on Object catch (e, stack) {
      context.hour.bodsFailed++;
      _failures++;
      next = polledAt.add(
        backoff(options.bodsInterval, _failures, options.maxBackoff),
      );
      context.error('bods', e, stack);
      return;
    }
    final hour = context.hour..bodsOk += 1;
    _failures = 0;
    next = following(next, options.bodsInterval, context.env.clock());

    final lines = <String>[];
    for (final fix in siri.fixes) {
      hour.vehiclesSeen.add(fix.vehicleRef);
      if (_lastFix[fix.vehicleRef] == fix.recordedAt) continue;
      remember(_lastFix, fix.vehicleRef, fix.recordedAt, _maxVehicles);
      hour.vehiclesWithFix.add(fix.vehicleRef);
      lines.add(
        jsonEncode(
          fix.toJson(
            polledAt: polledAt,
            responseTimestamp: siri.responseTimestamp,
          ),
        ),
      );
    }
    hour.skippedRows += siri.skipped;
    context.write(fixesKind, lines, (hour) => hour.fixes += lines.length);
  }
}
