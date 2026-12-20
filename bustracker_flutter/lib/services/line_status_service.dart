import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/api_service.dart';
import 'package:bustracker_flutter/services/foreground_poller.dart';
import 'package:flutter/foundation.dart';

/// The disruptions on lines, from the server's line status endpoint: [watch]
/// a set of lines and read what is wrong on them.
///
/// A watched set is asked for at once, then again [pollInterval] after
/// each answer, while its handle is open and the app is in the foreground
/// ([ForegroundPoller]). Each handle asks for its own lines.
///
/// Nothing here throws, and a rider is never told of a failure: the
/// request goes through [ApiService.request] in the background, a failed
/// ask keeps what the handle last had (nothing, before an answer) and is
/// tried again at the next poll.
class LineStatusService {
  LineStatusService({ApiService? api}) : _api = api ?? locator<ApiService>();

  final ApiService _api;

  /// How long after each answer the next is asked for.
  static const pollInterval = Duration(minutes: 5);

  /// The most lines one ask names, the server's limit for one call.
  static const maxLines = 30;

  /// The disruptions on [lineIds], until [LineStatusWatch.close].
  LineStatusWatch watch(Iterable<String> lineIds) =>
      LineStatusWatch._(this, lineIds);

  /// The disruptions on [ids]. A null answer, the server holding nothing
  /// while TfL cannot be reached, is a failure: it throws.
  Future<List<LineDisruption>> _ask(List<String> ids) async {
    if (ids.isEmpty) return const [];
    return _api.request(() async {
      final answer = await _api.client.lineStatus.disruptions(ids);
      if (answer == null) throw const _NoAnswer();
      return answer.disruptions;
    }, tellRider: false);
  }
}

/// Why an ask failed with no answer to show.
class _NoAnswer implements Exception {
  const _NoAnswer();
}

/// The disruptions on a set of lines, kept current while open. Listeners
/// are told of every answer.
class LineStatusWatch extends ChangeNotifier {
  LineStatusWatch._(LineStatusService service, Iterable<String> lineIds)
    : _ids = _normalise(lineIds) {
    _poller = ForegroundPoller(
      ask: () => service._ask(_ids),
      interval: LineStatusService.pollInterval,
      onAnswer: _onAnswer,
    )..start();
  }

  late final ForegroundPoller<List<LineDisruption>> _poller;
  List<String> _ids;
  List<LineDisruption> _disruptions = const [];
  bool _closed = false;

  /// The lines asked about: the first [LineStatusService.maxLines] of those
  /// given, by network line id, in lower case and sorted.
  ///
  /// Other lines are asked about at once. The [disruptions] held stay until
  /// that answer, so a line added does not blank the others.
  Iterable<String> get lineIds => _ids;
  set lineIds(Iterable<String> value) {
    final ids = _normalise(value);
    if (_closed || listEquals(ids, _ids)) return;
    _ids = ids;
    _poller.refresh();
  }

  static List<String> _normalise(Iterable<String> lineIds) => {
    for (final id in lineIds)
      if (id.trim().toLowerCase() case final line when line.isNotEmpty) line,
  }.take(LineStatusService.maxLines).toList()..sort();

  /// What is wrong on the watched lines as last answered, in the server's
  /// order; empty before the first answer and when all is well. A failed
  /// ask, or the server having nothing to say, keeps what was held.
  List<LineDisruption> get disruptions => _disruptions;

  void _onAnswer(List<LineDisruption> answer) {
    _disruptions = [
      for (final disruption in answer)
        if (_ids.contains(disruption.lineId.toLowerCase())) disruption,
    ];
    notifyListeners();
  }

  /// Stops this handle's polling for good.
  void close() {
    if (_closed) return;
    _closed = true;
    _poller.close();
    dispose();
  }
}
