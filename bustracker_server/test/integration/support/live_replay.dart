import 'dart:async';

import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/live/live_pipeline.dart';
import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:bustracker_server/src/features/live/live_stream.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../test_tools/serverpod_test_tools.dart';
import 'boxes.dart';
import 'fake_clock.dart';
import 'live_app.dart';
import 'network_seed.dart';
import 'poll_replay.dart';
import 'replay_vehicle_source.dart';
import 'shared_state.dart';

/// The live endpoint fed by the recorded BODS polls: its clock, its feed, the
/// poller between them, and the calls an app makes.
class LiveReplay {
  LiveReplay(this._sessionBuilder, this._endpoints);

  final TestSessionBuilder _sessionBuilder;
  final TestEndpoints _endpoints;

  final List<RecordedPoll> polls = route73Polls();

  late FakeClock clock;
  late ReplayVehicleSource bods;
  late LivePoller poller;

  /// One per stream opened, in order: completing it ends that stream's wait
  /// for its first subscription.
  late List<Completer<void>> timeouts;

  /// Starts afresh at the first poll with route 73 stored; for `setUp`.
  Future<void> start() async {
    clock = FakeClock(polls.first.fetched);
    bods = ReplayVehicleSource();
    newPipeline();
    await seedNetwork(_sessionBuilder.build());
  }

  /// Replaces the process's live pipeline, and the poller feeding it.
  void newPipeline({
    int maxStreams = LivePipeline.defaultMaxStreams,
    Duration snapshotSpacing = Limits.liveSnapshotSpacing,
  }) {
    timeouts = [];
    resetSharedState(
      clock: clock,
      maxStreams: maxStreams,
      snapshotSpacing: snapshotSpacing,
      delay: (wait) {
        expect(wait, LiveStream.firstSubscriptionTimeout);
        final timeout = Completer<void>();
        timeouts.add(timeout);
        return timeout.future;
      },
    );
    poller = replayPoller(bods);
  }

  Future<PollOutcome> pollOnce([LivePoller? which]) =>
      (which ?? poller).pollOnce(_sessionBuilder.build());

  /// Polls [poll] at its fetch time; something must already be watching.
  Future<void> play(RecordedPoll poll) async {
    clock.now = poll.fetched;
    bods.current = poll;
    expect(await pollOnce(), PollOutcome.polled);
  }

  /// Plays [count] polls from [from], asking for a line at each, which keeps
  /// demand up as a watching app would. Returns every live bus after each.
  Future<List<List<LiveVehicle>>> replay(int count, {int from = 0}) async {
    final seen = <List<LiveVehicle>>[];
    for (final poll in polls.skip(from).take(count)) {
      clock.now = poll.fetched;
      await line('73');
      await play(poll);
      seen.add(await buses());
    }
    return seen;
  }

  Future<LiveSnapshot> line(String lineId) =>
      _endpoints.live.lineVehicles(_sessionBuilder, lineId);

  /// Every live bus on the recorded lines, inside [box] if given, asked for
  /// line by line: what a stream should agree with.
  Future<List<LiveVehicle>> buses({Box? box}) async => [
    for (final lineId in ['73', 'n73', '38'])
      for (final v in (await line(lineId)).vehicles)
        if (box == null || isInside(v, box)) v,
  ];

  LiveApp open() => LiveApp(
    (subscriptions) =>
        _endpoints.live.subscribe(_sessionBuilder, subscriptions),
  );
}

Set<String> plates(Iterable<LiveVehicle> vehicles) => {
  for (final v in vehicles) v.plate,
};

/// The bus with [plate] among [vehicles], or null.
LiveVehicle? vehicle(Iterable<LiveVehicle> vehicles, String plate) =>
    vehicles.where((v) => v.plate == plate).firstOrNull;

bool isInside(LiveVehicle v, Box box) =>
    v.lat >= box.$1 && v.lat <= box.$3 && v.lon >= box.$2 && v.lon <= box.$4;

void expectInside(Iterable<LiveVehicle> vehicles, Box box) {
  for (final v in vehicles) {
    expect(isInside(v, box), isTrue, reason: '${v.plate} is outside the box');
  }
}
