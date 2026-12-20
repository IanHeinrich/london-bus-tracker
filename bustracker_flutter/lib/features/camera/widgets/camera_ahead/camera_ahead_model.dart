import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart' show RouteDirection;
import 'package:bustracker_flutter/features/camera/widgets/camera_still/camera_still.dart';
import 'package:bustracker_flutter/services/traffic_camera_images.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Which camera the Bus sheet's "Camera ahead" row shows: the nearest
/// working one on the bus's route within [TrafficCameraService.aheadWithin]
/// ahead of where the bus is, trying at most [tries], with its still
/// watched while it is the one.
///
/// A camera found turned away or failing is skipped from then on for the
/// next one ahead. The route's cameras are asked for once per line and
/// direction, and again after a failure once [TrafficCameraService] says.
///
/// For a stuck bus the window is [TrafficCameraService.stuckBehind] behind
/// to [TrafficCameraService.stuckAhead] ahead, nearest camera first
/// whichever side: the one that may show why it is not moving can be just
/// behind it.
class CameraAheadModel extends ChangeNotifier {
  CameraAheadModel({
    required TrafficCameraService cameras,
    required TrafficCameraImages images,
    required String lineId,
    required RouteDirection direction,
    required double s,
    bool stuck = false,
    this.tries = 3,
  }) : _cameras = cameras,
       _images = images {
    _cameras.addListener(_onCamerasChanged);
    update(lineId: lineId, direction: direction, s: s, stuck: stuck);
  }

  final TrafficCameraService _cameras;
  final TrafficCameraImages _images;
  final int tries;

  late String _lineId;
  late RouteDirection _direction;
  late double _s;
  bool _stuck = false;

  final _skipped = <String>{};
  CameraImageFeed? _feed;
  (String, RouteDirection)? _asked;
  bool _watchDue = false;
  bool _disposed = false;

  TrafficCameraImages get images => _images;

  /// The camera ahead to show, while it is not found failing; null for no
  /// row.
  CameraAhead? get ahead {
    final ahead = _candidate();
    final feed = this.feed;
    if (ahead == null || (feed != null && _failing(feed))) return null;
    return ahead;
  }

  /// [ahead]'s still, once it is being watched.
  CameraImageFeed? get feed {
    final feed = _feed;
    return feed != null && feed.cameraId == _candidate()?.camera.cameraId
        ? feed
        : null;
  }

  /// Takes where the bus is now. Tells no listeners: it comes from the
  /// row's own rebuild.
  void update({
    required String lineId,
    required RouteDirection direction,
    required double s,
    bool stuck = false,
  }) {
    _lineId = lineId;
    _direction = direction;
    _s = s;
    _stuck = stuck;
    final route = (lineId.toLowerCase(), direction);
    if (route != _asked) {
      _asked = route;
      _skipped.clear();
      unawaited(_cameras.alongRoute(lineId, direction));
    }
    _syncFeed();
  }

  CameraAhead? _candidate() {
    if (!_cameras.shown) return null;
    for (final candidate in _window().take(tries)) {
      if (!_skipped.contains(candidate.camera.cameraId)) return candidate;
    }
    return null;
  }

  /// The cameras in the window, in the order to try them.
  List<CameraAhead> _window() {
    if (!_stuck) return _cameras.aheadOf(_lineId, _direction, _s);
    return _cameras.aheadOf(
      _lineId,
      _direction,
      _s,
      within: TrafficCameraService.stuckAhead,
      behind: TrafficCameraService.stuckBehind,
    )..sort((a, b) => a.metres.abs().compareTo(b.metres.abs()));
  }

  bool _failing(CameraImageFeed feed) =>
      feed.problem != null ||
      CameraAge.isTooOld(feed.image?.age(_images.clock));

  void _onCamerasChanged() {
    if (!_cameras.answeredAlongRoute(_lineId, _direction)) {
      unawaited(_cameras.alongRoute(_lineId, _direction));
    }
    _changed();
  }

  void _changed() {
    notifyListeners();
    _syncFeed();
  }

  /// Watches the wanted camera's still after the frame, at most once a
  /// frame: watching may tell its listeners at once, which must not
  /// happen while the row builds.
  void _syncFeed() {
    if (_watchDue || _candidate()?.camera.cameraId == _feed?.cameraId) return;
    _watchDue = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _watchDue = false;
        if (_disposed) return;
        _watch(_candidate()?.camera.cameraId);
        final feed = _feed;
        if (feed != null && _failing(feed)) _skipped.add(feed.cameraId);
        _changed();
      })
      ..ensureVisualUpdate();
  }

  void _watch(String? cameraId) {
    final feed = _feed;
    if (feed?.cameraId == cameraId) return;
    if (feed != null) {
      feed
        ..removeListener(_onFeed)
        ..close();
    }
    _feed = cameraId == null
        ? null
        : (_images.watch(cameraId)..addListener(_onFeed));
  }

  void _onFeed() {
    final feed = _feed;
    if (feed == null || _disposed) return;
    if (_failing(feed)) _skipped.add(feed.cameraId);
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    _cameras.removeListener(_onCamerasChanged);
    _watch(null);
    super.dispose();
  }
}
