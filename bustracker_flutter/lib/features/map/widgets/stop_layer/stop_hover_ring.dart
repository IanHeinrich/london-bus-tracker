import 'package:bustracker_client/bustracker_client.dart' show BusStop;
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// A ring round the stop a mouse pointer is over, in a list or on the map
/// ([stop]), wherever [stopOf] finds it drawn; nothing for a stop the map
/// does not show. The ring pulses outward [pulses] times as it comes, then
/// stays. A `FlutterMap` child that rebuilds only when [stop] changes, and
/// takes no taps.
class StopHoverRing extends StatelessWidget {
  const StopHoverRing({super.key, required this.stop, required this.stopOf});

  final ValueListenable<String?> stop;
  final BusStop? Function(String naptanId) stopOf;

  /// The ring's radius, round the largest stop marker, in logical pixels.
  static const radius = 16.0;

  /// How far out the pulse goes past [radius].
  static const pulseReach = 14.0;

  static const pulseDuration = Duration(milliseconds: 900);
  static const pulses = 2;

  static Key keyFor(String naptanId) => ValueKey('stop-hover:$naptanId');

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: stop,
      builder: (context, naptanId, _) {
        final found = naptanId == null ? null : stopOf(naptanId);
        if (found == null) return const SizedBox.shrink();
        const side = 2 * (radius + pulseReach + 2);
        return MarkerLayer(
          markers: [
            Marker(
              key: keyFor(found.naptanId),
              point: LatLng(found.lat, found.lon),
              width: side,
              height: side,
              child: IgnorePointer(
                child: _PulseRing(key: ValueKey(found.naptanId)),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PulseRing extends StatefulWidget {
  const _PulseRing({super.key});

  @override
  State<_PulseRing> createState() => _PulseRingState();
}

class _PulseRingState extends State<_PulseRing>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: StopHoverRing.pulseDuration,
  )..repeat(count: StopHoverRing.pulses);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RingPainter(
        pulse: _pulse,
        colour: context.palette.busMarkers.accent,
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.pulse, required this.colour})
    : super(repaint: pulse);

  final Animation<double> pulse;
  final Color colour;

  final _ring = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke;
  final _halo = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    const radius = StopHoverRing.radius;
    _halo.color = colour.withValues(alpha: 0.16);
    canvas.drawCircle(centre, radius, _halo);
    _ring
      ..color = colour
      ..strokeWidth = 2.5;
    canvas.drawCircle(centre, radius, _ring);
    final t = pulse.value;
    if (t <= 0 || t >= 1) return;
    _ring
      ..color = colour.withValues(alpha: 0.5 * (1 - t))
      ..strokeWidth = 2;
    canvas.drawCircle(centre, radius + StopHoverRing.pulseReach * t, _ring);
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.pulse != pulse || oldDelegate.colour != colour;
}
