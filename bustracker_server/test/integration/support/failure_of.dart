/// What [call] fails with, or null if it completes. A failure of any other
/// type than [E] fails the test.
Future<E?> failureOf<E extends Object>(Future<Object?> call) =>
    call.then<E?>((_) => null, onError: (Object e) => e as E);
