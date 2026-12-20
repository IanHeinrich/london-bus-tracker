import 'dart:async';
import 'dart:io';

/// Linux's `USER_HZ`, the unit of `/proc/<pid>/stat`'s CPU times: 100 on
/// every mainstream kernel.
const _clockTicksPerSecond = 100;

/// One reading of a process: resident memory and CPU time so far.
typedef ProcessReading = ({int rssBytes, double cpuSeconds});

/// What a process used over one step of the load test.
class ProcessUse {
  const ProcessUse({
    required this.rssEndBytes,
    required this.rssMaxBytes,
    required this.cpuSeconds,
    required this.wall,
  });

  /// Resident memory at the end of the step.
  final int rssEndBytes;

  /// The most resident memory seen in the step.
  final int rssMaxBytes;

  /// CPU time the process spent in the step.
  final double cpuSeconds;

  /// How long the step ran.
  final Duration wall;

  /// CPU use as a share of one core, in per cent.
  double get cpuPercent => wall.inMilliseconds == 0
      ? 0
      : cpuSeconds * Duration.millisecondsPerSecond * 100 / wall.inMilliseconds;
}

/// Reads [pid]'s memory and CPU from the OS: `Get-Process` on Windows,
/// `/proc` elsewhere. Null when the process cannot be read.
Future<ProcessReading?> readProcess(int pid) async {
  try {
    if (Platform.isWindows) {
      final result = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        r'$p = Get-Process -Id '
            '$pid'
            r'; "$($p.WorkingSet64) $($p.TotalProcessorTime.TotalSeconds)"',
      ]);
      final parts = '${result.stdout}'.trim().split(' ');
      if (result.exitCode != 0 || parts.length != 2) return null;
      final rss = int.tryParse(parts[0]);
      final cpu = double.tryParse(parts[1]);
      if (rss == null || cpu == null) return null;
      return (rssBytes: rss, cpuSeconds: cpu);
    }
    final status = await File('/proc/$pid/status').readAsLines();
    final rssKb = status
        .firstWhere((l) => l.startsWith('VmRSS:'))
        .split(RegExp(r'\s+'))[1];
    // Fields are counted from after the command name: it is in brackets
    // and may itself hold spaces and brackets.
    final stat = await File('/proc/$pid/stat').readAsString();
    final fields = stat.substring(stat.lastIndexOf(')') + 2).split(' ');
    // utime and stime, fields 14 and 15 of the whole line.
    final ticks = int.parse(fields[11]) + int.parse(fields[12]);
    return (
      rssBytes: int.parse(rssKb) * 1024,
      cpuSeconds: ticks / _clockTicksPerSecond,
    );
  } on Object {
    return null;
  }
}

/// Samples a process every [every] between [start] and [stop].
class ProcessSampler {
  ProcessSampler(
    this.pid, {
    this.every = const Duration(seconds: 5),
    Future<ProcessReading?> Function(int pid)? read,
  }) : _read = read ?? readProcess;

  final int pid;

  /// How often it is read.
  final Duration every;

  final Future<ProcessReading?> Function(int pid) _read;
  Timer? _timer;
  ProcessReading? _first;
  ProcessReading? _last;
  int _rssMax = 0;
  final Stopwatch _wall = Stopwatch();

  /// Starts a step's sampling.
  Future<void> start() async {
    _timer?.cancel();
    _first = _last = await _read(pid);
    _rssMax = _first?.rssBytes ?? 0;
    _wall
      ..reset()
      ..start();
    _timer = Timer.periodic(every, (_) => unawaited(_sample()));
  }

  Future<void> _sample() async {
    final reading = await _read(pid);
    if (reading == null) return;
    _last = reading;
    if (reading.rssBytes > _rssMax) _rssMax = reading.rssBytes;
  }

  /// Ends the step's sampling and sums it up; null when the process could
  /// not be read.
  Future<ProcessUse?> stop() async {
    _timer?.cancel();
    _timer = null;
    await _sample();
    _wall.stop();
    final first = _first;
    final last = _last;
    if (first == null || last == null) return null;
    return ProcessUse(
      rssEndBytes: last.rssBytes,
      rssMaxBytes: _rssMax,
      cpuSeconds: last.cpuSeconds - first.cpuSeconds,
      wall: _wall.elapsed,
    );
  }
}
