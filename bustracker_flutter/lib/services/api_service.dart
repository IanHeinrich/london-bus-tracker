import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart' show MonotonicClock;
import 'package:serverpod_flutter/serverpod_flutter.dart';

/// The app's single connection to bustracker_server.
///
/// Every service that talks to the server goes through the [client] this
/// owns, rather than constructing its own: one place to attach the
/// connectivity monitor. There are no accounts: every call is anonymous.
///
/// Nothing above this layer should know how the server URL is chosen. It
/// is `--dart-define=SERVER_URL` when given, else the local dev server:
/// `http://localhost:8180/`, or `http://10.0.2.2:8180/` on Android, which
/// is the host as seen from the emulator. There is no web-only config
/// asset.
///
/// Calls made through [request], each in its [CallGroup], honour the
/// server's per-client limits: a [RateLimitedException] holds off every
/// later [request] for the `retryAfterSeconds` it carries, at most
/// [maxHoldOff], failing them at once with the same exception rather than
/// asking, and fires [busy] once, so the app can say it is busy. The
/// hold-off runs on a monotonic clock, so setting the device's clock back
/// does not lengthen it.
class ApiService {
  ApiService({Client? client, MonotonicClock? clock})
    : client = client ?? _build(_serverUrl),
      _clock = clock ?? MonotonicClock();

  final Client client;

  /// The longest the server's answer can hold off every call.
  static const maxHoldOff = Duration(minutes: 2);

  /// The device's monotonic clock, for the hold-off.
  final MonotonicClock _clock;

  DateTime _now() => _clock.now();

  /// Until when, on [_clock], nothing in each group is asked of the server.
  final _busyUntil = <CallGroup, DateTime>{};

  /// The groups whose current hold-off the rider has been told about.
  final _told = <CallGroup>{};

  final _busy = StreamController<RateLimitedException>.broadcast(sync: true);

  /// Fires when a call the rider is waiting on ([request]'s `tellRider`)
  /// is turned away as busy, by the server or by a hold-off; once per
  /// group's hold-off, not again for the calls held off after it.
  Stream<RateLimitedException> get busy => _busy.stream;

  /// Runs [call] unless the server asked for [group] to be left alone for
  /// now, in which case it throws a [RateLimitedException] for the time
  /// left without asking. A [RateLimitedException] holds off only [group].
  /// A busy refusal fires [busy] when [tellRider], as for anything the
  /// rider opened; a background load passes false and stays quiet. Every
  /// other error passes through as it is.
  Future<T> request<T>(
    Future<T> Function() call, {
    CallGroup group = CallGroup.general,
    bool tellRider = true,
  }) async {
    final until = _busyUntil[group];
    if (until != null) {
      final left = until.difference(_now());
      if (left > Duration.zero) {
        final error = RateLimitedException(
          message: 'Busy',
          retryAfterSeconds: (left.inMilliseconds / 1000).ceil(),
        );
        if (tellRider) _tell(group, error);
        throw error;
      }
      _busyUntil.remove(group);
      _told.remove(group);
    }
    try {
      return await call();
    } on RateLimitedException catch (error) {
      _backOff(group, error);
      if (tellRider) _tell(group, error);
      rethrow;
    }
  }

  void _backOff(CallGroup group, RateLimitedException error) {
    final held = _busyUntil[group];
    final wasBusy = held != null && held.isAfter(_now());
    var wait = Duration(seconds: error.retryAfterSeconds);
    if (wait > maxHoldOff) wait = maxHoldOff;
    if (wait.isNegative) wait = Duration.zero;
    final until = _now().add(wait);
    if (!wasBusy) _told.remove(group);
    if (!wasBusy || until.isAfter(held)) _busyUntil[group] = until;
  }

  void _tell(CallGroup group, RateLimitedException error) {
    if (_told.add(group)) _busy.add(error);
  }

  /// Where the server is, by the order above.
  static String get _serverUrl {
    const fromEnvironment = String.fromEnvironment('SERVER_URL');
    if (fromEnvironment.isNotEmpty) return fromEnvironment;
    return 'http://$localhost:8180/';
  }

  static Client _build(String host) =>
      Client(host)..connectivityMonitor = FlutterConnectivityMonitor();
}

/// Calls held off together when the server says this app is over its
/// limit.
enum CallGroup {
  /// Everything else: arrivals, search, Nearby's stops, a line's buses.
  general,

  /// The static network data, under one server allowance: a stop's
  /// details, route shapes, a route's stops and the line list.
  network,
}
