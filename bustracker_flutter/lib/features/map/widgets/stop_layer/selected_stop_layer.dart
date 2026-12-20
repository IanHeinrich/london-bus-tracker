import 'package:bustracker_client/bustracker_client.dart' show BusStop;
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_square.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

/// The focused [stop] on the map, as a square filled in the accent at any
/// zoom; nothing when null. A `FlutterMap` child.
class SelectedStopLayer extends StatelessWidget {
  const SelectedStopLayer({
    super.key,
    required this.stop,
    required this.onTap,
    required this.onHover,
  });

  final BusStop? stop;
  final ValueChanged<String> onTap;

  /// A mouse pointer came into (true) or left (false) the marker.
  final void Function(String naptanId, bool inside) onHover;

  @override
  Widget build(BuildContext context) {
    final stop = this.stop;
    if (stop == null) return const SizedBox.shrink();
    return MarkerLayer(
      markers: [
        StopSquare.marker(
          stop,
          selected: true,
          onTap: () => onTap(stop.naptanId),
          onHover: (inside) => onHover(stop.naptanId, inside),
        ),
      ],
    );
  }
}
