import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/services/network_service.dart';
import 'package:flutter/foundation.dart';

/// What a stop's hover card shows beyond what the map holds: its next
/// arrivals and the names of its lines; each null until known.
@immutable
class StopPeek {
  const StopPeek({required this.naptanId, this.times, this.lines});

  final String naptanId;
  final StopTimes? times;
  final List<String>? lines;
}

/// The next arrivals and lines of the stop whose hover card is up, fetched
/// only once the pointer has rested on it for [rest], so a pointer passing
/// over stops asks for nothing.
///
/// The arrivals come from [ArrivalsService.watchStop], the stop sheet's
/// call, watched only until it answers (an open sheet's answer serves at
/// once, with no request), and are kept per stop for [keep]. The lines come
/// from the stop's detail, kept for the run. At most one request is on its
/// way at a time: arrivals first, then lines, each tried once per hover.
/// A wait for arrivals ends, its feed closed, when the card moves to
/// another stop or goes, after [answerTimeout], or on [dispose].
class StopPeeks {
  StopPeeks({
    required ArrivalsService arrivals,
    required NetworkService network,
  }) : _arrivals = arrivals,
       _network = network;

  final ArrivalsService _arrivals;
  final NetworkService _network;

  /// How long the pointer rests on a stop before anything is asked for.
  static const rest = Duration(milliseconds: 400);

  /// How long a stop's arrivals are shown again without asking.
  static const keep = Duration(seconds: 30);

  /// How long an answer is waited for, as a feed in the background never
  /// answers.
  static const answerTimeout = Duration(seconds: 10);

  /// The most stops whose answers are kept.
  static const maxKept = 50;

  final _peek = ValueNotifier<StopPeek?>(null);
  final _answers = <String, StopTimes>{};
  final _lines = <String, List<String>>{};

  /// What has been asked for in this hover, so a failure is not asked for
  /// again until the next.
  final _tried = <String>{};

  String? _wanted;
  bool _rested = false;
  Timer? _rest;
  bool _asking = false;
  bool _disposed = false;

  /// The arrivals waited for: their feed, the wait and its time limit.
  ArrivalsFeed<StopArrivals>? _feed;
  Completer<void>? _waiting;
  Timer? _timeout;

  /// What is known of the stop whose card is up, or null for none.
  ValueListenable<StopPeek?> get peek => _peek;

  /// Ticks once a second, for counting the arrivals down.
  Listenable get ticks => _arrivals.seconds;

  /// The stop whose card is up is now [naptanId], or none.
  void want(String? naptanId) {
    if (_disposed || naptanId == _wanted) return;
    _wanted = naptanId;
    _stopWaiting();
    _rest?.cancel();
    _rest = null;
    _rested = false;
    _tried.clear();
    _publish();
    if (naptanId == null) return;
    if (_fresh(naptanId) != null && _lines.containsKey(naptanId)) return;
    _rest = Timer(rest, () {
      _rest = null;
      _rested = true;
      unawaited(_next());
    });
  }

  void _publish() {
    final id = _wanted;
    if (id == null) {
      _peek.value = null;
      return;
    }
    // Asked for in this hover, the answer shows however old the feed's was.
    _peek.value = StopPeek(
      naptanId: id,
      times: _tried.contains('arrivals') ? _answers[id] : _fresh(id),
      lines: _lines[id],
    );
  }

  StopTimes? _fresh(String naptanId) {
    final answer = _answers[naptanId];
    if (answer == null || answer.answeredAt.sinceArrival >= keep) return null;
    return answer;
  }

  /// Asks for the next thing the stop the pointer rests on lacks, unless a
  /// request is already on its way, which asks again when it is done.
  Future<void> _next() async {
    final id = _wanted;
    if (_disposed || _asking || id == null || !_rested) return;
    final Future<void> Function(String) ask;
    if (_fresh(id) == null && _tried.add('arrivals')) {
      ask = _askArrivals;
    } else if (!_lines.containsKey(id) && _tried.add('lines')) {
      ask = _askLines;
    } else {
      return;
    }
    _asking = true;
    try {
      await ask(id);
    } finally {
      _asking = false;
    }
    if (_disposed) return;
    if (id == _wanted) _publish();
    unawaited(_next());
  }

  Future<void> _askArrivals(String naptanId) async {
    final feed = _feed = _arrivals.watchStop(naptanId);
    if (feed.value == null) {
      final waiting = _waiting = Completer<void>();
      _timeout = Timer(answerTimeout, _stopWaiting);
      feed.addListener(_onAnswer);
      await waiting.future;
    }
    final value = feed.value;
    final answeredAt = feed.answeredAt;
    _closeFeed(feed);
    if (value == null || answeredAt == null) return;
    if (!_answers.containsKey(naptanId) && _answers.length >= maxKept) {
      _answers.remove(_answers.keys.first);
    }
    _answers[naptanId] = (arrivals: value, answeredAt: answeredAt);
  }

  void _onAnswer() {
    final waiting = _waiting;
    if (waiting != null && !waiting.isCompleted) waiting.complete();
  }

  /// Ends any wait for arrivals at once: its time limit, and its feed.
  void _stopWaiting() {
    _timeout?.cancel();
    _timeout = null;
    final feed = _feed;
    if (feed != null) _closeFeed(feed);
    _onAnswer();
  }

  /// Closes [feed], once, if it is the one waited for.
  void _closeFeed(ArrivalsFeed<StopArrivals> feed) {
    if (!identical(feed, _feed)) return;
    _feed = null;
    _timeout?.cancel();
    _timeout = null;
    feed
      ..removeListener(_onAnswer)
      ..close();
  }

  Future<void> _askLines(String naptanId) async {
    final StopDetail? detail;
    try {
      detail = await _network.stop(naptanId);
    } on Object {
      return;
    }
    final seen = <String>{};
    if (!_lines.containsKey(naptanId) &&
        _lines.length >= NetworkService.maxCached) {
      _lines.remove(_lines.keys.first);
    }
    _lines[naptanId] = [
      for (final line in detail?.lines ?? const <StopLine>[])
        if (seen.add(line.name)) line.name,
    ];
  }

  void dispose() {
    _disposed = true;
    _rest?.cancel();
    _stopWaiting();
    _peek.dispose();
  }
}
