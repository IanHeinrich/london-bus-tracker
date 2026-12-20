import 'dart:math' as math;

/// What a `Range` header asks of a file.
sealed class ByteRange {
  const ByteRange();

  /// The single range [header] asks for within a file of [length] bytes;
  /// null to serve the whole file, as for a header that is not one
  /// well-formed byte range (several ranges included).
  static ByteRange? within(String header, int length) {
    final value = header.trim();
    if (!value.toLowerCase().startsWith('bytes=')) return null;
    final match = RegExp(r'^\s*(\d*)\s*-\s*(\d*)\s*$').firstMatch(
      value.substring('bytes='.length),
    );
    if (match == null) return null;
    final first = match[1]!;
    final last = match[2]!;
    if (first.isEmpty) {
      // A suffix: the last n bytes.
      if (last.isEmpty) return null;
      final n = int.tryParse(last);
      if (n == null) return null;
      if (n == 0 || length == 0) return const UnsatisfiableRange();
      return SatisfiableRange(math.max(0, length - n), length - 1);
    }
    final start = int.tryParse(first);
    if (start == null || start >= length) return const UnsatisfiableRange();
    if (last.isEmpty) return SatisfiableRange(start, length - 1);
    final end = int.tryParse(last);
    if (end != null && end < start) return null;
    return SatisfiableRange(start, math.min(end ?? length - 1, length - 1));
  }
}

/// Bytes [start] to [end], both included.
final class SatisfiableRange extends ByteRange {
  const SatisfiableRange(this.start, this.end);

  final int start;

  final int end;
}

/// A range that starts past the end of the file.
final class UnsatisfiableRange extends ByteRange {
  const UnsatisfiableRange();
}
