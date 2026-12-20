import 'package:bustracker_client/bustracker_client.dart' show TrafficCamera;
import 'package:bustracker_flutter/features/camera/camera_text.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// A traffic camera's tick beside a route's rail, between the stops it
/// lies between: a small muted camera glyph, the camera's name and which
/// way it faces when known, quieter than a stop's row and with no dot on
/// the rail, so it never reads as a stop. A tap opens the camera ([onTap]).
class TrafficCameraTick extends StatelessWidget {
  const TrafficCameraTick({super.key, required this.camera, this.onTap});

  final TrafficCamera camera;
  final VoidCallback? onTap;

  static const glyph = 12.0;

  /// The least height of a tick that cannot be tapped; one that can is at
  /// least a tap target's.
  static const height = 32.0;

  @override
  Widget build(BuildContext context) {
    final muted = context.palette.muted;
    final name = tidyCameraName(camera.name);
    final facing = readCameraView(camera.view).facing;
    final words = facing == null ? name : '$name · faces ${facing.words}';
    final onTap = this.onTap;
    final row = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: onTap == null ? height : kMinInteractiveDimension,
      ),
      child: Row(
        children: [
          Icon(Icons.videocam_rounded, size: glyph, color: muted),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              words,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: onTap != null,
      label: 'Traffic camera, $words',
      excludeSemantics: true,
      child: onTap == null ? row : InkWell(onTap: onTap, child: row),
    );
  }
}
