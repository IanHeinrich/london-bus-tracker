import 'dart:isolate';

/// The most points a shape may have for work on it to stay on the UI
/// isolate: a smaller one costs less than starting an isolate.
const isolateAbove = 400;

/// [work] on another isolate when [points] is over [isolateAbove], else
/// here, so a long route does not hold up the frames. Should the isolate
/// itself fail (it could not start, or the work or its answer could not
/// cross), the work runs here instead; an error thrown by the work is thrown
/// on as it is.
Future<T> runForPoints<T>(int points, T Function() work) async {
  if (points <= isolateAbove) return work();
  final _Outcome<T> outcome;
  try {
    outcome = await Isolate.run(() => _attempt(work));
  } on Object {
    return work();
  }
  switch (outcome) {
    case _Returned(:final value):
      return value;
    case _Threw(:final error, :final stack):
      Error.throwWithStackTrace(error, StackTrace.fromString(stack));
  }
}

/// [work]'s answer, or what it threw, as a value the isolate can return.
_Outcome<T> _attempt<T>(T Function() work) {
  try {
    return _Returned(work());
  } on Object catch (error, stack) {
    return _Threw(error, stack.toString());
  }
}

/// What work run on another isolate came to.
sealed class _Outcome<T> {
  const _Outcome();
}

class _Returned<T> extends _Outcome<T> {
  const _Returned(this.value);

  final T value;
}

class _Threw<T> extends _Outcome<T> {
  const _Threw(this.error, this.stack);

  final Object error;
  final String stack;
}
