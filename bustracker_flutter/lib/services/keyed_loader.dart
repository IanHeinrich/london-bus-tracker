import 'package:bustracker_client/bustracker_client.dart'
    show RateLimitedException;
import 'package:bustracker_core/bustracker_core.dart' show MonotonicClock;

/// Loads one value per key for the run: concurrent asks share one load, a
/// loaded value (null included) is kept, and a key whose load failed is not
/// loaded again for [firstRetryDelay], doubling with each failure in a row
/// up to [maxRetryDelay].
///
/// A load turned away as busy ([RateLimitedException]) is neither kept nor
/// counted as a failure: it is tried again the next time it is asked for,
/// once `ApiService`'s hold-off is over.
class KeyedLoader<K, V> {
  KeyedLoader({
    required MonotonicClock clock,
    required this.firstRetryDelay,
    required this.maxRetryDelay,
  }) : _clock = clock;

  final Duration firstRetryDelay;
  final Duration maxRetryDelay;
  final MonotonicClock _clock;

  final _settled = <K, V?>{};
  final _loading = <K, Future<V?>>{};
  final _failures = <K, ({int count, DateTime retryAt})>{};

  /// [key]'s value if it has loaded this run.
  V? settled(K key) => _settled[key];

  /// Keeps [value] for [key] in place of what was loaded.
  void settle(K key, V? value) => _settled[key] = value;

  /// Whether asking for [key] now would not load it: it has loaded, is
  /// loading, or failed too recently.
  bool isKnown(K key) =>
      _settled.containsKey(key) || _loading.containsKey(key) || _waiting(key);

  /// How long until [key] may be loaded again after failing; null when it
  /// has not failed or may be loaded now.
  Duration? retryIn(K key) {
    final failure = _failures[key];
    if (failure == null) return null;
    final wait = failure.retryAt.difference(_clock.now());
    return wait > Duration.zero ? wait : null;
  }

  /// [key]'s value: as loaded, as loading, or from [load] now. Null at once
  /// while [key] waits after a failure, or when [mayStart] says not to
  /// start a load; nothing is recorded then, so the next ask tries again.
  /// Null too when [load] throws. Never throws.
  Future<V?> get(
    K key,
    Future<V?> Function() load, {
    bool Function()? mayStart,
  }) {
    if (_settled.containsKey(key)) return Future.value(_settled[key]);
    if (_waiting(key)) return Future.value();
    final loading = _loading[key];
    if (loading != null) return loading;
    if (mayStart != null && !mayStart()) return Future.value();
    return _loading[key] = _run(key, load).whenComplete(() {
      _loading.remove(key);
    });
  }

  Future<V?> _run(K key, Future<V?> Function() load) async {
    final V? value;
    try {
      value = await load();
    } on RateLimitedException {
      return null;
    } on Object {
      final count = (_failures[key]?.count ?? 0) + 1;
      var delay = firstRetryDelay * (1 << (count - 1).clamp(0, 10));
      if (delay > maxRetryDelay) delay = maxRetryDelay;
      _failures[key] = (count: count, retryAt: _clock.now().add(delay));
      return null;
    }
    _failures.remove(key);
    return _settled[key] = value;
  }

  bool _waiting(K key) {
    final failure = _failures[key];
    return failure != null && _clock.now().isBefore(failure.retryAt);
  }
}
