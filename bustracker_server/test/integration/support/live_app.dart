import 'dart:async';

import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import 'boxes.dart';

/// One app's end of a live stream.
class LiveApp {
  LiveApp(Stream<LiveUpdate> Function(Stream<LiveSubscription>) open) {
    _updates = StreamIterator(open(_subscriptions.stream));
  }

  final StreamController<LiveSubscription> _subscriptions = StreamController();
  late final StreamIterator<LiveUpdate> _updates;

  void subscribe(
    Box box, {
    double zoom = 15,
    String? lineId,
    List<String>? lineIds,
    String? focusedPlate,
  }) => _subscriptions.add(
    LiveSubscription(
      minLat: box.$1,
      minLon: box.$2,
      maxLat: box.$3,
      maxLon: box.$4,
      zoom: zoom,
      lineId: lineId,
      lineIds: lineIds,
      focusedPlate: focusedPlate,
    ),
  );

  /// The next update; fails if the stream ends first.
  Future<LiveUpdate> next() async {
    final more = await _updates.moveNext().timeout(const Duration(seconds: 10));
    if (!more) fail('The live stream ended');
    return _updates.current;
  }

  /// Whether an update comes within [wait].
  Future<bool> updatesWithin(Duration wait) async {
    try {
      return await _updates.moveNext().timeout(wait);
    } on TimeoutException {
      return false;
    }
  }

  /// Waits for the server to close the stream with no error.
  Future<void> expectEnded() async {
    final more = await _updates.moveNext().timeout(const Duration(seconds: 10));
    expect(more, isFalse, reason: 'The live stream is still open');
  }

  /// Closes the stream from the app's side.
  Future<void> close() => _updates.cancel();
}
