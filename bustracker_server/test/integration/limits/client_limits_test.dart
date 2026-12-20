import 'dart:async';

import 'package:bustracker_server/src/features/arrivals/arrivals_endpoint.dart';
import 'package:bustracker_server/src/features/limits/client_key.dart';
import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/live/live_pipeline.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/boxes.dart';
import '../support/failure_of.dart';
import '../support/fake_clock.dart';
import '../support/shared_state.dart';
import '../support/until.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  withServerpod('Given the per-client limits on the public endpoints', (
    sessionBuilder,
    endpoints,
  ) {
    late FakeClock clock;

    /// Where the next call comes from, as the proxy and the connection
    /// describe it. Test sessions carry no HTTP request, so this stands in
    /// for reading one; everything from the headers on is the real code.
    late ClientAddress from;

    setUp(() {
      clock = FakeClock(DateTime.utc(2026, 12, 12, 9));
      from = const ClientAddress(clientIp: '203.0.113.5');
      resetSharedState(
        clock: clock,
        // A stream's wait for its first subscription never times out here.
        delay: neverTimesOut,
        limits: ClientLimits(clock: clock.call, addressOf: (_) => from),
      );
    });

    /// One ordinary call, counted against [Limits.calls] only.
    Future<void> call() async {
      await endpoints.live.lineVehicles(sessionBuilder, '73');
    }

    final refused = throwsA(isA<RateLimitedException>());

    /// Spends the current client's whole burst of [Limits.calls].
    Future<void> spendCalls() async {
      for (var i = 0; i < Limits.calls.burst; i++) {
        await call();
      }
    }

    test('when a client spends its burst then its next call is refused with '
        'a retry-after, and it may call again once that has passed', () async {
      await spendCalls();

      final refusal = await failureOf<RateLimitedException>(call());

      // 300 a minute refills a call every 0.2 s.
      expect(refusal?.retryAfterSeconds, 1);
      clock.advance(Duration(seconds: refusal!.retryAfterSeconds));
      await expectLater(call(), completes);
    });

    test('when the clock steps back then allowances go on refilling from '
        'the new time', () async {
      await spendCalls();
      clock.advance(const Duration(seconds: -10));
      await expectLater(call(), refused);

      clock.advance(const Duration(seconds: 1));

      await expectLater(call(), completes);
    });

    test('when a client loads many route shapes then its searches and '
        'arrivals are not held up, and only a flood past its network '
        'allowance is refused', () async {
      Future<void> shape() => endpoints.network.routeShape(
        sessionBuilder,
        '73',
        RouteDirection.outbound,
      );
      // More than the general burst, as a first load of route shapes is.
      const loaded = 100;
      expect(loaded, greaterThan(Limits.calls.burst));
      for (var i = 0; i < loaded; i++) {
        await shape();
      }

      await expectLater(
        endpoints.search.search(sessionBuilder, 'x'),
        completes,
      );
      await expectLater(
        endpoints.arrivals.forBus(sessionBuilder, 'XX99ARR'),
        completes,
      );

      for (var i = loaded; i < Limits.networkData.burst; i++) {
        await shape();
      }
      await expectLater(shape(), refused);
      await expectLater(call(), completes);
    });

    test('when a client spends its searches then its camera stills are not '
        'held up', () async {
      Future<void> search() => endpoints.search.search(sessionBuilder, 'x');
      for (var i = 0; i < Limits.search.burst; i++) {
        await search();
      }
      await expectLater(search(), refused);

      // As the camera route charges a still, which has no session.
      expect(
        () => ClientLimits.shared.admitAddress(from, Limits.cameraImages),
        returnsNormally,
      );
    });

    test('when one client is over its limit then another is not', () async {
      await spendCalls();
      await expectLater(call(), refused);

      from = const ClientAddress(clientIp: '203.0.113.6');

      await expectLater(call(), completes);
    });

    final identities =
        <(String, ClientAddress, List<ClientAddress>, ClientAddress)>[
          (
            'calls come from one IPv6 /64 then they share a limit, and the '
                'next /64 has its own',
            const ClientAddress(clientIp: '2001:db8:1:2::1'),
            const [
              ClientAddress(clientIp: '2001:db8:1:2:ffff:ee:dd:9'),
              ClientAddress(clientIp: '2001:DB8:1:2::1'),
            ],
            const ClientAddress(clientIp: '2001:db8:1:3::1'),
          ),
          (
            'there is no X-Client-IP then the rightmost X-Forwarded-For entry '
                'is the client, so made-up entries to its left buy nothing',
            const ClientAddress(
              forwardedFor: 'made-up-1, 198.51.100.7',
              remote: '172.18.0.3',
            ),
            const [
              ClientAddress(
                forwardedFor: 'made-up-2, 198.51.100.7',
                remote: '172.18.0.3',
              ),
            ],
            const ClientAddress(
              forwardedFor: '198.51.100.7, 198.51.100.8',
              remote: '172.18.0.3',
            ),
          ),
          (
            'X-Client-IP is set then it names the client, whatever '
                'X-Forwarded-For and the connection say',
            const ClientAddress(
              clientIp: '198.51.100.20',
              forwardedFor: '198.51.100.7',
              remote: '172.18.0.3',
            ),
            const [
              ClientAddress(
                clientIp: '198.51.100.20',
                forwardedFor: '198.51.100.99',
                remote: '172.18.0.4',
              ),
            ],
            const ClientAddress(
              forwardedFor: '198.51.100.7',
              remote: '172.18.0.3',
            ),
          ),
          (
            'there is no proxy then the connection itself is the client',
            const ClientAddress(remote: '127.0.0.1'),
            const [ClientAddress(remote: '127.0.0.1')],
            const ClientAddress(remote: '127.0.0.2'),
          ),
        ];
    for (final (name, spender, sharing, other) in identities) {
      test('when $name', () async {
        from = spender;
        await spendCalls();

        for (final address in sharing) {
          from = address;
          await expectLater(call(), refused, reason: '${address.address}');
        }
        from = other;
        await expectLater(call(), completes);
      });
    }

    test('when searches come from many /64s of one IPv6 /56 then together '
        'they get twice one client\'s allowance, and the next /56 has its '
        'own', () async {
      Future<void> searchFrom(String address) {
        from = ClientAddress(clientIp: address);
        return endpoints.search.search(sessionBuilder, 'x');
      }

      for (var i = 0; i < Limits.search.burst * 2; i++) {
        final subnet = (0x200 + i).toRadixString(16);
        await searchFrom('2001:db8:1:$subnet::1');
      }

      await expectLater(searchFrom('2001:db8:1:2ff::1'), refused);
      await expectLater(searchFrom('2001:db8:1:300::1'), completes);
    });

    test('when a client spends its searches then searching is refused '
        'but its other calls are not', () async {
      for (var i = 0; i < Limits.search.burst; i++) {
        await endpoints.search.search(sessionBuilder, 'x');
      }

      await expectLater(endpoints.search.search(sessionBuilder, 'x'), refused);
      await expectLater(call(), completes);
    });

    test('when a client spends its stop batches then the next batch is '
        'refused until one has refilled', () async {
      for (var i = 0; i < Limits.atStops.burst; i++) {
        await endpoints.arrivals.nearbyArrivals(sessionBuilder, []);
      }

      final refusal = await failureOf<RateLimitedException>(
        endpoints.arrivals.nearbyArrivals(sessionBuilder, []),
      );

      // Six a minute refills one every 10 s.
      expect(refusal?.retryAfterSeconds, 10);
      await expectLater(call(), completes);
      clock.advance(const Duration(seconds: 10));
      await expectLater(
        endpoints.arrivals.nearbyArrivals(sessionBuilder, []),
        completes,
      );
    });

    test('when a stop batch names too many stops then it is refused without '
        'spending the client\'s batch allowance', () async {
      for (var i = 0; i < Limits.atStops.burst - 1; i++) {
        await endpoints.arrivals.nearbyArrivals(sessionBuilder, []);
      }

      await expectLater(
        endpoints.arrivals.nearbyArrivals(sessionBuilder, [
          for (var i = 0; i <= ArrivalsEndpoint.maxBatch; i++) 'STOP$i',
        ]),
        throwsA(isA<InvalidBoundsException>()),
      );
      await expectLater(
        endpoints.arrivals.nearbyArrivals(sessionBuilder, []),
        completes,
      );
    });

    test(
      'when the status endpoint is called then it is never limited',
      () async {
        for (var i = 0; i < Limits.calls.burst * 2; i++) {
          await endpoints.status.health(sessionBuilder);
        }

        await expectLater(call(), completes);
      },
    );

    group('live streams -', () {
      final open = <StreamIterator<LiveUpdate>>[];

      tearDown(() async {
        for (final s in open) {
          await s.cancel();
        }
        open.clear();
      });

      /// Opens a stream from the current client and sends it a
      /// subscription; returns its first message, or its error.
      Future<LiveUpdate> openStream() async {
        final subscriptions = StreamController<LiveSubscription>()
          ..add(
            LiveSubscription(
              minLat: angelBox.$1,
              minLon: angelBox.$2,
              maxLat: angelBox.$3,
              maxLon: angelBox.$4,
              zoom: 15,
            ),
          );
        final updates = StreamIterator(
          endpoints.live.subscribe(sessionBuilder, subscriptions.stream),
        );
        open.add(updates);
        if (!await updates.moveNext().timeout(const Duration(seconds: 10))) {
          fail('The live stream ended');
        }
        return updates.current;
      }

      test('when a client holds its streams then another is refused with a '
          'retry-after, another client may open one, and closing one frees '
          'a place', () async {
        for (var i = 0; i < Limits.streamsPerClient; i++) {
          expect((await openStream()).isSnapshot, isTrue);
        }

        final refusal = await failureOf<RateLimitedException>(openStream());

        expect(
          refusal?.retryAfterSeconds,
          Limits.streamRetryAfter.inSeconds,
        );
        expect(LivePipeline.shared.openStreams, Limits.streamsPerClient);

        from = const ClientAddress(clientIp: '203.0.113.6');
        expect((await openStream()).isSnapshot, isTrue);

        from = const ClientAddress(clientIp: '203.0.113.5');
        await open.first.cancel();
        await until(
          () => LivePipeline.shared.openStreams == Limits.streamsPerClient,
        );
        expect((await openStream()).isSnapshot, isTrue);
      });

      test('when streams come from one IPv6 /56 then its /64s share its '
          'places, and the next /56 has its own', () async {
        for (var i = 0; i < Limits.streamsPerIpv6Group; i++) {
          from = ClientAddress(
            clientIp: '2001:db8:1:2${i.isEven ? '00' : 'ff'}::$i',
          );
          expect((await openStream()).isSnapshot, isTrue);
        }

        from = const ClientAddress(clientIp: '2001:db8:1:2a0::1');
        await expectLater(openStream(), refused);

        from = const ClientAddress(clientIp: '2001:db8:1:300::1');
        expect((await openStream()).isSnapshot, isTrue);
      });

      test('when the process is at its stream cap then a stream is refused '
          'as too many, and takes none of the client\'s places', () async {
        LivePipeline.shared = LivePipeline(
          clock: clock.call,
          maxStreams: 1,
          delay: neverTimesOut,
        );
        from = const ClientAddress(clientIp: '203.0.113.6');
        expect((await openStream()).isSnapshot, isTrue);
        from = const ClientAddress(clientIp: '203.0.113.5');

        for (var i = 0; i < Limits.streamsPerClient + 1; i++) {
          await expectLater(
            openStream(),
            throwsA(isA<TooManyStreamsException>()),
          );
        }

        await open.first.cancel();
        await until(() => LivePipeline.shared.openStreams == 0);
        expect((await openStream()).isSnapshot, isTrue);
      });
    });
  });
}
