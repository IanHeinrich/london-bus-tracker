import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// The rider's location: an accent dot in a soft halo. Taps pass through
/// to the map.
class LocationDot extends StatelessWidget {
  const LocationDot({super.key, required this.position});

  final LatLng position;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final casing = context.palette.busMarkers.casing;
    return IgnorePointer(
      child: MarkerLayer(
        markers: [
          Marker(
            point: position,
            width: 44,
            height: 44,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: 0.14),
              ),
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent,
                  border: Border.all(color: casing, width: 3),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
