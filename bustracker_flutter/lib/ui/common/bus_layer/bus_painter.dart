import 'dart:math' as math;

import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_sprites.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';

/// Where each bus was drawn in the last frame, for hit testing.
class BusFrame {
  final _ids = <String>[];
  final _xs = <double>[];
  final _ys = <double>[];

  BusMarkerColors? colors;
  Duration frameTime = Duration.zero;

  /// Buses drawn in the last frame: those on screen.
  int get count => _ids.length;

  /// Whether a bus the last frame drew was fading in or out.
  bool fading = false;

  /// Whether a bus the last frame drew was pulsing or catching up.
  bool pulsing = false;

  List<BusMarker> markers = const [];

  /// Whether a tap may pick a bus the last frame drew: not one held from
  /// before the buses were hidden.
  bool tappable = true;

  /// The bus the last frame drew the hover ring round, if any.
  String? hovered;

  /// Counts the frames drawn and the clearings, so a reader can tell the
  /// buses were drawn anew.
  int version = 0;

  void clear() {
    version++;
    fading = false;
    pulsing = false;
    hovered = null;
    markers = const [];
    _ids.clear();
    _xs.clear();
    _ys.clear();
  }

  void add(String id, double x, double y) {
    _ids.add(id);
    _xs.add(x);
    _ys.add(y);
  }

  /// Where the bus with [id] was drawn, or null if it was not.
  Offset? positionOf(String id) {
    final i = _ids.indexOf(id);
    return i < 0 ? null : Offset(_xs[i], _ys[i]);
  }

  /// The id of the bus drawn nearest [point], if within [radius] and
  /// [tappable].
  String? nearest(Offset point, double radius) {
    if (!tappable) return null;
    String? best;
    var bestDistance = radius * radius;
    for (var i = 0; i < _ids.length; i++) {
      final dx = _xs[i] - point.dx;
      final dy = _ys[i] - point.dy;
      final distance = dx * dx + dy * dy;
      if (distance <= bestDistance) {
        bestDistance = distance;
        best = _ids[i];
      }
    }
    return best;
  }
}

/// Paints every bus in one pass: per bus, any recalibration ring, the
/// pointer as a cached path rotated to its heading, then its badge image
/// from [sprites]. The bus [hovered] names, which a mouse pointer is over
/// on the map or in a list, is drawn on top with a thin ring round it, a
/// lighter take on the selected bus's halo.
///
/// Asks [buses] for the frame's markers when it paints, or draws [held]
/// while [buses] has none, and records where each was drawn in [frame].
class BusPainter extends CustomPainter {
  BusPainter({
    required this.camera,
    required this.buses,
    required this.selectedId,
    required this.colors,
    required this.devicePixelRatio,
    required this.dotZoom,
    required this.sprites,
    required this.frame,
    this.visible = true,
    this.held,
    this.hovered,
    required Listenable super.repaint,
  });

  final MapCamera camera;
  final BusPositionsProvider buses;
  final String? selectedId;
  final BusMarkerColors colors;
  final double devicePixelRatio;

  /// Below this zoom unselected buses are dots.
  final double dotZoom;
  final BusSpriteCache sprites;
  final BusFrame frame;

  /// Whether to draw [buses] at all.
  final bool visible;

  /// The markers drawn in place of [buses]' while it has none: those held
  /// from before the buses were hidden, as they fade.
  final List<BusMarker>? held;

  /// The bus with the hover ring, read as it paints; part of the painter's
  /// repaint listenable, so a change repaints only the buses.
  final ValueListenable<String?>? hovered;

  /// How far off screen a bus may be and still be drawn, as its pointer,
  /// halo or ring may reach in.
  static const _cullMargin = 48.0;

  /// The recalibration ring: its radius from the pointer's orbit to
  /// [_ringGrowth] times that, its stroke, and its alpha as it starts.
  static const _ringGrowth = 2.5;
  static const _ringStroke = 2.5;
  static const _ringAlpha = 0.6;

  /// The hover ring: how far outside the pointer's orbit, its stroke, and
  /// its alpha, with the halo inside it.
  static const _hoverGap = 5.0;
  static const _hoverStroke = 2.0;
  static const _hoverAlpha = 0.7;
  static const _hoverHaloAlpha = 0x22 / 0xFF;

  final _ringPaint = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeWidth = _ringStroke;
  final _casingPaint = Paint()..isAntiAlias = true;
  final _pointerPaint = Paint()..isAntiAlias = true;
  final _imagePaint = Paint()..filterQuality = FilterQuality.low;
  final _hoverPaint = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeWidth = _hoverStroke;
  final _hoverHaloPaint = Paint()..isAntiAlias = true;

  /// [colors]' look for each variant, worked out once per painter.
  late final _looks = {
    for (final variant in BusVariant.values)
      variant: BadgeLook.of(variant, colors),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final frameTime = SchedulerBinding.instance.currentFrameTimeStamp;
    frame
      ..clear()
      ..colors = colors
      ..frameTime = frameTime;
    var markers = visible ? buses.markersAt(frameTime) : const <BusMarker>[];
    final held = this.held;
    final holding = markers.isEmpty && held != null;
    if (holding) markers = held;
    frame
      ..markers = markers
      ..tappable = !holding;
    if (markers.isEmpty) {
      sprites.endFrame();
      return;
    }

    final zoom = camera.zoom;
    final crs = camera.crs;
    final rotated = camera.rotation != 0;
    final origin =
        crs.latLngToOffset(camera.center, zoom) -
        camera.nonRotatedSize.center(Offset.zero);
    final onScreen = (Offset.zero & size).inflate(_cullMargin);
    final dots = zoom < dotZoom;

    final hovered = this.hovered?.value;
    final layers = [for (final _ in _PaintLayer.values) <int>[]];
    final xs = List<double>.filled(markers.length, 0);
    final ys = List<double>.filled(markers.length, 0);
    for (var i = 0; i < markers.length; i++) {
      final marker = markers[i];
      if (marker.opacity <= 0) continue;
      final point = rotated
          ? camera.latLngToScreenOffset(marker.position)
          : crs.latLngToOffset(marker.position, zoom) - origin;
      if (!onScreen.contains(point)) continue;
      xs[i] = point.dx;
      ys[i] = point.dy;
      frame.add(marker.id, point.dx, point.dy);
      if (marker.opacity < 1) frame.fading = true;
      if (marker.catchingUp || marker.recalibration != null) {
        frame.pulsing = true;
      }
      final layer = marker.id == selectedId
          ? _PaintLayer.selected
          : marker.id == hovered
          ? _PaintLayer.hovered
          : _PaintLayer.of(marker.variant);
      layers[layer.index].add(i);
    }

    final turn = camera.rotationRad;
    for (final layer in layers) {
      for (final i in layer) {
        final marker = markers[i];
        _paintBus(
          canvas,
          marker,
          xs[i],
          ys[i],
          turn,
          dots,
          hovered: marker.id == hovered,
        );
      }
    }
    sprites.endFrame();
  }

  /// The badge image for [marker] from [sprites]: the one in its
  /// [BusMarker.slot] when that was drawn the same way and is still cached,
  /// else by its [badgeKey], kept in the slot for the next frame.
  static BadgeSprite spriteOf(
    BusMarker marker,
    BusSpriteCache sprites, {
    required bool selected,
    required bool dots,
    required BusMarkerColors colors,
    required double devicePixelRatio,
  }) {
    final slot = marker.slot;
    if (slot != null) {
      final held = slot.held(
        marker,
        selected: selected,
        dots: dots,
        colors: colors,
        devicePixelRatio: devicePixelRatio,
      );
      final reused = held == null ? null : sprites.reuse(held);
      if (reused != null) return reused;
    }
    final sprite = sprites.sprite(
      badgeKey(
        marker,
        selected: selected,
        dots: dots,
        colors: colors,
        devicePixelRatio: devicePixelRatio,
      ),
      colors,
    );
    slot?.hold(
      sprite,
      marker,
      selected: selected,
      dots: dots,
      colors: colors,
      devicePixelRatio: devicePixelRatio,
    );
    return sprite;
  }

  /// The badge image [marker] is drawn with, [selected] or not, as a dot
  /// if [dots] and not selected.
  static BadgeKey badgeKey(
    BusMarker marker, {
    required bool selected,
    required bool dots,
    required BusMarkerColors colors,
    required double devicePixelRatio,
  }) {
    final dot = dots && !selected;
    final stale = marker.variant == BusVariant.stale;
    return (
      label: dot ? '' : marker.label,
      variant: stale ? BusVariant.live : marker.variant,
      selected: selected,
      dot: dot,
      endsEarly: marker.endsEarly && !dot,
      stale: stale && !dot,
      fill: _lineColourOf(marker),
      brightness: colors.brightness,
      devicePixelRatio: devicePixelRatio,
    );
  }

  /// The line's colour [marker] is drawn in, or null for its variant's own.
  static Color? _lineColourOf(BusMarker marker) =>
      marker.variant.takesLineColour ? marker.fill : null;

  void _paintBus(
    Canvas canvas,
    BusMarker marker,
    double x,
    double y,
    double turn,
    bool dots, {
    bool hovered = false,
  }) {
    final selected = marker.id == selectedId;
    final look = _looks[marker.variant]!;
    final alpha = (marker.opacity * look.opacity).clamp(0.0, 1.0);
    // Usually prepared by BusLayer when the buses changed; rendered here
    // only on a miss.
    final sprite = spriteOf(
      marker,
      sprites,
      selected: selected,
      dots: dots,
      colors: colors,
      devicePixelRatio: devicePixelRatio,
    );

    final pointer = PointerShape.of(sprite.pointerSize);
    final pointerColour = _lineColourOf(marker) ?? look.pointer;
    final pulse = marker.recalibration;
    if (pulse != null) {
      final grown = 1 + (_ringGrowth - 1) * pulse;
      _ringPaint.color = pointerColour.withValues(
        alpha: pointerColour.a * _ringAlpha * (1 - pulse) * alpha,
      );
      canvas.drawCircle(Offset(x, y), sprite.orbit * grown, _ringPaint);
    }
    if (hovered) {
      frame.hovered = marker.id;
      final radius = sprite.orbit + _hoverGap;
      _hoverHaloPaint.color = pointerColour.withValues(
        alpha: _hoverHaloAlpha * alpha,
      );
      _hoverPaint.color = pointerColour.withValues(
        alpha: pointerColour.a * _hoverAlpha * alpha,
      );
      canvas
        ..drawCircle(Offset(x, y), radius, _hoverHaloPaint)
        ..drawCircle(Offset(x, y), radius, _hoverPaint);
    }
    _casingPaint.color = colors.casing.withValues(
      alpha: colors.casing.a * alpha,
    );
    _pointerPaint.color = pointerColour.withValues(
      alpha: pointerColour.a * alpha,
    );
    canvas
      ..save()
      ..translate(x, y)
      ..rotate(marker.heading * math.pi / 180 + turn)
      ..translate(0, -sprite.orbit)
      ..drawPath(pointer.casing, _casingPaint)
      ..drawPath(pointer.fill, _pointerPaint)
      ..restore();

    final ratio = devicePixelRatio;
    final left = ((x - sprite.anchor.dx) * ratio).roundToDouble() / ratio;
    final top = ((y - sprite.anchor.dy) * ratio).roundToDouble() / ratio;
    _imagePaint.color = Color.fromRGBO(0, 0, 0, alpha);
    canvas.drawImageRect(
      sprite.image,
      Rect.fromLTWH(
        0,
        0,
        sprite.image.width.toDouble(),
        sprite.image.height.toDouble(),
      ),
      Rect.fromLTWH(left, top, sprite.size.width, sprite.size.height),
      _imagePaint,
    );
  }

  @override
  bool shouldRepaint(BusPainter oldDelegate) =>
      oldDelegate.camera != camera ||
      oldDelegate.buses != buses ||
      oldDelegate.selectedId != selectedId ||
      oldDelegate.colors != colors ||
      oldDelegate.devicePixelRatio != devicePixelRatio ||
      oldDelegate.dotZoom != dotZoom ||
      oldDelegate.visible != visible ||
      oldDelegate.hovered != hovered ||
      !identical(oldDelegate.held, held);

  @override
  bool? hitTest(Offset position) => false;
}

/// The order buses are painted in, back to front, so the selected bus is
/// on top.
enum _PaintLayer {
  faded,
  live,
  selectedRoute,
  problem,
  hovered,
  selected;

  static _PaintLayer of(BusVariant variant) => switch (variant) {
    BusVariant.ghost || BusVariant.stale => faded,
    BusVariant.live || BusVariant.night => live,
    BusVariant.route || BusVariant.routeAlt => selectedRoute,
    BusVariant.stuck => problem,
  };
}

/// The direction pointer at one size, pointing up from its orbit point,
/// with the white casing behind it. Built once per size.
class PointerShape {
  PointerShape._(double t)
    : fill = Path()
        ..moveTo(0, -1.35 * t)
        ..lineTo(t, 0.1 * t)
        ..lineTo(-t, 0.1 * t)
        ..close(),
      casing = _casing(t);

  /// The marker design's casing: a triangle 3 px wider each side, its apex
  /// 3.6 px beyond the pointer's.
  static Path _casing(double t) {
    final half = t + 3;
    final apex = -1.35 * t - 3.6;
    return Path()
      ..moveTo(0, apex)
      ..lineTo(half, apex + 1.45 * half)
      ..lineTo(-half, apex + 1.45 * half)
      ..close();
  }

  final Path fill;
  final Path casing;

  static final _shapes = <double, PointerShape>{};

  /// The shape with half-width [t].
  static PointerShape of(double t) =>
      _shapes.putIfAbsent(t, () => PointerShape._(t));
}
