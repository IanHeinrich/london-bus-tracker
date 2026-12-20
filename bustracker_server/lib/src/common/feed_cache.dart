import 'dart:collection';

import 'package:bustracker_server/src/common/clock.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:serverpod/serverpod.dart';
import 'package:serverpod_logger_plus/serverpod_logger_plus.dart';

/// One answer from a feed and when it was fetched.
class Fetched<T> {
  const Fetched(this.fetchedAt, this.value);

  /// The cache clock's time the answer arrived.
  final DateTime fetchedAt;

  final T value;
}

/// Answers from a feed by key, fetched only when asked for and shared by
/// every caller for [ttl].
///
/// Concurrent callers for the same key share one request. A failed fetch is
/// remembered for [failureMemory], so a feed outage costs one request per
/// key per [failureMemory] rather than one per caller; meanwhile, and on
/// the failure itself, an answer up to [maxStaleAge] old is served instead.
/// At most [maxEntries] answers are kept, the least recently used dropped
/// first.
///
/// With a [TflBudget], each fetch first takes its share for the caller's
/// [TflDemand]; when the budget refuses, the answer is as for a failed
/// fetch and nothing is queued. The budget is not asked again for that key
/// for [refusalMemory].
///
/// In memory only.
class FeedCache<T> {
  FeedCache({
    required this.failureMessage,
    required this.ttl,
    required this.failureMemory,
    required this.maxStaleAge,
    required this.maxEntries,
    this.refusalMemory = Duration.zero,
    required DateTime Function() clock,
    TflBudget? budget,
  }) : _clock = clock,
       _budget = budget;

  /// What a failed fetch is logged as.
  final String failureMessage;

  /// How long an answer is served before the next caller fetches again.
  final Duration ttl;

  /// How long after a failed fetch no new fetch is tried for that key.
  final Duration failureMemory;

  /// The oldest answer served when a fetch fails or is held back.
  final Duration maxStaleAge;

  /// The most answers kept.
  final int maxEntries;

  /// How long after the budget refused a fetch it is not asked again for
  /// that key. Zero, the default, asks it on every call.
  final Duration refusalMemory;

  final DateTime Function() _clock;
  final TflBudget? _budget;

  /// Least recently used first.
  final LinkedHashMap<String, Fetched<T>> _entries = LinkedHashMap();

  /// Until when no fetch is tried for a key, after a failure or a refusal.
  final Map<String, DateTime> _heldBackUntil = {};
  final Map<String, Future<Fetched<T>?>> _inFlight = {};

  /// The answers held that are under [maxStaleAge] old, by key.
  Iterable<(String, Fetched<T>)> get held {
    final now = _clock();
    return [
      for (final MapEntry(:key, :value) in _entries.entries)
        if (ageOf(value.fetchedAt, now) < maxStaleAge) (key, value),
    ];
  }

  /// The answer for [key], from [fetch] if need be as [demand]; null when
  /// it cannot be fetched and none under [maxStaleAge] old is held.
  ///
  /// A held answer younger than [freshFor] (default [ttl]) is served
  /// without asking. [mayFetch] runs only when this call is about to fetch:
  /// false answers from what is held instead (as when the budget refuses,
  /// and without spending it), and a throw refuses the call with what it
  /// throws.
  Future<Fetched<T>?> get(
    Session session,
    String key,
    Future<T> Function() fetch, {
    required TflDemand demand,
    Duration? freshFor,
    bool Function()? mayFetch,
  }) {
    final now = _clock();
    final entry = _entries[key];
    if (entry != null && ageOf(entry.fetchedAt, now) < (freshFor ?? ttl)) {
      _remember(key, entry);
      return Future.value(entry);
    }
    final inFlight = _inFlight[key];
    if (inFlight != null) return inFlight;
    if (_heldBackUntil[key]?.isAfter(now) ?? false) {
      return Future.value(_fallback(key, now));
    }
    if (mayFetch != null) {
      final bool allowed;
      try {
        allowed = mayFetch();
      } catch (e, stackTrace) {
        // Any Object: whatever the caller refuses with reaches it as is.
        return Future.error(e, stackTrace);
      }
      if (!allowed) return Future.value(_fallback(key, now));
    }
    final budget = _budget;
    if (budget != null && !budget.tryTake(demand)) {
      _holdBack(key, now, refusalMemory);
      return Future.value(_fallback(key, now));
    }
    // A block body: remove() returns this very future, which whenComplete
    // would otherwise wait for.
    return _inFlight[key] = _fetch(session, key, fetch).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  Future<Fetched<T>?> _fetch(
    Session session,
    String key,
    Future<T> Function() fetch,
  ) async {
    final T value;
    try {
      value = await fetch();
    } on Exception catch (e) {
      // TflRequestException carries a redacted URL; nothing else here
      // quotes the request.
      final now = _clock();
      _holdBack(key, now, failureMemory);
      await session.logger.warning(
        failureMessage,
        exception: e,
        payload: {'key': key},
      );
      return _fallback(key, now);
    }
    final entry = Fetched(_clock(), value);
    _heldBackUntil.remove(key);
    _remember(key, entry);
    return entry;
  }

  /// Tries no fetch for [key] until [wait] after [now].
  void _holdBack(String key, DateTime now, Duration wait) {
    _heldBackUntil.removeWhere((_, until) => !until.isAfter(now));
    if (wait > Duration.zero) _heldBackUntil[key] = now.add(wait);
  }

  /// The held answer for [key] if it is under [maxStaleAge] old.
  Fetched<T>? _fallback(String key, DateTime now) {
    final entry = _entries[key];
    return entry != null && ageOf(entry.fetchedAt, now) < maxStaleAge
        ? entry
        : null;
  }

  /// Stores [entry] as the most recently used, dropping the least recently
  /// used beyond [maxEntries].
  void _remember(String key, Fetched<T> entry) {
    _entries.remove(key);
    _entries[key] = entry;
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }
}
