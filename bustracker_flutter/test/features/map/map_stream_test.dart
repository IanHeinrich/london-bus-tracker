import 'package:bustracker_client/bustracker_client.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/lifecycle.dart';
import '../../helpers/live_route.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
  });

  Future<void> start(WidgetTester tester, {FakeRandom? random}) =>
      pumpApp(tester, client: client, clock: clock, random: random);

  testWidgets('a dropped stream shows Reconnecting… until a new stream, '
      'opened after a backoff, sends its snapshot', (tester) async {
    await start(tester);
    final first = client.live.latest;
    final now = clock.now;
    first.send(
      snapshot(now, [offRoute('LX1', const LatLng(51.5100, -0.1300), now)]),
    );
    await advance(tester, clock, const Duration(seconds: 1));
    expect(find.text('Reconnecting…'), findsNothing);

    first.fail(const WebSocketClosedException());
    await tester.pump(Duration.zero);
    expect(find.text('Reconnecting…'), findsOneWidget);
    expect(first.subscriptionsClosed, isTrue);
    // The buses as last seen stay on the map, not as live.
    expect(busLayer(tester).debugDrawnCount, 1);

    await tester.pump(const Duration(milliseconds: 900));
    expect(client.live.streams, hasLength(1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(client.live.streams, hasLength(2));
    final second = client.live.latest;
    expect(second.subscriptions, hasLength(1));
    expect(
      second.subscriptions.single.toJson(),
      first.subscriptions.single.toJson(),
    );
    expect(find.text('Reconnecting…'), findsOneWidget);

    // A second failure waits twice as long.
    second.fail(const WebSocketClosedException());
    await tester.pump(const Duration(milliseconds: 1900));
    expect(client.live.streams, hasLength(2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(client.live.streams, hasLength(3));

    final third = client.live.latest;
    third.send(snapshot(clock.now, const []));
    await tester.pump(Duration.zero);
    expect(find.text('Reconnecting…'), findsNothing);
    expect(busLayer(tester).debugDrawnCount, 0);

    // A snapshot alone does not prove the server is back: the next wait
    // still doubles.
    third.fail(const WebSocketClosedException());
    await tester.pump(const Duration(milliseconds: 3900));
    expect(client.live.streams, hasLength(3));
    await tester.pump(const Duration(milliseconds: 100));
    expect(client.live.streams, hasLength(4));

    // A delta after the snapshot does, and the wait starts again at 1 s.
    final fourth = client.live.latest;
    fourth.send(snapshot(clock.now, const []));
    fourth.send(delta(clock.now));
    await tester.pump(Duration.zero);
    fourth.fail(const WebSocketClosedException());
    await tester.pump(const Duration(milliseconds: 900));
    expect(client.live.streams, hasLength(4));
    await tester.pump(const Duration(milliseconds: 100));
    expect(client.live.streams, hasLength(5));
  });

  for (final (name, random, quiet, then) in [
    ('a retry comes no sooner than a quarter early', 0.0, 740, 20),
    ('a retry comes no later than a quarter late', 0.999, 1240, 20),
  ]) {
    testWidgets(name, (tester) async {
      await start(tester, random: FakeRandom(random));
      client.live.latest.fail(const WebSocketClosedException());
      await tester.pump(Duration(milliseconds: quiet));
      expect(client.live.streams, hasLength(1));
      await tester.pump(Duration(milliseconds: then));
      expect(client.live.streams, hasLength(2));
    });
  }

  testWidgets('a refused subscription is not retried and shows no banner, '
      'until the map asks for another', (tester) async {
    await start(tester);
    client.live.latest.fail(InvalidBoundsException(message: 'refused'));
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('Reconnecting…'), findsNothing);
    expect(client.live.streams, hasLength(1));

    mapController(tester).move(const LatLng(51.5150, -0.1000), 14);
    await tester.pump(const Duration(milliseconds: 300));
    expect(client.live.streams, hasLength(2));
    expect(client.live.latest.subscriptions.single.zoom, 14);
  });

  testWidgets('a server at its stream cap is retried later', (tester) async {
    await start(tester);
    client.live.latest.fail(TooManyStreamsException(message: 'busy'));
    await tester.pump(const Duration(seconds: 10));
    expect(client.live.streams, hasLength(1));
    expect(find.text('Reconnecting…'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    expect(client.live.streams, hasLength(2));
  });

  testWidgets('going to the background ends the stream, and coming back '
      'opens a new one', (tester) async {
    await moveLifecycle(tester, AppLifecycleState.resumed);
    await start(tester);
    final first = client.live.latest;
    first.send(snapshot(clock.now, const []));
    await tester.pump();

    await moveLifecycle(tester, AppLifecycleState.paused);
    expect(first.cancelled, isTrue);
    expect(first.subscriptionsClosed, isTrue);
    expect(client.closedStreamingConnections, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(client.live.streams, hasLength(1));

    await moveLifecycle(tester, AppLifecycleState.resumed);
    expect(client.live.streams, hasLength(2));
    expect(client.live.latest.subscriptions, hasLength(1));
    expect(find.text('Reconnecting…'), findsNothing);
  });

  testWidgets('a device clock found fast on coming back does not run the '
      'buses ahead', (tester) async {
    client.network.addRoute('73', liveRoute);
    await moveLifecycle(tester, AppLifecycleState.resumed);
    await start(tester);
    final t0 = clock.now;
    client.live.latest.send(snapshot(t0, [onRoute('LX3', 100, t0, v: 10)]));
    await advance(tester, clock, const Duration(seconds: 3));
    expectDrawnAt(tester, 'LX3', alongRoute(130));

    await moveLifecycle(tester, AppLifecycleState.paused);
    clock.deviceOffset = const Duration(minutes: 2);
    await advance(tester, clock, const Duration(seconds: 1));
    final before = busLayer(tester).debugPositionOf('LX3');
    await moveLifecycle(tester, AppLifecycleState.resumed);
    // No message yet: the bus holds where it was.
    await advance(tester, clock, const Duration(seconds: 1));
    expect(busLayer(tester).debugPositionOf('LX3'), before);

    // True time is t0 + 5 s, and the bus has reached 150 m.
    final t5 = clock.now;
    client.live.latest.send(
      delta(t5, vehicles: [onRoute('LX3', 150, t5, v: 10)]),
    );
    await advance(tester, clock, const Duration(seconds: 3));
    expectDrawnAt(tester, 'LX3', alongRoute(180));
  });

  testWidgets('a phone that gives focus back while the page is still '
      'hidden opens no stream until the page is shown, and then the buses '
      'move again', (tester) async {
    client.network.addRoute('73', liveRoute);
    await moveLifecycle(tester, AppLifecycleState.resumed);
    await start(tester);
    final first = client.live.latest;
    final t0 = clock.now;
    first.send(snapshot(t0, [onRoute('LX3', 100, t0, v: 10)]));
    await advance(tester, clock, const Duration(seconds: 1));

    await setPageVisible(tester, visible: false);
    await moveLifecycle(tester, AppLifecycleState.hidden);
    expect(first.cancelled, isTrue);
    clock.sleep(const Duration(minutes: 5));
    // Focus comes back before the page is visible.
    await moveLifecycle(tester, AppLifecycleState.inactive);
    await moveLifecycle(tester, AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(client.live.streams, hasLength(1));

    await setPageVisible(tester, visible: true);
    expect(client.live.streams, hasLength(2));
    final now = clock.now;
    client.live.latest.send(
      snapshot(now, [onRoute('LX3', 400, now, v: 10)]),
    );
    await advance(tester, clock, const Duration(seconds: 3));
    expectDrawnAt(tester, 'LX3', alongRoute(430));
    final before = busLayer(tester).debugPositionOf('LX3')!;

    await advance(tester, clock, const Duration(seconds: 2));
    expectDrawnAt(tester, 'LX3', alongRoute(450));
    expect(busLayer(tester).debugPositionOf('LX3')!.dy, lessThan(before.dy));
  });

  testWidgets('a stream silent for 90 s is dropped and replaced, and the '
      'buses move again after its snapshot', (tester) async {
    client.network.addRoute('73', liveRoute);
    await start(tester);
    final first = client.live.latest;
    final t0 = clock.now;
    first.send(snapshot(t0, [onRoute('LX3', 100, t0, v: 10)]));
    await advance(tester, clock, const Duration(seconds: 89));
    expect(first.cancelled, isFalse);
    expect(client.live.streams, hasLength(1));

    await advance(tester, clock, const Duration(seconds: 1));
    expect(first.cancelled, isTrue);
    expect(find.text('Reconnecting…'), findsOneWidget);
    // Retried after the first backoff, as a dropped stream is.
    await advance(tester, clock, const Duration(seconds: 1));
    expect(client.live.streams, hasLength(2));

    final now = clock.now;
    client.live.latest.send(
      snapshot(now, [onRoute('LX3', 460, now, v: 10)]),
    );
    await advance(tester, clock, const Duration(seconds: 3));
    expect(find.text('Reconnecting…'), findsNothing);
    expectDrawnAt(tester, 'LX3', alongRoute(490));
    final before = busLayer(tester).debugPositionOf('LX3')!;

    await advance(tester, clock, const Duration(seconds: 2));
    expectDrawnAt(tester, 'LX3', alongRoute(510));
    expect(busLayer(tester).debugPositionOf('LX3')!.dy, lessThan(before.dy));
  });
}
