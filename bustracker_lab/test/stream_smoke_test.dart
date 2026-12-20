import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_lab/bustracker_lab.dart';
import 'package:test/test.dart';

/// A stand-in for the server's stream, the boundary the smoke client talks
/// through: a snapshot for every subscription received, then a delta on a
/// timer, until [endAfter] if set.
LiveStreamOpener _fakeServer({
  Duration? endAfter,
  Object? failWith,
  bool snapshots = true,
}) {
  return (subscriptions) {
    final out = StreamController<LiveUpdate>();
    LiveUpdate update({required bool snapshot}) => LiveUpdate(
      serverTime: DateTime.utc(2026, 12, 6),
      isSnapshot: snapshot,
      vehicles: const [],
      removed: const [],
      truncated: false,
    );
    final sub = subscriptions.listen((_) {
      if (snapshots) out.add(update(snapshot: true));
    });
    final ticker = Timer.periodic(
      const Duration(milliseconds: 40),
      (_) => out.add(update(snapshot: false)),
    );
    if (endAfter != null) {
      Timer(endAfter, () {
        if (failWith != null) out.addError(failWith);
        unawaited(out.close());
      });
    }
    out.onCancel = () {
      ticker.cancel();
      return sub.cancel();
    };
    return out.stream;
  };
}

Future<StreamSmokeResult> _run(LiveStreamOpener open, List<String> lines) {
  return runStreamSmoke(
    open: open,
    close: () async {},
    box: smokeBox,
    duration: const Duration(milliseconds: 400),
    log: lines.add,
  );
}

void main() {
  group('runStreamSmoke', () {
    test('passes when a snapshot arrives and the stream stays up, and asks '
        'again halfway', () async {
      final lines = <String>[];
      final result = await _run(_fakeServer(), lines);

      expect(result.passed, isTrue, reason: result.failure);
      expect(result.snapshots, 2);
      expect(result.snapshotsAfterChange, 1);
      expect(result.deltas, greaterThan(0));
      expect(lines.where((l) => l.contains('changing the box')), hasLength(1));
    });

    for (final (scenario, server, failure) in [
      (
        'the server refuses the stream',
        _fakeServer(
          endAfter: const Duration(milliseconds: 100),
          failWith: TooManyStreamsException(message: 'full'),
        ),
        'TooManyStreamsException',
      ),
      (
        'the stream ends before the run does',
        _fakeServer(endAfter: const Duration(milliseconds: 100)),
        'StreamEnded',
      ),
      (
        'the stream stays up but never sends a snapshot',
        _fakeServer(snapshots: false),
        'NoSnapshot',
      ),
    ]) {
      test('fails, naming $failure, when $scenario', () async {
        final result = await _run(server, []);

        expect(result.passed, isFalse);
        expect(result.failure, contains(failure));
      });
    }
  });

  for (final text in [
    '51.4,-0.2,51.5',
    'a,b,c,d',
    '51.4,-0.2,51.5,Infinity',
  ]) {
    test('the command refuses --box $text', () async {
      final err = StringBuffer();

      final status = await streamSmokeCommand(
        ['--box', text],
        out: StringBuffer(),
        err: err,
      );

      expect(status, exitUsage);
      expect('$err', startsWith('--box: '));
    });
  }
}
