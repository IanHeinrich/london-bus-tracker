import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart' show BusGap;
import 'package:bustracker_flutter/features/camera/widgets/camera_tick/camera_tick.dart';
import 'package:bustracker_flutter/features/route/widgets/route_sheet/strip_placement.dart';
import 'package:bustracker_flutter/ui/common/hover/hover_region.dart';
import 'package:bustracker_flutter/ui/common/hover/hovered.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/material.dart';

/// A route's stops down a rail in calling order, with each bus drawn on
/// the rail between the last stop it has passed and the next, by its `s`
/// against the stops' [RouteStops.stopS]. The buses are in the line's
/// [colour], a stuck one amber with "Stuck" beside it. A tap on a stop
/// reports its NaPTAN id to [onStopTap]. With a mouse, the stop under the
/// pointer is highlighted on the map.
///
/// The [gaps] between the buses are labelled where they are along the
/// rail, halfway between their buses: a muted "6 min", or an amber "16 min
/// gap" for a highlighted one. A gap under a minute, or between two bunched
/// buses, has no room for a muted label and goes without; a highlighted gap
/// is always labelled. Each [bunched] bus has "Together"
/// beside it.
///
/// The route's traffic [cameras] sit beside the rail where they are along
/// it, among the buses, as small ticks ([TrafficCameraTick]); a tap on one
/// reports its camera id to [onCameraTap].
///
/// The stops' rows are built once per [stops] and [onStopTap], so a bus
/// moving rebuilds only the buses.
class SpacingStrip extends StatefulWidget {
  const SpacingStrip({
    super.key,
    required this.stops,
    required this.lineName,
    required this.colour,
    required this.buses,
    this.gaps = const [],
    this.bunched = const {},
    this.onStopTap,
    this.cameras = const [],
    this.onCameraTap,
  });

  final RouteStops stops;
  final String lineName;
  final Color colour;
  final List<StripBus> buses;
  final List<BusGap> gaps;
  final Set<String> bunched;
  final ValueChanged<String>? onStopTap;
  final List<({RouteCamera at, TrafficCamera camera})> cameras;
  final ValueChanged<String>? onCameraTap;

  static Key stopKey(String naptanId) => ValueKey('strip-stop:$naptanId');
  static Key busKey(String plate) => ValueKey('strip-bus:$plate');
  static Key cameraKey(String cameraId, double s) =>
      ValueKey('strip-camera:$cameraId@${s.round()}');
  static Key gapKey(String behindId, String aheadId) =>
      ValueKey('strip-gap:$behindId>$aheadId');
  static Key bunchKey(String plate) => ValueKey('strip-bunch:$plate');
  static Key stuckKey(String plate) => ValueKey('strip-stuck:$plate');

  /// How many stops' rows the bus at [s] has passed: those up to the last
  /// stop at or before it by [stopS], a stop with no place on the shape
  /// (null) going with the next one that has.
  static int passed(List<double?> stopS, double s) {
    var after = 0;
    for (final (i, at) in stopS.indexed) {
      if (at == null) continue;
      if (at > s) break;
      after = i + 1;
    }
    return after;
  }

  @override
  State<SpacingStrip> createState() => _SpacingStripState();
}

class _SpacingStripState extends State<SpacingStrip> {
  List<Widget> _stopRows = const [];
  RouteStops? _rowsOf;
  ValueChanged<String>? _rowsTap;

  /// The stops' rows, the same widgets until the stops or [onStopTap]
  /// change, which tells Flutter they need no rebuilding.
  List<Widget> _rows() {
    final stops = widget.stops;
    final onStopTap = widget.onStopTap;
    if (identical(stops, _rowsOf) && onStopTap == _rowsTap) return _stopRows;
    _rowsOf = stops;
    _rowsTap = onStopTap;
    final list = stops.stops;
    return _stopRows = [
      for (var i = 0; i < list.length; i++)
        HoverLink(
          key: SpacingStrip.stopKey(list[i].naptanId),
          target: HoveredStop(list[i].naptanId),
          child: _StopOnRail(
            stop: list[i],
            end: i == 0 || i == list.length - 1,
            onTap: onStopTap,
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final widget = this.widget;
    final stops = widget.stops;
    final rows = _rows();
    final between = List.generate(rows.length + 1, (_) => <(double, Widget)>[]);
    final bunched = widget.bunched;
    for (final (:plate, :s, :stuck) in widget.buses) {
      between[SpacingStrip.passed(stops.stopS, s)].add((
        s,
        _BusOnRail(
          key: SpacingStrip.busKey(plate),
          lineName: widget.lineName,
          colour: widget.colour,
          plate: plate,
          stuck: stuck,
          together: bunched.contains(plate),
        ),
      ));
    }
    for (final gap in widget.gaps) {
      if (!gap.highlighted && (gap.bunched || gapMinutes(gap.time) < 1)) {
        continue;
      }
      between[SpacingStrip.passed(stops.stopS, gap.midS)].add((
        gap.midS,
        _GapOnRail(
          key: SpacingStrip.gapKey(gap.behindId, gap.aheadId),
          gap: gap,
        ),
      ));
    }
    final onCameraTap = widget.onCameraTap;
    for (final (:at, :camera) in widget.cameras) {
      between[SpacingStrip.passed(stops.stopS, at.s)].add((
        at.s,
        _CameraOnRail(
          key: SpacingStrip.cameraKey(camera.cameraId, at.s),
          camera: camera,
          onTap: onCameraTap == null
              ? null
              : () => onCameraTap(camera.cameraId),
        ),
      ));
    }
    for (final gap in between) {
      gap.sort((a, b) => a.$1.compareTo(b.$1));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i <= rows.length; i++) ...[
          for (final (_, onRail) in between[i]) onRail,
          if (i < rows.length) rows[i],
        ],
      ],
    );
  }
}

const _railWidth = 36.0;

/// One row on the rail: [marker] centred on the rail, which runs the
/// row's full height however tall [child] makes it, and [child] beside it.
class _OnRail extends StatelessWidget {
  const _OnRail({required this.marker, this.child});

  final Widget marker;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final child = this.child;
    return Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          width: _railWidth,
          child: Center(
            child: Container(width: 3, color: context.palette.border),
          ),
        ),
        Row(
          children: [
            SizedBox(
              width: _railWidth,
              child: Center(child: marker),
            ),
            if (child != null) ...[
              const SizedBox(width: 8),
              Expanded(child: child),
            ],
          ],
        ),
      ],
    );
  }
}

class _StopOnRail extends StatelessWidget {
  const _StopOnRail({
    required this.stop,
    required this.end,
    required this.onTap,
  });

  final BusStop stop;
  final bool end;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final size = end ? 14.0 : 10.0;
    final onTap = this.onTap;
    final row = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: onTap == null ? 32 : kMinInteractiveDimension,
      ),
      child: _OnRail(
        marker: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: end ? palette.busMarkers.badge : palette.card,
            shape: BoxShape.circle,
            border: Border.all(color: palette.busMarkers.badge, width: 2),
          ),
        ),
        child: Text(
          stop.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            fontWeight: end ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      child: InkWell(onTap: () => onTap(stop.naptanId), child: row),
    );
  }
}

class _CameraOnRail extends StatelessWidget {
  const _CameraOnRail({super.key, required this.camera, this.onTap});

  final TrafficCamera camera;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return _OnRail(
      marker: const SizedBox.shrink(),
      child: HoverLink(
        target: HoveredCamera(camera.cameraId),
        child: TrafficCameraTick(camera: camera, onTap: onTap),
      ),
    );
  }
}

class _BusOnRail extends StatelessWidget {
  const _BusOnRail({
    super.key,
    required this.lineName,
    required this.colour,
    required this.plate,
    required this.stuck,
    required this.together,
  });

  final String lineName;
  final Color colour;
  final String plate;
  final bool stuck;
  final bool together;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fill = stuck ? palette.amber : colour;
    final note = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: palette.amber,
    );
    return Semantics(
      label: [
        'Bus $plate',
        if (stuck) 'stuck',
        if (together) 'together with the next bus',
      ].join(', '),
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 26),
        child: _OnRail(
          marker: Container(
            constraints: const BoxConstraints(minHeight: 20),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.busMarkers.casing, width: 1.5),
            ),
            child: Text(
              lineName,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: stuck ? palette.onAmber : LineColours.textOn(colour),
              ),
            ),
          ),
          child: stuck
              ? Text('Stuck', key: SpacingStrip.stuckKey(plate), style: note)
              : together
              ? Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    key: SpacingStrip.bunchKey(plate),
                    padding: const EdgeInsetsDirectional.only(start: 6),
                    decoration: BoxDecoration(
                      border: BorderDirectional(
                        start: BorderSide(color: palette.amber, width: 2),
                      ),
                    ),
                    child: Text('Together', style: note),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

/// A gap's label beside the rail: "6 min", or "16 min gap" in amber when
/// highlighted.
class _GapOnRail extends StatelessWidget {
  const _GapOnRail({super.key, required this.gap});

  final BusGap gap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final minutes = gapMinutes(gap.time);
    return _OnRail(
      marker: const SizedBox.shrink(),
      child: Text(
        gap.highlighted ? '$minutes min gap' : '$minutes min',
        maxLines: 1,
        style: gap.highlighted
            ? TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.amber,
              )
            : TextStyle(fontSize: 11, color: palette.muted),
      ),
    );
  }
}
