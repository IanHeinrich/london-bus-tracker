/// [time] in UTC as ISO-8601, the form every capture record and log line
/// uses.
String isoUtc(DateTime time) => time.toUtc().toIso8601String();

/// Seconds from [from] to [to], negative if [to] is earlier.
double secondsBetween(DateTime from, DateTime to) =>
    to.difference(from).inMicroseconds / Duration.microsecondsPerSecond;
