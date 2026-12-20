import 'dart:math' as math;

/// A token bucket: holds up to [capacity] tokens, starts full and refills
/// continuously at [perMinute] a minute. Each admitted call takes one.
class TokenBucket {
  TokenBucket({
    required this.capacity,
    required this.perMinute,
    required DateTime now,
  }) : _tokens = capacity.toDouble(),
       _at = now;

  final int capacity;

  final double perMinute;

  double _tokens;
  DateTime _at;

  /// The tokens held at [now].
  double tokensAt(DateTime now) {
    _refill(now);
    return _tokens;
  }

  /// Whether a token can be taken at [now] leaving at least [keep].
  bool canTake(DateTime now, {double keep = 0}) =>
      tokensAt(now) - 1 >= keep - _slack;

  /// Takes a token. Call only after [canTake] said yes at the same time.
  void take() => _tokens -= 1;

  /// Takes a token at [now] if one can be taken leaving at least [keep].
  bool tryTake(DateTime now, {double keep = 0}) {
    if (!canTake(now, keep: keep)) return false;
    take();
    return true;
  }

  /// How long from [now] until a token can be taken leaving [keep]; zero
  /// when one can be taken now.
  Duration waitFor(DateTime now, {double keep = 0}) {
    final missing = keep + 1 - tokensAt(now);
    if (missing <= _slack) return Duration.zero;
    if (perMinute <= 0) return const Duration(days: 1);
    return Duration(
      microseconds: (missing / perMinute * Duration.microsecondsPerMinute)
          .ceil(),
    );
  }

  void _refill(DateTime now) {
    final elapsed = now.difference(_at);
    if (elapsed.isNegative) {
      // A clock that stepped back adds nothing, and refilling goes on from
      // the new time rather than waiting for the clock to catch up.
      _at = now;
      return;
    }
    _tokens = math.min(
      capacity.toDouble(),
      _tokens +
          elapsed.inMicroseconds / Duration.microsecondsPerMinute * perMinute,
    );
    _at = now;
  }
}

/// Rounding in the refill arithmetic, so a wait of exactly the advertised
/// retry-after is always enough.
const double _slack = 1e-9;
