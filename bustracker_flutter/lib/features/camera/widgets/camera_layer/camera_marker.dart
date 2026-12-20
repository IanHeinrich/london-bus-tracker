import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart' show TrafficCamera;
import 'package:bustracker_flutter/features/camera/camera_text.dart';
import 'package:bustracker_flutter/ui/common/hover/hover_region.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// One camera's marker: a small circle filled in the text colour (dark in
/// Daylight, light at Night) with a camera glyph in the card colour.
/// Nothing else on the map is a filled circle in that colour, so it never
/// reads as a stop's square nor a bus's badge, and it has no text.
///
/// Where the camera's [facing] is known, a wedge under the circle points
/// that way, with a small notch on the circle's rim for the heading over a
/// busy road. [selected], it is filled in the accent, with a longer accent
/// wedge and an accent ring round it; the camera [hovered] names gets the
/// ring too. Its tap target, of side [target], is in the middle.
class TrafficCameraMarker extends StatelessWidget {
  const TrafficCameraMarker({
    super.key,
    required this.camera,
    required this.facing,
    required this.selected,
    required this.onTap,
    this.onTapAt,
    this.onHover,
    this.hovered,
  });

  /// The circle's diameter, and its glyph's size.
  static const size = 22.0;
  static const glyph = 14.0;

  /// How far the heading notch stands out from the circle.
  static const notch = 4.0;

  /// The side of the tap target.
  static const target = 40.0;

  /// The wedge's reach, plain and selected, and its sweep in degrees.
  static const coneRadius = 30.0;
  static const selectedConeRadius = 56.0;
  static const coneSweep = 70.0;

  /// The ring round a selected or hovered circle: its gap from the circle
  /// and its width.
  static const ringGap = 3.0;
  static const ringWidth = 3.0;

  static double _reach({required bool selected}) =>
      selected ? selectedConeRadius : coneRadius;

  /// The side of the whole marker, its wedge included.
  static double sideOf({required bool selected}) =>
      math.max(target, 2 * _reach(selected: selected) + 4);

  final TrafficCamera camera;
  final CameraFacing? facing;
  final bool selected;

  /// Opens the camera, for accessibility's tap, which has no position.
  final VoidCallback onTap;

  /// A touch at a point of the tap target.
  final ValueChanged<Offset>? onTapAt;
  final ValueChanged<bool>? onHover;
  final ValueListenable<String?>? hovered;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = palette.busMarkers;
    final onTapAt = this.onTapAt;
    return Semantics(
      button: true,
      selected: selected,
      label: _spoken(camera, facing),
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: _HoverSelect(
              hovered: hovered,
              cameraId: camera.cameraId,
              builder: (context, isHovered) => CustomPaint(
                painter: _MarkerPainter(
                  facing: facing,
                  selected: selected,
                  ringed: selected || isHovered,
                  muted: palette.muted,
                  fill: Theme.of(context).colorScheme.onSurface,
                  accent: colors.accent,
                ),
              ),
            ),
          ),
          Center(
            child: HoverRegion(
              onHover: onHover,
              target: camera.cameraId,
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTapUp: onTapAt == null
                    ? null
                    : (details) => onTapAt(details.localPosition),
                onTap: onTapAt == null ? onTap : null,
                child: SizedBox.square(
                  dimension: TrafficCameraMarker.target,
                  child: Center(
                    child: Icon(
                      Icons.videocam_rounded,
                      size: TrafficCameraMarker.glyph,
                      color: selected ? colors.onAccent : palette.card,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Builds with whether [hovered] names [cameraId], again only when that
/// changes: a pointer moving between cameras rebuilds the two it moved
/// between, not every marker.
class _HoverSelect extends StatefulWidget {
  const _HoverSelect({
    required this.hovered,
    required this.cameraId,
    required this.builder,
  });

  final ValueListenable<String?>? hovered;
  final String cameraId;
  final Widget Function(BuildContext context, bool hovered) builder;

  @override
  State<_HoverSelect> createState() => _HoverSelectState();
}

class _HoverSelectState extends State<_HoverSelect> {
  late bool _hovered = _read();

  bool _read() => widget.hovered?.value == widget.cameraId;

  @override
  void initState() {
    super.initState();
    widget.hovered?.addListener(_changed);
  }

  @override
  void didUpdateWidget(_HoverSelect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.hovered, widget.hovered)) {
      oldWidget.hovered?.removeListener(_changed);
      widget.hovered?.addListener(_changed);
    }
    _hovered = _read();
  }

  @override
  void dispose() {
    widget.hovered?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final hovered = _read();
    if (hovered != _hovered) setState(() => _hovered = hovered);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _hovered);
}

/// What a screen reader says for [camera]: "Traffic camera, Oxford St /
/// Orchard St, faces east".
String _spoken(TrafficCamera camera, CameraFacing? facing) {
  final name = tidyCameraName(camera.name);
  return facing == null
      ? 'Traffic camera, $name'
      : 'Traffic camera, $name, faces ${facing.words}';
}

/// [facing]'s bearing as a canvas angle, in radians: compass bearings run
/// clockwise from north, the canvas's angles clockwise from east.
double _canvasAngle(CameraFacing facing) =>
    (facing.bearing - 90) * math.pi / 180;

/// The heading notch on the rim of a circle of [radius] round [centre],
/// at [angle]: a triangle [halfWidth] each side of its base, just inside
/// the rim, to a tip [reach] beyond the rim.
Path _notch(
  Offset centre,
  double angle, {
  required double radius,
  required double reach,
  required double halfWidth,
}) {
  final along = Offset(math.cos(angle), math.sin(angle));
  final across = Offset(-along.dy, along.dx);
  final base = centre + along * (radius - 1);
  final tip = centre + along * (radius + reach);
  return Path()
    ..moveTo(base.dx + across.dx * halfWidth, base.dy + across.dy * halfWidth)
    ..lineTo(tip.dx, tip.dy)
    ..lineTo(base.dx - across.dx * halfWidth, base.dy - across.dy * halfWidth)
    ..close();
}

/// The wedge, the circle under the glyph with its heading notch, and the
/// ring of a selected or hovered camera.
class _MarkerPainter extends CustomPainter {
  _MarkerPainter({
    required this.facing,
    required this.selected,
    required this.ringed,
    required this.muted,
    required this.fill,
    required this.accent,
  });

  final CameraFacing? facing;
  final bool selected;
  final bool ringed;
  final Color muted;

  /// The circle's fill when not selected: the text colour.
  final Color fill;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final facing = this.facing;
    const radius = TrafficCameraMarker.size / 2;
    final circleFill = selected ? accent : fill;
    if (facing != null) {
      const sweep = TrafficCameraMarker.coneSweep * math.pi / 180;
      final middle = _canvasAngle(facing);
      final reach = TrafficCameraMarker._reach(selected: selected);
      final rect = Rect.fromCircle(center: centre, radius: reach);
      final wedge = Path()
        ..moveTo(centre.dx, centre.dy)
        ..arcTo(rect, middle - sweep / 2, sweep, false)
        ..close();
      if (selected) {
        canvas.drawPath(
          wedge,
          Paint()
            ..shader = RadialGradient(
              colors: [
                accent.withValues(alpha: 0.40),
                accent.withValues(alpha: 0.15),
              ],
            ).createShader(rect),
        );
        final edge = Paint()
          ..color = accent
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round;
        for (final side in [middle - sweep / 2, middle + sweep / 2]) {
          canvas.drawLine(
            centre,
            centre + Offset(math.cos(side), math.sin(side)) * reach,
            edge,
          );
        }
      } else {
        canvas
          ..drawPath(wedge, Paint()..color = muted.withValues(alpha: 0.35))
          ..drawPath(
            wedge,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = muted.withValues(alpha: 0.5),
          );
      }
      canvas.drawPath(
        _notch(
          centre,
          middle,
          radius: radius,
          reach: TrafficCameraMarker.notch,
          halfWidth: 3.5,
        ),
        Paint()..color = circleFill,
      );
    }
    canvas.drawCircle(centre, radius, Paint()..color = circleFill);
    if (ringed) {
      canvas.drawCircle(
        centre,
        radius +
            TrafficCameraMarker.ringGap +
            TrafficCameraMarker.ringWidth / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = TrafficCameraMarker.ringWidth
          ..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(_MarkerPainter old) =>
      old.facing != facing ||
      old.selected != selected ||
      old.ringed != ringed ||
      old.muted != muted ||
      old.fill != fill ||
      old.accent != accent;
}

/// One camera at low zoom: the marker in miniature, a circle in the same
/// fill, ringed in the card colour with a pupil in it, so it reads as a
/// lens, and the heading notch where it faces, with no glyph or cone.
class TrafficCameraDot extends StatelessWidget {
  const TrafficCameraDot({
    super.key,
    required this.camera,
    required this.facing,
    required this.onTap,
    required this.onTapAt,
    this.onHover,
    this.hovered,
  });

  /// The circle's diameter, the ring's width outside it, and its pupil's
  /// diameter.
  static const size = 10.0;
  static const ring = 1.5;
  static const pupil = 4.0;

  /// How far the heading notch stands out from the circle.
  static const notch = 3.0;

  /// The side of the tap target.
  static const target = 32.0;

  final TrafficCamera camera;
  final CameraFacing? facing;

  /// Opens the camera, for accessibility's tap, which has no position.
  final VoidCallback onTap;

  /// A touch at a point of the tap target.
  final ValueChanged<Offset> onTapAt;
  final ValueChanged<bool>? onHover;
  final ValueListenable<String?>? hovered;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      label: _spoken(camera, facing),
      onTap: onTap,
      child: HoverRegion(
        onHover: onHover,
        target: camera.cameraId,
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapUp: (details) => onTapAt(details.localPosition),
          child: _HoverSelect(
            hovered: hovered,
            cameraId: camera.cameraId,
            builder: (context, isHovered) => CustomPaint(
              size: const Size.square(TrafficCameraDot.target),
              painter: _DotPainter(
                facing: facing,
                ringed: isHovered,
                ring: palette.card,
                fill: Theme.of(context).colorScheme.onSurface,
                accent: palette.busMarkers.accent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A dot's circle and heading notch, ringed in [ring] with a pupil in
/// [ring], and the accent ring of a hovered camera.
class _DotPainter extends CustomPainter {
  _DotPainter({
    required this.facing,
    required this.ringed,
    required this.ring,
    required this.fill,
    required this.accent,
  });

  final CameraFacing? facing;
  final bool ringed;

  /// The ring that keeps the dot apart from the map, and the pupil: the
  /// card colour.
  final Color ring;

  /// The dot's fill: the text colour, as the marker's circle.
  final Color fill;
  final Color accent;

  /// Each facing's dot and notch as one outline round the origin, so the
  /// ring strokes round both: worked out once, as combining paths is slow
  /// and there may be hundreds of dots.
  static final _shapes = <CameraFacing?, Path>{};

  static Path _shapeOf(CameraFacing? facing) => _shapes.putIfAbsent(facing, () {
    const radius = TrafficCameraDot.size / 2;
    final circle = Path()
      ..addOval(Rect.fromCircle(center: Offset.zero, radius: radius));
    if (facing == null) return circle;
    return Path.combine(
      PathOperation.union,
      circle,
      _notch(
        Offset.zero,
        _canvasAngle(facing),
        radius: radius,
        reach: TrafficCameraDot.notch,
        halfWidth: 2.5,
      ),
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final shape = _shapeOf(facing);
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = TrafficCameraDot.ring * 2
          ..strokeJoin = StrokeJoin.round
          ..color = ring,
      )
      ..drawPath(shape, Paint()..color = fill)
      ..restore()
      ..drawCircle(
        centre,
        TrafficCameraDot.pupil / 2,
        Paint()..color = ring,
      );
    if (ringed) {
      canvas.drawCircle(
        centre,
        TrafficCameraDot.size / 2 +
            TrafficCameraDot.ring +
            TrafficCameraMarker.ringGap +
            TrafficCameraMarker.ringWidth / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = TrafficCameraMarker.ringWidth
          ..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) =>
      old.facing != facing ||
      old.ringed != ringed ||
      old.ring != ring ||
      old.fill != fill ||
      old.accent != accent;
}
