import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart' show MonotonicClock;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/features/camera/camera_text.dart';
import 'package:bustracker_flutter/services/camera_clip_player.dart';
import 'package:bustracker_flutter/services/traffic_camera_images.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/network_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/distance_text.dart';
import 'package:bustracker_flutter/ui/common/sheet/focus_sheet_model.dart';
import 'package:flutter/foundation.dart' show Listenable, debugPrint;
import 'package:flutter/widgets.dart' show Widget;

/// Where a camera's clip is up to.
enum CameraClipStatus {
  /// Not played yet: the pill offers it.
  idle,

  /// Loading: the pill shows a spinner.
  loading,

  /// Playing in the frame.
  playing,

  /// Played to its end: the pill offers it again.
  played,

  /// It could not be had: the pill says so, for this camera.
  unavailable,
}

/// One traffic camera: its name and facing, its still watched from
/// [TrafficCameraImages] while the sheet is open, its 10 s clip when the
/// server has clips on, and, opened from a bus or a route ([from]), where
/// it is on that line.
///
/// One clip plays at a time, muted, once, and is let go of when it ends or
/// the sheet closes.
class CameraSheetModel extends FocusSheetModel<CameraFocus> {
  CameraSheetModel({
    required this.cameraId,
    this.from,
    TrafficCameraService? cameras,
    TrafficCameraImages? images,
    CameraClipPlayer? clips,
    super.focus,
    LiveService? live,
    NetworkService? network,
    BusPositionsProvider? buses,
  }) : _cameras = cameras ?? locator<TrafficCameraService>(),
       _images = images ?? locator<TrafficCameraImages>(),
       _clips = clips ?? locator<CameraClipPlayer>(),
       _live = live ?? locator<LiveService>(),
       _network = network ?? locator<NetworkService>(),
       _buses = buses;

  final String cameraId;

  /// The bus or route the camera was opened from, or null.
  final MapFocus? from;

  final TrafficCameraService _cameras;
  final TrafficCameraImages _images;
  final CameraClipPlayer _clips;
  final LiveService _live;
  final NetworkService _network;

  /// The buses the map draws, to say where the bus it was opened from is
  /// drawn now.
  final BusPositionsProvider? _buses;

  CameraImageFeed? _feed;
  CameraClip? _clip;
  CameraClipStatus _clipStatus = CameraClipStatus.idle;
  StreamSubscription<LiveUpdate>? _liveUpdates;
  String? _terminus;
  String? _where;

  @override
  CameraFocus get self => CameraFocus(cameraId, from: from);

  /// The camera, once the list has it.
  TrafficCamera? get camera => _cameras.byId(cameraId);

  CameraView get _view => readCameraView(camera?.view);

  /// "Oxford St / Orchard St", or a plain title until the list has it.
  String get title {
    final camera = this.camera;
    return camera == null ? 'Traffic camera' : tidyCameraName(camera.name);
  }

  /// "Traffic camera · Faces east".
  String get subtitle {
    final facing = _view.facing;
    return facing == null
        ? 'Traffic camera'
        : 'Traffic camera · ${facing.label}';
  }

  /// What else the view text says, "A10 towards Shoreditch", or null.
  String? get detail => _view.detail;

  /// "On the 73 · 400 m ahead of the bus" from a bus, "On the 73 towards
  /// Stoke Newington" from a route, or null.
  String? get where => _where;

  /// Whether it was opened from a bus or route, which back returns to.
  bool get hasBack => from is BusFocus || from is RouteFocus;

  CameraImage? get image => _feed?.image;
  CameraImageProblem? get problem => _feed?.problem;
  bool get loading => (_feed?.loading ?? true) || (_feed?.heldOff ?? false);
  MonotonicClock get clock => _images.clock;
  Listenable get seconds => _images.seconds;

  /// Whether the server has clips on, so the sheet offers one.
  bool get clipsOn => _cameras.clipsBaseUrl != null;

  CameraClipStatus get clipStatus => _clipStatus;

  /// The clip playing, its picture and how far through it is.
  Widget? get clipView =>
      _clipStatus == CameraClipStatus.playing ? _clip?.view() : null;

  double? get clipProgress =>
      _clipStatus == CameraClipStatus.playing ? _clip?.progress : null;

  void onReady() {
    _feed = _images.watch(cameraId)..addListener(notifyListeners);
    _cameras.addListener(_onCamerasChanged);
    unawaited(_cameras.load());
    switch (from) {
      case BusFocus():
        _liveUpdates = _live.updates.listen((_) => _updateWhere());
        // The drawn bus moves on between messages.
        seconds.addListener(_updateWhere);
        _updateWhere();
      case RouteFocus(:final lineId, :final direction):
        unawaited(_loadTerminus(lineId, direction));
        _updateWhere();
      default:
        break;
    }
  }

  void _onCamerasChanged() {
    _updateWhere(notify: false);
    notifyListeners();
  }

  Future<void> _loadTerminus(String lineId, RouteDirection direction) async {
    final RouteStops? stops;
    try {
      stops = await _network.routeStops(lineId, direction);
    } on Object {
      return;
    }
    if (disposed || stops == null) return;
    _terminus = shortStopName(stops.terminusName);
    _updateWhere();
  }

  /// Works out [where] again, rebuilding if it changed.
  void _updateWhere({bool notify = true}) {
    if (disposed) return;
    final where = switch (from) {
      BusFocus(:final plate) => _whereFromBus(plate),
      RouteFocus(:final lineId) => switch (_terminus) {
        final terminus? => 'On the ${lineId.toUpperCase()} towards $terminus',
        null => 'On the ${lineId.toUpperCase()}',
      },
      _ => null,
    };
    if (where == _where) return;
    _where = where;
    if (notify) notifyListeners();
  }

  /// Where the camera is from the bus [plate]: ahead of where the map draws
  /// it now, or of its fix before it is drawn on its route.
  String? _whereFromBus(String plate) {
    final vehicle = _live.vehicles[plate];
    if (vehicle == null) return null;
    final line = 'On the ${vehicle.lineId.toUpperCase()}';
    final direction = vehicle.direction;
    if (direction == null) return line;
    final s = _buses?.drawnAlong(plate, vehicle.lineId, direction) ?? vehicle.s;
    if (s == null) return line;
    if (!_cameras.answeredAlongRoute(vehicle.lineId, direction)) {
      unawaited(_cameras.alongRoute(vehicle.lineId, direction));
      return line;
    }
    // A stuck bus's card offers cameras just behind it too.
    final stuck = vehicle.flags.contains(LiveVehicleFlag.stuck);
    for (final ahead in _cameras.aheadOf(
      vehicle.lineId,
      direction,
      s,
      within: double.infinity,
      behind: stuck
          ? TrafficCameraService.stuckBehind
          : TrafficCameraService.aheadBehind,
    )) {
      if (ahead.camera.cameraId == cameraId) {
        return ahead.metres < 0
            ? '$line · ${cameraDistanceText(-ahead.metres)} behind the bus'
            : '$line · ${cameraDistanceText(ahead.metres)} ahead of the bus';
      }
    }
    return line;
  }

  void retry() => _feed?.retry();

  /// Plays the clip in the frame, muted, once; again once played.
  Future<void> playClip() async {
    final base = _cameras.clipsBaseUrl;
    if (base == null ||
        _clipStatus == CameraClipStatus.loading ||
        _clipStatus == CameraClipStatus.playing ||
        _clipStatus == CameraClipStatus.unavailable) {
      return;
    }
    final root = base.endsWith('/') ? base : '$base/';
    final clip = _clip = _clips.open(Uri.parse('${root}cams/$cameraId.mp4'));
    _clipStatus = CameraClipStatus.loading;
    notifyListeners();
    try {
      await clip.start();
    } on Object catch (error) {
      debugPrint('Cameras: the clip of $cameraId failed: $error');
      if (!identical(_clip, clip) || disposed) return;
      _clip = null;
      unawaited(clip.dispose());
      _clipStatus = CameraClipStatus.unavailable;
      notifyListeners();
      return;
    }
    if (!identical(_clip, clip) || disposed) {
      unawaited(clip.dispose());
      return;
    }
    clip.addListener(_onClip);
    _clipStatus = CameraClipStatus.playing;
    notifyListeners();
  }

  void _onClip() {
    final clip = _clip;
    if (clip == null || disposed) return;
    if (clip.failed) {
      _clipStatus = CameraClipStatus.unavailable;
    } else if (clip.finished) {
      _clipStatus = CameraClipStatus.played;
    } else {
      notifyListeners();
      return;
    }
    // Let go of it once it has finished telling its listeners.
    _clip = null;
    clip.removeListener(_onClip);
    scheduleMicrotask(clip.dispose);
    notifyListeners();
  }

  @override
  void dispose() {
    _cameras.removeListener(_onCamerasChanged);
    unawaited(_liveUpdates?.cancel());
    if (from is BusFocus) seconds.removeListener(_updateWhere);
    _feed
      ?..removeListener(notifyListeners)
      ..close();
    final clip = _clip;
    if (clip != null) {
      _clip = null;
      clip.removeListener(_onClip);
      unawaited(clip.dispose());
    }
    super.dispose();
  }
}
