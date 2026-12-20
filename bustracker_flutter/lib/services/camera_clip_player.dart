import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

/// One traffic camera's 10 s clip, played once, muted, with no controls.
/// Listeners are told as it plays ([progress]), ends ([finished]) or
/// fails ([failed]). [dispose] when done.
abstract interface class CameraClip implements Listenable {
  /// Loads the clip and plays it from the start. Throws when it cannot be
  /// loaded or played, as for TfL's placeholder or a missing clip.
  Future<void> start();

  /// How far through the clip it is, from 0 to 1.
  double get progress;

  /// Whether it has played to its end.
  bool get finished;

  /// Whether it stopped with an error part way.
  bool get failed;

  /// The picture, sized to the clip, for a frame to fit.
  Widget view();

  Future<void> dispose();
}

/// Plays traffic-camera clips: the plugin at the app's edge, so tests use a
/// fake and never touch it.
abstract interface class CameraClipPlayer {
  /// A clip of [url], not yet loaded.
  CameraClip open(Uri url);
}

/// [CameraClipPlayer] through `video_player`: ExoPlayer on Android and a
/// `<video>` element (`playsinline`, no controls) on the web.
class VideoCameraClipPlayer implements CameraClipPlayer {
  const VideoCameraClipPlayer();

  @override
  CameraClip open(Uri url) => _VideoClip(
    VideoPlayerController.networkUrl(
      url,
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: true,
        webOptions: const VideoPlayerWebOptions(
          allowContextMenu: false,
          allowRemotePlayback: false,
        ),
      ),
    ),
  );
}

class _VideoClip extends ChangeNotifier implements CameraClip {
  _VideoClip(this._controller);

  final VideoPlayerController _controller;
  bool _finished = false;
  bool _failed = false;
  double _progress = 0;
  bool _disposed = false;

  @override
  double get progress => _progress;

  @override
  bool get finished => _finished;

  @override
  bool get failed => _failed;

  @override
  Future<void> start() async {
    // Each await may outlast the clip: disposed meanwhile, the controller
    // is gone and must not be touched again.
    await _controller.initialize();
    if (_disposed) return;
    if (_controller.value.hasError) {
      throw StateError(_controller.value.errorDescription ?? 'Clip failed');
    }
    await _controller.setVolume(0);
    if (_disposed) return;
    await _controller.setLooping(false);
    if (_disposed) return;
    _controller.addListener(_onValue);
    await _controller.play();
  }

  void _onValue() {
    if (_disposed) return;
    final value = _controller.value;
    if (value.hasError) {
      _failed = true;
      notifyListeners();
      return;
    }
    final total = value.duration.inMilliseconds;
    final at = value.position.inMilliseconds;
    final progress = total <= 0 ? 0.0 : (at / total).clamp(0.0, 1.0);
    final finished =
        value.isCompleted || (total > 0 && at >= total && !value.isPlaying);
    if (progress == _progress && finished == _finished) return;
    _progress = progress;
    _finished = finished;
    notifyListeners();
  }

  @override
  Widget view() {
    final size = _controller.value.size;
    // Before the clip has a size, CIF (352 × 288), the size TfL's clips
    // come in, so the frame does not jump when it loads.
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: size.width > 0 ? size.width : 352,
        height: size.height > 0 ? size.height : 288,
        child: VideoPlayer(_controller),
      ),
    );
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _controller.removeListener(_onValue);
    super.dispose();
    await _controller.dispose();
  }
}
