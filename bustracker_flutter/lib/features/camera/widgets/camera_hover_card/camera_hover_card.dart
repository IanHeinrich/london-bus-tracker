import 'package:bustracker_client/bustracker_client.dart' show TrafficCamera;
import 'package:bustracker_flutter/features/camera/camera_text.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_still/camera_still.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// What the map's hover card shows for a traffic camera: a thumbnail of its
/// still, its name, which way it faces and how old the still is, and where
/// the images come from. No clip.
///
/// The still is watched only while the card is up, which the map shows
/// only once the pointer has rested on the camera.
class TrafficCameraHoverCard extends StatelessWidget {
  const TrafficCameraHoverCard({super.key, required this.camera});

  final TrafficCamera camera;

  static const thumbnail = Size(176, 144);

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final facing = readCameraView(camera.view).facing;
    final facingLabel = facing?.label;
    return CameraFeedBuilder(
      cameraId: camera.cameraId,
      builder: (context, feed, images) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox.fromSize(
            size: thumbnail,
            child: CameraStill(
              image: feed.image,
              problem: feed.problem,
              loading: feed.loading || feed.heldOff,
              clock: images.clock,
              ticks: images.seconds,
              compact: true,
              radius: 8,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: thumbnail.width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tidyCameraName(camera.name),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                CameraAgeText(
                  image: feed.problem == null ? feed.image : null,
                  clock: images.clock,
                  ticks: images.seconds,
                  // "Faces east · 3 min ago": the dot only when an age
                  // follows the facing.
                  prefix: facingLabel == null
                      ? ''
                      : feed.image != null && feed.problem == null
                      ? '$facingLabel · '
                      : facingLabel,
                ),
                const SizedBox(height: 2),
                Text(
                  cameraSourceText,
                  style: TextStyle(fontSize: 11, color: palette.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
