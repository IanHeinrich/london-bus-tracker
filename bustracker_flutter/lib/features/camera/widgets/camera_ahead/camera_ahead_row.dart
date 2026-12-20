import 'package:bustracker_client/bustracker_client.dart' show RouteDirection;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/features/camera/camera_text.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_ahead/camera_ahead_model.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_still/camera_still.dart';
import 'package:bustracker_flutter/ui/common/hover/hover_region.dart';
import 'package:bustracker_flutter/ui/common/hover/hovered.dart';
import 'package:bustracker_flutter/services/traffic_camera_images.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:bustracker_flutter/ui/common/distance_text.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// The Bus sheet's "Camera ahead" row: the nearest working traffic camera
/// on the bus's route within [TrafficCameraService.aheadWithin] ahead of
/// [s], with a thumbnail of its still, how far ahead it is, its name and
/// the still's age. A tap opens it ([onOpen]); with a mouse, the pointer
/// over the row highlights the camera on the map.
///
/// A camera turned away or whose still cannot be had is skipped for the
/// next one ahead, trying at most [tries] ([CameraAheadModel]). The row
/// shows, with its thumbnail loading, as soon as a camera ahead is known
/// from the route's list, so nothing below it jumps when the still comes.
/// With no camera ahead, or the rider's cameras off, there is no row at
/// all.
///
/// For a [stuck] bus the card looks both ways, from
/// [TrafficCameraService.stuckBehind] behind to
/// [TrafficCameraService.stuckAhead] ahead, nearest first, and expands to
/// the still at full width with "Camera 80 m behind" or "Camera 120 m
/// ahead" and the camera's name under it, as the bus may be stuck in what
/// the still shows.
class CameraAheadRow extends StatefulWidget {
  const CameraAheadRow({
    super.key,
    required this.lineId,
    required this.direction,
    required this.s,
    required this.onOpen,
    this.stuck = false,
    this.cameras,
    this.images,
  });

  final String lineId;
  final RouteDirection direction;

  /// Where the bus is along its route, in metres.
  final double s;
  final ValueChanged<String> onOpen;

  /// Whether the bus is stuck: the window changes and the card expands.
  final bool stuck;

  /// The cameras and their stills; the app's own when null.
  final TrafficCameraService? cameras;
  final TrafficCameraImages? images;

  /// How many cameras ahead are tried before giving up.
  static const tries = 3;

  static const rowKey = ValueKey('camera-ahead');

  /// The card in place of [rowKey]'s while the bus is [stuck].
  static const expandedKey = ValueKey('camera-ahead-expanded');

  /// "Camera ahead · 400 m".
  static String title(double metres) =>
      'Camera ahead · ${cameraDistanceText(metres)}';

  @override
  State<CameraAheadRow> createState() => _CameraAheadRowState();
}

class _CameraAheadRowState extends State<CameraAheadRow> {
  late final _model = CameraAheadModel(
    cameras: widget.cameras ?? locator<TrafficCameraService>(),
    images: widget.images ?? locator<TrafficCameraImages>(),
    lineId: widget.lineId,
    direction: widget.direction,
    s: widget.s,
    stuck: widget.stuck,
    tries: CameraAheadRow.tries,
  );

  @override
  void didUpdateWidget(CameraAheadRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _model.update(
      lineId: widget.lineId,
      direction: widget.direction,
      s: widget.s,
      stuck: widget.stuck,
    );
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _model, builder: _row);

  // The row holds its place as soon as a camera ahead is known, its
  // thumbnail loading, so the stops below do not jump when the still
  // comes; only a camera found failing takes it away again.
  Widget _row(BuildContext context, Widget? child) {
    final ahead = _model.ahead;
    if (ahead == null) return const SizedBox.shrink();
    if (widget.stuck) return _expanded(context, ahead);
    final images = _model.images;
    final image = _model.feed?.image;
    return _card(
      context,
      key: CameraAheadRow.rowKey,
      cameraId: ahead.camera.cameraId,
      child: Row(
        children: [
          SizedBox(
            width: 72,
            height: 59,
            child: CameraStill(
              image: image,
              problem: null,
              loading: image == null,
              clock: images.clock,
              ticks: images.seconds,
              compact: true,
              radius: 8,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _titles(
              context,
              title: CameraAheadRow.title(ahead.metres),
              name: ahead.camera.name,
            ),
          ),
          const SizedBox(width: 8),
          CameraAgeText(
            image: image,
            clock: images.clock,
            ticks: images.seconds,
          ),
        ],
      ),
    );
  }

  /// The stuck bus's card: the still at full width, never cropped, with
  /// the title and the camera's name under it.
  Widget _expanded(BuildContext context, CameraAhead ahead) {
    final images = _model.images;
    final image = _model.feed?.image;
    return _card(
      context,
      key: CameraAheadRow.expandedKey,
      cameraId: ahead.camera.cameraId,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CameraStill(
            image: image,
            problem: null,
            loading: image == null,
            clock: images.clock,
            ticks: images.seconds,
            radius: 8,
          ),
          const SizedBox(height: 8),
          _titles(
            context,
            title: stuckCameraTitle(ahead.metres),
            name: ahead.camera.name,
          ),
        ],
      ),
    );
  }

  /// The card around [child], which opens the camera [cameraId] on a tap.
  Widget _card(
    BuildContext context, {
    required Key key,
    required String cameraId,
    required Widget child,
  }) {
    final palette = context.palette;
    return HoverLink(
      target: HoveredCamera(cameraId),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Material(
          key: key,
          color: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: palette.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => widget.onOpen(cameraId),
            child: Padding(padding: const EdgeInsets.all(8), child: child),
          ),
        ),
      ),
    );
  }

  /// The card's [title] over the camera's [name].
  static Widget _titles(
    BuildContext context, {
    required String title,
    required String name,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 2),
      Text(
        tidyCameraName(name),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: context.palette.muted),
      ),
    ],
  );
}
