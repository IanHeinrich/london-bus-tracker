/// The wall clock in UTC: the default for everything that takes a clock.
DateTime utcNow() => DateTime.now().toUtc();

/// How long before [now] was [then]; a clock that stepped back counts as no
/// time.
Duration ageOf(DateTime then, DateTime now) {
  final age = now.difference(then);
  return age.isNegative ? Duration.zero : age;
}
