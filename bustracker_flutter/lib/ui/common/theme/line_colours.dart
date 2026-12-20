import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// The colours lines are told apart by while a stop, route or bus is
/// focused: a small categorical palette after Okabe and Ito's, with no red
/// (no TfL branding) and no amber (warnings only).
///
/// Each colour takes white text at [minTextContrast] or more, and stands at
/// [minMapContrast] or more against both the Daylight and Night land, so a
/// badge or route line reads on either map style.
///
/// Each line has its own colour, the same in every view: its [stableSlot],
/// from its id. At a stop, [slotsAt] keeps the lines apart by moving a line
/// whose colour an earlier one has taken to the next free one, and a route
/// or bus opened from there keeps the colour the stop gave its line
/// (`MapFocusService.lineSlots`). So one line has one colour on the sheet's
/// chips, its arrival badges, its map badges and its line.
abstract final class LineColours {
  static const palette = [
    Color(0xFF2F6DB5), // blue
    Color(0xFF9C5530), // brown
    Color(0xFF00806A), // bluish green
    Color(0xFFA8458A), // reddish purple
    Color(0xFF7A7000), // olive
    Color(0xFF7A52D0), // violet
    Color(0xFF0A78A8), // sky
    Color(0xFF5F6672), // slate
  ];

  /// The WCAG AA contrast for badge text.
  static const minTextContrast = 4.5;

  /// The least contrast with the map's land, in either style.
  static const minMapContrast = 3.0;

  /// The colour in [palette] slot [index], repeating after it runs out.
  static Color of(int index) => palette[index % palette.length];

  /// [lineId] as the colours key it: trimmed and lower-case.
  static String normalise(String lineId) => lineId.trim().toLowerCase();

  /// [lineId]'s own slot in [palette]: a 32-bit FNV-1a hash of its
  /// [normalise]d UTF-16 code units, modulo the palette's length. The same
  /// on every run and platform, unlike [String.hashCode]: the multiply by
  /// the FNV prime is done as shifts, which stay exact on the web too.
  static int stableSlot(String lineId) {
    var hash = 0x811C9DC5;
    for (final unit in normalise(lineId).codeUnits) {
      hash ^= unit;
      hash =
          (hash +
              (hash << 1) +
              (hash << 4) +
              (hash << 7) +
              (hash << 8) +
              (hash << 24)) &
          0xFFFFFFFF;
    }
    return hash % palette.length;
  }

  /// The slots of the lines at a stop, by [normalise]d id, in [lineIds]'
  /// order: each its [stableSlot] unless an earlier line has it, else the
  /// next free slot on from there. With more lines than colours, those past
  /// the palette keep their [stableSlot].
  static Map<String, int> slotsAt(Iterable<String> lineIds) {
    final slots = <String, int>{};
    final taken = <int>{};
    for (final lineId in lineIds) {
      final id = normalise(lineId);
      if (slots.containsKey(id)) continue;
      var slot = stableSlot(id);
      if (taken.length < palette.length) {
        while (taken.contains(slot)) {
          slot = (slot + 1) % palette.length;
        }
      }
      taken.add(slot);
      slots[id] = slot;
    }
    return slots;
  }

  /// [lineId]'s colour: its slot in [slots] when there, else its
  /// [stableSlot].
  static Color ofLine(String lineId, [Map<String, int> slots = const {}]) {
    final id = normalise(lineId);
    return of(slots[id] ?? stableSlot(id));
  }

  /// White or near-black, whichever reads better on [fill].
  static Color textOn(Color fill) =>
      contrast(fill, const Color(0xFFFFFFFF)) >=
          contrast(fill, const Color(0xFF111111))
      ? const Color(0xFFFFFFFF)
      : const Color(0xFF111111);

  /// The WCAG contrast ratio between [a] and [b], from 1 to 21.
  static double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }
}
