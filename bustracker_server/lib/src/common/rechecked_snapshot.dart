import 'dart:async';

import 'package:serverpod/serverpod.dart';
import 'package:serverpod_logger_plus/serverpod_logger_plus.dart';

/// An in-memory build of some tables, checked against them at most once
/// per [recheckEvery] and rebuilt only when they changed.
///
/// [read] does one check: given the last build (null before the first), it
/// returns that same build when the tables are unchanged, or a new one.
/// Callers that arrive while a check runs share it. If a check fails, the
/// last build is kept, the failure logged as [failureMessage], and the
/// tables are left alone until the next recheck; with no build yet, the
/// failure is thrown.
class RecheckedSnapshot<T extends Object> {
  RecheckedSnapshot({
    required Future<T> Function(Session session, T? previous) read,
    required this.recheckEvery,
    required DateTime Function() clock,
    required this.failureMessage,
  }) : _read = read,
       _clock = clock;

  /// How long a build is used before the tables are checked again.
  final Duration recheckEvery;

  /// What a failed check is logged as.
  final String failureMessage;

  final Future<T> Function(Session session, T? previous) _read;
  final DateTime Function() _clock;

  T? _value;
  DateTime? _checkedAt;
  Future<T>? _inFlight;
  int _generation = 0;

  /// The last build when it was checked within [recheckEvery] and not
  /// [invalidate]d since; null when [current] would check the tables.
  T? get fresh {
    final value = _value;
    final checkedAt = _checkedAt;
    if (value == null || checkedAt == null) return null;
    final age = _clock().difference(checkedAt);
    return !age.isNegative && age < recheckEvery ? value : null;
  }

  /// [fresh], or the result of checking the tables.
  Future<T> current(Session session) {
    final value = fresh;
    return value != null ? Future.value(value) : check(session);
  }

  /// Checks the tables now, or joins the check already running.
  Future<T> check(Session session) =>
      _inFlight ??= _check(session).whenComplete(() => _inFlight = null);

  /// Makes the next [current] check the tables, as after a refresh.
  void invalidate() {
    _generation++;
    _checkedAt = null;
  }

  Future<T> _check(Session session) async {
    final generation = _generation;
    final previous = _value;
    try {
      final value = await _read(session, previous);
      _value = value;
      _markChecked(generation);
      return value;
    } on Exception catch (e, stackTrace) {
      if (previous == null) rethrow;
      _markChecked(generation);
      await session.logger.warning(
        failureMessage,
        exception: e,
        stackTrace: stackTrace,
      );
      return previous;
    }
  }

  /// An invalidate during the check may have come after the tables were
  /// read, so then the next call checks again.
  void _markChecked(int generation) {
    _checkedAt = generation == _generation ? _clock() : null;
  }
}
