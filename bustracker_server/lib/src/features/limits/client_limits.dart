import 'dart:collection';
import 'dart:math' as math;

import 'package:bustracker_server/src/common/clock.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'client_key.dart';
import 'limits.dart';
import 'load_test_limits.dart';
import 'token_bucket.dart';

/// Per-client limits on the public endpoints, in memory: one server
/// process, so no database round trip on every call.
///
/// A client is its [clientKey]. One with no key (no request to read, as in
/// a test session) is not limited. Each call takes a token from the
/// client's [Limits.calls] bucket and, for the costlier calls, from one of
/// its own as well. [Limits.search] and the two TfL limits are also taken
/// from the client's IPv6 /56 ([clientGroup]), which holds
/// [Limits.ipv6GroupClients] times as much. A client unseen for long enough
/// to have refilled every bucket is forgotten, since a fresh entry would be
/// the same; beyond [maxClients] the least recently seen goes regardless.
class ClientLimits {
  ClientLimits({
    DateTime Function()? clock,
    ClientAddress Function(Session session)? addressOf,
    this.maxClients = Limits.maxClients,
    this.streamsPerClient = Limits.streamsPerClient,
    this.streamsPerIpv6Group = Limits.streamsPerIpv6Group,
    this.factor = 1,
  }) : _clock = clock ?? utcNow,
       _addressOf = addressOf ?? clientAddressOf;

  /// The process's limits, relaxed only for a load test
  /// ([LoadTestLimits]). Tests replace it with one on a fake clock that says
  /// where each call comes from.
  static ClientLimits shared = ClientLimits(factor: LoadTestLimits.factor);

  final int maxClients;

  final int streamsPerClient;

  final int streamsPerIpv6Group;

  /// What every allowance and stream place is multiplied by: 1 but in a
  /// load test.
  final int factor;

  final DateTime Function() _clock;
  final ClientAddress Function(Session session) _addressOf;

  /// Least recently seen first.
  final LinkedHashMap<String, _Client> _clients = LinkedHashMap();

  /// Open streams per stream group ([clientGroup]); a group with none
  /// has no entry. Bounded by the process's stream cap, not by
  /// [maxClients], so forgetting a client never forgets its streams.
  final Map<String, int> _streams = {};

  /// Counts one call from [session]'s client against [Limits.calls] and,
  /// when given, [also].
  ///
  /// Throws [RateLimitedException] when either is spent; then neither is
  /// charged.
  void admit(Session session, [RateLimit? also]) =>
      _admit(session, [Limits.calls, ?also]);

  /// Counts one call for static network data from [session]'s client
  /// against [Limits.networkData] only, so a first load of many route
  /// shapes leaves [Limits.calls] for arrivals and search.
  ///
  /// Throws [RateLimitedException] when it is spent.
  void admitNetworkData(Session session) =>
      _admit(session, const [Limits.networkData]);

  /// Counts one arrivals request that is about to reach TfL against
  /// [session]'s client's [Limits.tflFetches]. Called only when the cache
  /// cannot answer, so a held answer costs nothing.
  ///
  /// Throws [RateLimitedException] when it is spent.
  void admitTflFetch(Session session) =>
      _admit(session, const [Limits.tflFetches]);

  /// Takes one Nearby-row stop that is about to reach TfL from
  /// [session]'s client's [Limits.tflBatchFetches]; false, taking nothing,
  /// when it is spent. Called only when the cache cannot answer.
  bool tryTflBatchFetch(Session session) {
    try {
      _admit(session, const [Limits.tflBatchFetches]);
      return true;
    } on RateLimitedException {
      return false;
    }
  }

  /// Counts one request from [address] against [limit] only: for the
  /// traffic-camera routes, which answer plain HTTP requests with no
  /// [Session] ([Limits.cameraImages], [Limits.cameraClips]).
  ///
  /// Throws [RateLimitedException] when it is spent.
  void admitAddress(ClientAddress address, RateLimit limit) =>
      _admitKey(clientKey(address), [limit]);

  void _admit(Session session, List<RateLimit> limits) {
    final address = _addressOf(session);
    _admitKey(clientKey(address), limits, group: clientGroup(address));
  }

  /// Takes a token of each of [limits] from client [key] and, for those an
  /// IPv6 /56 shares, from [group] too; none of them when any is spent.
  void _admitKey(
    String? key,
    List<RateLimit> limits, {
    ({String key, bool ipv6})? group,
  }) {
    if (key == null) return;
    final now = _clock();
    final client = _seen(key, now);
    final buckets = [for (final l in limits) client.bucket(l, factor, now)];
    if (group != null && group.ipv6) {
      final shared = limits.where(_sharedByIpv6Group.contains).toList();
      if (shared.isNotEmpty) {
        final groupFactor = factor * Limits.ipv6GroupClients;
        final entry = _seen(group.key, now);
        buckets.addAll([
          for (final l in shared) entry.bucket(l, groupFactor, now),
        ]);
      }
    }
    if (buckets.every((b) => b.canTake(now))) {
      for (final b in buckets) {
        b.take();
      }
      return;
    }
    final wait = buckets
        .map((b) => b.waitFor(now))
        .reduce((a, b) => a > b ? a : b);
    throw _refusal(wait);
  }

  /// Takes one of the places of [session]'s client's stream group
  /// ([streamsPerClient] for an IPv4 address, [streamsPerIpv6Group] for an
  /// IPv6 /56) and returns what gives it back; call that exactly once,
  /// when the stream closes.
  ///
  /// Throws [RateLimitedException] when the group holds every place.
  void Function() openStream(Session session) {
    final group = clientGroup(_addressOf(session));
    if (group == null) return () {};
    final key = group.key;
    final places =
        (group.ipv6 ? streamsPerIpv6Group : streamsPerClient) * factor;
    final open = _streams[key] ?? 0;
    if (open >= places) throw _refusal(Limits.streamRetryAfter);
    _streams[key] = open + 1;
    var released = false;
    return () {
      if (released) return;
      released = true;
      final left = (_streams[key] ?? 1) - 1;
      if (left <= 0) {
        _streams.remove(key);
      } else {
        _streams[key] = left;
      }
    };
  }

  /// [key]'s entry, now the most recently seen, after forgetting clients
  /// idle long enough to be full again and any beyond [maxClients].
  _Client _seen(String key, DateTime now) {
    final client = _clients.remove(key) ?? _Client();
    client.lastSeen = now;
    while (_clients.isNotEmpty) {
      final oldest = _clients.values.first;
      final idle = now.difference(oldest.lastSeen);
      if (idle < _refillTime && _clients.length < maxClients) break;
      _clients.remove(_clients.keys.first);
    }
    _clients[key] = client;
    return client;
  }
}

/// The limits an IPv6 /56 shares, on top of each of its /64s' own: the calls
/// that cost TfL requests or a pass over every stop.
const Set<RateLimit> _sharedByIpv6Group = {
  Limits.search,
  Limits.tflFetches,
  Limits.tflBatchFetches,
};

/// How long the slowest bucket takes to fill from empty: a client idle this
/// long is no different from one never seen.
final Duration _refillTime = [
  Limits.calls,
  Limits.search,
  Limits.atStops,
  Limits.tflFetches,
  Limits.networkData,
  Limits.tflBatchFetches,
  Limits.cameraImages,
  Limits.cameraClips,
].map((l) => l.refillTime).reduce((a, b) => a > b ? a : b);

class _Client {
  late DateTime lastSeen;

  final Map<RateLimit, TokenBucket> _buckets = {};

  TokenBucket bucket(RateLimit limit, int factor, DateTime now) =>
      _buckets.putIfAbsent(
        limit,
        () => TokenBucket(
          capacity: limit.burst * factor,
          perMinute: limit.perMinute * factor,
          now: now,
        ),
      );
}

RateLimitedException _refusal(Duration wait) {
  final seconds = math.max(1, (wait.inMilliseconds / 1000).ceil());
  return RateLimitedException(
    message: 'Busy, try again in a moment.',
    retryAfterSeconds: seconds,
  );
}
