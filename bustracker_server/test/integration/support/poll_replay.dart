import 'package:bustracker_server/src/features/live/live_pipeline.dart';
import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:bustracker_server/src/feeds/bods/vehicle_position_source.dart';
import 'package:serverpod/serverpod.dart' show Session, Uuid;
import 'package:test/test.dart';

import 'replay_vehicle_source.dart';

/// A stand-in for the BODS key, so a poller has one to read.
const testApiKey = 'test-key-not-a-real-one';

/// A [LivePoller] on [LivePipeline.shared] that fetches from [source] with
/// [apiKey] (null for none).
///
/// [instanceId] says who holds the poll lease. It defaults to one unique to
/// this poller, so two pollers made by default contend for it.
LivePoller replayPoller(
  VehiclePositionSource source, {
  String? apiKey = testApiKey,
  String? instanceId,
  Future<void> Function(Duration)? delay,
}) => LivePoller(
  LivePipeline.shared,
  sourceFor: (_) => source,
  readApiKey: (_) => apiKey,
  instanceId: instanceId ?? 'replay-${const Uuid().v4()}',
  delay: delay,
);

/// Polls [poll] once through a fresh poller on [LivePipeline.shared], and
/// expects the poll to have been taken.
Future<void> pollReplay(Session session, RecordedPoll poll) async {
  final source = ReplayVehicleSource()..current = poll;
  expect(await replayPoller(source).pollOnce(session), PollOutcome.polled);
}
