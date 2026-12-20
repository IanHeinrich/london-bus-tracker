import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/painting.dart';

/// Everything that changes how one badge image looks.
typedef BadgeKey = ({
  String label,
  BusVariant variant,
  bool selected,
  bool dot,
  bool endsEarly,
  bool stale,
  Color? fill,
  ui.Brightness brightness,
  double devicePixelRatio,
});

/// The colours of one badge, from the marker design.
class BadgeLook {
  const BadgeLook({
    required this.fill,
    required this.text,
    required this.border,
    required this.borderWidth,
    required this.pointer,
    this.dashed = false,
    this.opacity = 1,
  });

  /// The look of [variant] in [colors], in the line's colour [fill] when
  /// given and the variant takes it ([BusVariant.takesLineColour]).
  factory BadgeLook.of(
    BusVariant variant,
    BusMarkerColors colors, {
    Color? fill,
  }) {
    if (fill != null && variant.takesLineColour) {
      return variant == BusVariant.routeAlt
          ? BadgeLook(
              fill: colors.outlinedFill,
              text: colors.badge,
              border: fill,
              borderWidth: 2.5,
              pointer: fill,
            )
          : BadgeLook(
              fill: fill,
              text: LineColours.textOn(fill),
              border: colors.casing,
              borderWidth: 2,
              pointer: fill,
              opacity: variant == BusVariant.stale ? staleOpacity : 1,
            );
    }
    return switch (variant) {
      BusVariant.live => BadgeLook(
        fill: colors.badge,
        text: colors.onBadge,
        border: colors.casing,
        borderWidth: 2,
        pointer: colors.badge,
      ),
      BusVariant.route => BadgeLook(
        fill: colors.accent,
        text: colors.onAccent,
        border: colors.casing,
        borderWidth: 2,
        pointer: colors.accent,
      ),
      BusVariant.routeAlt => BadgeLook(
        fill: colors.outlinedFill,
        text: colors.accent,
        border: colors.accent,
        borderWidth: 2.5,
        pointer: colors.accent,
      ),
      BusVariant.night => BadgeLook(
        fill: colors.night,
        text: colors.onNight,
        border: colors.casing,
        borderWidth: 2,
        pointer: colors.night,
      ),
      BusVariant.stuck => BadgeLook(
        fill: colors.amber,
        text: colors.onAmber,
        border: colors.casing,
        borderWidth: 2,
        pointer: colors.amber,
      ),
      BusVariant.ghost => BadgeLook(
        fill: colors.outlinedFill,
        text: colors.ghost,
        border: colors.ghost,
        borderWidth: 2,
        pointer: colors.ghost,
        dashed: true,
      ),
      BusVariant.stale => BadgeLook(
        fill: colors.badge,
        text: colors.onBadge,
        border: colors.casing,
        borderWidth: 2,
        pointer: colors.badge,
        opacity: staleOpacity,
      ),
    };
  }

  /// How much a stale bus shows: faded, but enough for its no-location
  /// tag to read.
  static const staleOpacity = 0.55;

  final Color fill;
  final Color text;
  final Color border;
  final double borderWidth;
  final Color pointer;
  final bool dashed;

  /// Applied to the whole marker when drawn, so the image itself is opaque
  /// and a faded bus shares the image of a live one.
  final double opacity;
}

/// One pre-rendered badge and where its pointer orbits.
class BadgeSprite {
  BadgeSprite._({
    required this.key,
    required this.image,
    required this.size,
    required this.anchor,
    required this.orbit,
    required this.pointerSize,
  });

  /// What it was drawn for, and its place in the cache.
  final BadgeKey key;

  /// The badge, shadow, halo, ends-early tag and stale no-location tag at
  /// device resolution.
  final ui.Image image;

  /// [image]'s size in logical pixels.
  final Size size;

  /// The badge centre within [size]: where the bus is.
  final Offset anchor;

  /// The pointer's distance from the badge centre.
  final double orbit;

  /// The pointer's half-width (`t` in the marker design).
  final double pointerSize;

  int _lastUsed = -1;

  /// Whether the cache has let it go and disposed its image.
  bool _evicted = false;

  /// Draws the badge for [key] once, in the marker design's geometry.
  factory BadgeSprite.render(BadgeKey key, BusMarkerColors colors) {
    final look = BadgeLook.of(key.variant, colors, fill: key.fill);
    final dot = key.dot;
    final selected = key.selected;

    final height = dot ? 13.0 : (selected ? 38.0 : 30.0);
    final fontSize = selected ? 16.0 : 13.0;
    final padding = selected ? 18.0 : 13.0;

    TextPainter? text;
    var width = height;
    if (!dot) {
      text = TextPainter(
        text: TextSpan(
          text: key.label,
          style: TextStyle(
            color: look.text,
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            height: 1,
            fontFeatures: const [ui.FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      // Sized by the label's length, at about a bold digit's width (0.62 of
      // the font size) a character, so labels of one length get one width
      // whatever their glyphs; one the font draws wider still gets 4 px
      // each side.
      final designed = (key.label.length * fontSize * 0.62 + padding)
          .roundToDouble();
      width = math.max(height, math.max(designed, text.width + 8));
    }

    final orbit = math.max(width, height) / 2 + (dot ? 2 : 4);
    final pointerSize = dot ? 4.0 : (selected ? 9.0 : 7.0);
    final showsTag = key.endsEarly && !dot;
    final showsNoLocation = key.stale && !dot;
    final margin = selected ? 16.0 : (showsTag || showsNoLocation ? 9.0 : 5.0);
    final size = Size(width + 2 * margin, height + 2 * margin);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(key.devicePixelRatio)
      ..translate(margin, margin);
    final body = RRect.fromLTRBR(
      0,
      0,
      width,
      height,
      Radius.circular(height / 2),
    );

    _paintShadow(canvas, body, look, colors, selected: selected);
    _paintBody(canvas, body, look);
    if (text != null) {
      text.paint(
        canvas,
        Offset((width - text.width) / 2, (height - text.height) / 2),
      );
      text.dispose();
    }
    if (showsTag) _paintEndsEarlyTag(canvas, Offset(width - 0.5, 1.5), colors);
    if (showsNoLocation) {
      _paintNoLocationTag(canvas, const Offset(0.5, 1.5), colors);
    }

    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (size.width * key.devicePixelRatio).ceil(),
      (size.height * key.devicePixelRatio).ceil(),
    );
    picture.dispose();
    return BadgeSprite._(
      key: key,
      image: image,
      size: size,
      anchor: Offset(margin + width / 2, margin + height / 2),
      orbit: orbit,
      pointerSize: pointerSize,
    );
  }

  /// The shadow under [body], and round it, when [selected], a halo.
  static void _paintShadow(
    Canvas canvas,
    RRect body,
    BadgeLook look,
    BusMarkerColors colors, {
    required bool selected,
  }) {
    canvas.drawRRect(
      body.shift(Offset(0, selected ? 3 : 1)),
      Paint()
        ..color = colors.shadow
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, selected ? 4 : 1.5),
    );
    if (!selected) return;
    canvas.drawRRect(
      body.inflate(7),
      Paint()..color = look.fill.withValues(alpha: 0x38 / 0xFF),
    );
  }

  static void _paintBody(Canvas canvas, RRect body, BadgeLook look) {
    canvas.drawRRect(body, Paint()..color = look.fill);
    final border = Paint()
      ..color = look.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = look.borderWidth;
    final edge = body.deflate(look.borderWidth / 2);
    if (look.dashed) {
      canvas.drawPath(_dashed(Path()..addRRect(edge), 4, 3), border);
    } else {
      canvas.drawRRect(edge, border);
    }
  }

  /// The 17 px disc a tag's icon sits on.
  static void _paintTagDisc(
    Canvas canvas,
    Offset centre,
    BusMarkerColors colors,
  ) {
    canvas
      ..drawCircle(centre, 8.5, Paint()..color = colors.casing)
      ..drawCircle(
        centre,
        7.75,
        Paint()
          ..color = colors.badge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
  }

  /// The round tag at the badge's top right, with an arrow to a bar.
  static void _paintEndsEarlyTag(
    Canvas canvas,
    Offset centre,
    BusMarkerColors colors,
  ) {
    _paintTagDisc(canvas, centre, colors);
    // A 10-unit icon drawn 9 px wide.
    const scale = 0.9;
    final icon = Path()
      ..moveTo(1, 5)
      ..lineTo(7, 5)
      ..moveTo(5, 2.5)
      ..lineTo(7.5, 5)
      ..lineTo(5, 7.5)
      ..moveTo(9, 1.5)
      ..lineTo(9, 8.5);
    canvas
      ..save()
      ..translate(centre.dx - 5 * scale, centre.dy - 5 * scale)
      ..scale(scale)
      ..drawPath(
        icon,
        Paint()
          ..color = colors.badge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();
  }

  /// The round tag at the badge's top left on a stale bus: Material's
  /// crossed-out location pin ([Icons.location_off]), for a position without
  /// live GPS.
  static void _paintNoLocationTag(
    Canvas canvas,
    Offset centre,
    BusMarkerColors colors,
  ) {
    _paintTagDisc(canvas, centre, colors);
    const icon = Icons.location_off;
    final glyph = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 11,
          height: 1,
          color: colors.badge,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    glyph.paint(canvas, centre - Offset(glyph.width / 2, glyph.height / 2));
    glyph.dispose();
  }

  static Path _dashed(Path source, double dash, double gap) {
    final out = Path();
    for (final metric in source.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        out.addPath(metric.extractPath(distance, distance + dash), Offset.zero);
        distance += dash + gap;
      }
    }
    return out;
  }
}

/// Badge images by [BadgeKey], least recently used first out.
///
/// Holds at most [capacity] images, except that an image drawn in the
/// current frame is never evicted: a frame needing more simply keeps them
/// all rather than re-rendering every frame.
class BusSpriteCache {
  BusSpriteCache({this.capacity = 256});

  final int capacity;

  /// In least-recently-used order (a map literal keeps insertion order): a
  /// hit moves its entry to the end.
  final _sprites = <BadgeKey, BadgeSprite>{};
  int _frame = 0;

  /// The keys of the images held, least recently used first.
  Iterable<BadgeKey> get keys => _sprites.keys;

  /// The image for [key], rendering it on a miss.
  BadgeSprite sprite(BadgeKey key, BusMarkerColors colors) {
    var sprite = _sprites[key];
    if (sprite == null) {
      sprite = BadgeSprite.render(key, colors);
      _sprites[key] = sprite;
    } else if (sprite._lastUsed != _frame) {
      _sprites
        ..remove(key)
        ..[key] = sprite;
    }
    sprite._lastUsed = _frame;
    return sprite;
  }

  /// [sprite], found through a [BadgeSlot], if the cache still holds it,
  /// marked most recently used as [sprite] marks a hit: moved to the end
  /// the first time it is used in a frame, so a frame pays one key lookup
  /// per badge image rather than one per bus.
  BadgeSprite? reuse(BadgeSprite sprite) {
    if (sprite._evicted) return null;
    if (sprite._lastUsed != _frame) {
      _sprites
        ..remove(sprite.key)
        ..[sprite.key] = sprite;
    }
    sprite._lastUsed = _frame;
    return sprite;
  }

  /// Evicts down to [capacity], least recently used first, and starts the
  /// next frame. One used this frame is never evicted: everything after it
  /// in the order was used this frame too, so eviction stops there.
  void endFrame() {
    while (_sprites.length > capacity) {
      final oldest = _sprites.keys.first;
      final sprite = _sprites[oldest]!;
      if (sprite._lastUsed == _frame) break;
      _sprites.remove(oldest);
      sprite._evicted = true;
      sprite.image.dispose();
    }
    _frame++;
  }

  void dispose() {
    for (final sprite in _sprites.values) {
      sprite._evicted = true;
      sprite.image.dispose();
    }
    _sprites.clear();
  }
}

/// One bus's badge as last drawn, and what it was drawn from, kept on the
/// bus so a frame that draws it the same way needs neither a [BadgeKey]
/// nor a lookup.
class BadgeSlot {
  String? _label;
  BusVariant? _variant;
  bool _selected = false;
  bool _dots = false;
  bool _endsEarly = false;
  Color? _fill;
  BusMarkerColors? _colors;
  double _devicePixelRatio = 0;
  BadgeSprite? _sprite;

  /// The badge held, if it was drawn from exactly these.
  BadgeSprite? held(
    BusMarker marker, {
    required bool selected,
    required bool dots,
    required BusMarkerColors colors,
    required double devicePixelRatio,
  }) {
    final sprite = _sprite;
    if (sprite == null ||
        marker.label != _label ||
        marker.variant != _variant ||
        selected != _selected ||
        dots != _dots ||
        marker.endsEarly != _endsEarly ||
        marker.fill != _fill ||
        !identical(colors, _colors) ||
        devicePixelRatio != _devicePixelRatio) {
      return null;
    }
    return sprite;
  }

  /// Holds [sprite], drawn from these.
  void hold(
    BadgeSprite sprite,
    BusMarker marker, {
    required bool selected,
    required bool dots,
    required BusMarkerColors colors,
    required double devicePixelRatio,
  }) {
    _sprite = sprite;
    _label = marker.label;
    _variant = marker.variant;
    _selected = selected;
    _dots = dots;
    _endsEarly = marker.endsEarly;
    _fill = marker.fill;
    _colors = colors;
    _devicePixelRatio = devicePixelRatio;
  }
}
