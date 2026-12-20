import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// The bytes free to an unprivileged user on the filesystem holding
/// [directory], or null if that cannot be found out.
typedef FreeSpace = Future<int?> Function(String directory);

/// The longest a free space query may take before it is killed, so a hung
/// network mount cannot stop the capture at the top of an hour.
const _queryTimeout = Duration(seconds: 30);

/// A `df -P` line: the filesystem, 1024-blocks, used, available, capacity
/// and mount point. Anchored on the numbers, because the filesystem name
/// and the mount point may both hold spaces.
final _dfLine = RegExp(r'^(.+?)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+%|-)\s+(/.*)$');

/// [FreeSpace] from `df -Pk` on Linux and macOS, and from PowerShell's
/// drive information on Windows.
Future<int?> systemFreeSpace(String directory) async {
  if (Platform.isWindows) {
    final quoted = directory.replaceAll("'", "''");
    final out = await _run('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      "(Get-Item -LiteralPath '$quoted').PSDrive.Free",
    ]);
    return out == null ? null : int.tryParse(out.trim());
  }
  final out = await _run('df', ['-Pk', directory]);
  if (out == null) return null;
  final lines = const LineSplitter().convert(out.trim());
  if (lines.length < 2) return null;
  final match = _dfLine.firstMatch(lines.last.trim());
  final kilobytes = match == null ? null : int.tryParse(match[4]!);
  return kilobytes == null ? null : kilobytes * 1024;
}

/// The standard output of [executable] run with [arguments], or null if it
/// fails, exits non-zero or runs past [_queryTimeout], when it is killed.
Future<String?> _run(String executable, List<String> arguments) async {
  final Process process;
  try {
    process = await Process.start(executable, arguments);
  } on ProcessException {
    return null;
  }
  final out = process.stdout.transform(systemEncoding.decoder).join();
  unawaited(process.stderr.drain<void>());
  try {
    final code = await process.exitCode.timeout(_queryTimeout);
    return code == 0 ? await out : null;
  } on TimeoutException {
    process.kill();
    return null;
  }
}
