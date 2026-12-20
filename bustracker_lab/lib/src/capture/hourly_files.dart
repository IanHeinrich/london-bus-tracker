import 'dart:convert';
import 'dart:io';

/// The suffix of a capture file that is still being written.
const partSuffix = '.part';

/// The name stem of [kind]'s file for the UTC hour starting at [hour], such
/// as `fixes-2026-12-07T10`.
String hourStem(String kind, DateTime hour) {
  final h = hour.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '$kind-${h.year}-${two(h.month)}-${two(h.day)}T${two(h.hour)}';
}

/// One hour's gzipped NDJSON file, written as `<name>.part` and renamed to
/// `<name>` when closed.
///
/// Each [append] is compressed as its own gzip member, written and synced to
/// disk, so the `.part` file is a valid gzip up to its last complete append.
/// A crash loses at most the append in flight; a closed file is never
/// written again.
class HourlyGzipFile {
  HourlyGzipFile._(this.path, this._file);

  /// Opens a new file in [directory] for [kind] and the hour starting at
  /// [hour]. If that hour already has a file, from an earlier run, the name
  /// gets a `.1`, `.2`, ... before `.ndjson.gz`.
  static Future<HourlyGzipFile> open(
    String directory,
    String kind,
    DateTime hour,
  ) async {
    final stem = hourStem(kind, hour);
    var path = '$directory${Platform.pathSeparator}$stem.ndjson.gz';
    for (var n = 1; _taken(path); n++) {
      path = '$directory${Platform.pathSeparator}$stem.$n.ndjson.gz';
    }
    final file = await File('$path$partSuffix').open(mode: FileMode.write);
    return HourlyGzipFile._(path, file);
  }

  static bool _taken(String path) =>
      File(path).existsSync() || File('$path$partSuffix').existsSync();

  /// Where the file will be once closed.
  final String path;

  final RandomAccessFile _file;

  /// Appends [lines], each followed by a newline, as one gzip member, and
  /// syncs the file to disk.
  Future<void> append(List<String> lines) async {
    if (lines.isEmpty) return;
    final text = StringBuffer();
    for (final line in lines) {
      text
        ..write(line)
        ..write('\n');
    }
    await _file.writeFrom(gzip.encode(utf8.encode(text.toString())));
    await _file.flush();
  }

  /// Closes the file and renames it from `.part` to [path].
  Future<void> close() async {
    await _file.close();
    await File('$path$partSuffix').rename(path);
  }
}

/// Bytes read from a capture file at a time, so a day of fixes never has
/// to fit in memory at once.
const _readChunkBytes = 1 << 16;

/// The suffix of a recovered file before it takes its final name.
const _recoveringSuffix = '.recovering';

/// Calls [onLine] with each line of the capture file [file], read a chunk
/// at a time: gzipped when its name ends in `.gz` or `.gz.part`, plain
/// NDJSON otherwise.
///
/// A gzip gives only lines ending in a newline, so a write cut short by a
/// crash leaves no partial line. `dart:io`'s decoder gives what it can of
/// a truncated stream without complaint; any other damage ends the lines
/// where it happened.
void forEachCaptureLine(File file, void Function(String line) onLine) {
  final gzipped =
      file.path.endsWith('.gz') || file.path.endsWith('.gz$partSuffix');
  // Lines are handed on outside the decoding, so a FormatException from
  // [onLine] is never taken for damage to the file.
  final lines = <String>[];
  final ByteConversionSink text = const Utf8Decoder(
    allowMalformed: true,
  ).startChunkedConversion(_LineSink(lines.add, keepLast: !gzipped));
  final bytes = gzipped ? gzip.decoder.startChunkedConversion(text) : text;
  final input = file.openSync();
  try {
    var done = false;
    while (!done) {
      final chunk = input.readSync(_readChunkBytes);
      try {
        if (chunk.isEmpty) {
          bytes.close();
          done = true;
        } else {
          bytes.add(chunk);
        }
      } on FormatException {
        // Damage: the lines decoded before it are kept.
        done = true;
      }
      lines.forEach(onLine);
      lines.clear();
    }
  } finally {
    input.closeSync();
  }
}

/// Splits text into lines on `\n`, dropping a `\r` before it. What follows
/// the last newline is given at the close only when [keepLast].
class _LineSink implements Sink<String> {
  _LineSink(this._line, {required this.keepLast});

  final void Function(String) _line;
  final bool keepLast;
  var _rest = '';

  @override
  void add(String chunk) {
    final text = '$_rest$chunk';
    var start = 0;
    for (
      var end = text.indexOf('\n');
      end >= 0;
      end = text.indexOf('\n', start)
    ) {
      final line = text.substring(start, end);
      _line(line.endsWith('\r') ? line.substring(0, line.length - 1) : line);
      start = end + 1;
    }
    _rest = text.substring(start);
  }

  @override
  void close() {
    if (keepLast && _rest.isNotEmpty) _line(_rest);
    _rest = '';
  }
}

/// Finishes the `.part` files left in [directory] by a run that did not
/// close them: each is rewritten as a clean gzip of its complete lines under
/// its final name, then removed. Returns a line to log for each.
Future<List<String>> recoverPartFiles(String directory) async {
  final notes = <String>[];
  final dir = Directory(directory);
  if (!await dir.exists()) return notes;
  final files = await dir.list().where((e) => e is File).cast<File>().toList();
  for (final stale in files.where(
    (f) => f.path.endsWith('.ndjson.gz$_recoveringSuffix'),
  )) {
    // Left by a recovery cut short before its rename; the `.part` it came
    // from is removed only after the rename, so it is recovered again below.
    await stale.delete();
  }
  for (final part in files.where(
    (f) => f.path.endsWith('.ndjson.gz$partSuffix'),
  )) {
    final finalPath = part.path.substring(
      0,
      part.path.length - partSuffix.length,
    );
    final lines = <String>[];
    forEachCaptureLine(part, lines.add);
    if (lines.isNotEmpty) {
      final temporary = File('$finalPath$_recoveringSuffix');
      await temporary.writeAsBytes(
        gzip.encode(utf8.encode(lines.map((l) => '$l\n').join())),
        flush: true,
      );
      await temporary.rename(finalPath);
    }
    await part.delete();
    notes.add(
      'recovered ${lines.length} lines from an unclosed '
      '${part.uri.pathSegments.last}',
    );
  }
  return notes;
}
