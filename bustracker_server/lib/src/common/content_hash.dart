import 'dart:convert';

/// 64-bit FNV-1a over [text]'s UTF-8 bytes, as 16 hex digits.
///
/// For change detection only, not security: it decides whether an app's
/// cached copy is current. Stored and cached versions depend on it, so its
/// output for a given text must never change.
String fnv1a64Hex(String text) {
  const prime = 0x100000001b3;
  var hash = 0xcbf29ce484222325;
  for (final byte in utf8.encode(text)) {
    // Dart's 64-bit ints wrap on overflow, which is the arithmetic FNV wants.
    hash = (hash ^ byte) * prime;
  }
  String hex(int word) => (word & 0xffffffff).toRadixString(16).padLeft(8, '0');
  return '${hex(hash >> 32)}${hex(hash)}';
}
