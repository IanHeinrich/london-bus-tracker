import 'package:bustracker_flutter/features/camera/camera_text.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_sheet/camera_sheet_model.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_still/camera_still.dart';
import 'package:bustracker_flutter/ui/common/sheet/map_sheet.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/sheet/sheet_close_button.dart';
import 'package:flutter/material.dart';
import 'package:stacked/stacked.dart';

/// One traffic camera: its name and which way it faces, its still in the
/// shared frame ([CameraStill]) with its age and, when the server has clips on, a Play
/// clip pill, then what else its view text says, where it is on the bus's
/// or route's line it was opened from, and where the images come from.
///
/// The map above, or beside it on a wide window, is centred on the camera
/// with its cone, so where on the road it is shows at a glance.
class CameraSheet extends StackedView<CameraSheetModel> {
  const CameraSheet({super.key, required this.cameraId, this.from});

  final String cameraId;
  final MapFocus? from;

  static const sourceText = cameraSourceText;
  static const playText = 'Play clip';
  static const replayText = 'Replay';
  static const unavailableText = 'Clip unavailable';
  static const playKey = ValueKey('camera-play-clip');

  /// How much of a phone screen of [screen] the sheet covers when it
  /// opens: enough for its handle, header and whole frame and 16 px more,
  /// so the still's age and Play clip show without a drag. The frame is as
  /// wide as the sheet less its padding, at TfL's 352 by 288.
  static double openFraction(Size screen) {
    if (screen.height <= 0) return MapSheet.initialFraction;
    const gap = 12;
    const below = 16;
    final frame =
        (screen.width - 2 * MapSheet.padding) / CameraStill.aspectRatio;
    final fraction =
        (MapSheet.handleSpace + MapSheet.headerHeight + gap + frame + below) /
        screen.height;
    return fraction.clamp(MapSheet.initialFraction, 0.85);
  }

  @override
  Widget builder(
    BuildContext context,
    CameraSheetModel viewModel,
    Widget? child,
  ) {
    final palette = context.palette;
    final detail = viewModel.detail;
    final where = viewModel.where;
    return MapSheet(
      initialSize: openFraction(MediaQuery.sizeOf(context)),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (viewModel.hasBack)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: IconButton(
                  tooltip: 'Back',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: viewModel.back,
                ),
              ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: viewModel.hasBack ? 6 : 0),
                child: MapSheetHeader(
                  title: viewModel.title,
                  subtitle: viewModel.subtitle,
                  onTitleTap: viewModel.showOnMap,
                ),
              ),
            ),
            SheetCloseButton(onClose: viewModel.close, onBack: viewModel.back),
          ],
        ),
        const SizedBox(height: 12),
        CameraStill(
          image: viewModel.image,
          problem: viewModel.problem,
          loading: viewModel.loading,
          clock: viewModel.clock,
          ticks: viewModel.seconds,
          onRetry: viewModel.retry,
          clip: viewModel.clipView,
          clipProgress: viewModel.clipProgress,
          action:
              viewModel.clipsOn &&
                  viewModel.image != null &&
                  viewModel.problem == null &&
                  viewModel.clipStatus != CameraClipStatus.playing
              ? _ClipPill(
                  status: viewModel.clipStatus,
                  onPressed: viewModel.playClip,
                )
              : null,
        ),
        if (detail != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(detail, style: const TextStyle(fontSize: 14)),
          ),
        if (where != null)
          Padding(
            padding: EdgeInsets.only(top: detail == null ? 12 : 4),
            child: Text(
              where,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            sourceText,
            style: TextStyle(fontSize: 11, color: palette.muted),
          ),
        ),
      ],
    );
  }

  @override
  CameraSheetModel viewModelBuilder(BuildContext context) => CameraSheetModel(
    cameraId: cameraId,
    from: from,
    buses: BusPositionsScope.of(context),
  );

  @override
  void onViewModelReady(CameraSheetModel viewModel) => viewModel.onReady();
}

/// The pill at the frame's bottom right: Play clip, a spinner while it
/// loads, Replay once played, or Clip unavailable.
class _ClipPill extends StatelessWidget {
  const _ClipPill({required this.status, required this.onPressed});

  final CameraClipStatus status;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final unavailable = status == CameraClipStatus.unavailable;
    final loading = status == CameraClipStatus.loading;
    final ink = unavailable ? palette.viewfinderMuted : palette.onViewfinder;
    final label = switch (status) {
      CameraClipStatus.played => CameraSheet.replayText,
      CameraClipStatus.unavailable => CameraSheet.unavailableText,
      _ => CameraSheet.playText,
    };
    return Semantics(
      container: true,
      button: !unavailable,
      enabled: !unavailable && !loading,
      label: unavailable
          ? CameraSheet.unavailableText
          : status == CameraClipStatus.played
          ? 'Replay 10 second clip'
          : 'Play 10 second clip',
      excludeSemantics: true,
      child: Material(
        key: CameraSheet.playKey,
        color: palette.viewfinderChip,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: unavailable || loading ? null : onPressed,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.onViewfinder,
                    ),
                  )
                else
                  Icon(
                    unavailable
                        ? Icons.videocam_off_outlined
                        : status == CameraClipStatus.played
                        ? Icons.replay_rounded
                        : Icons.play_arrow_rounded,
                    size: 16,
                    color: ink,
                  ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
