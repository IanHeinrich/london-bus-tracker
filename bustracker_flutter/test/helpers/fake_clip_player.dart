import 'package:bustracker_flutter/services/camera_clip_player.dart';
import 'package:flutter/widgets.dart';

/// The clip player at the app's edge: each clip opened is a [FakeClip]
/// the test plays through. Clips whose URL is in [failing] fail to start,
/// as a missing clip or TfL's placeholder does.
class FakeClipPlayer implements CameraClipPlayer {
  /// Every clip opened, oldest first.
  final clips = <FakeClip>[];

  /// The URLs that fail to load.
  final failing = <Uri>{};

  FakeClip get latest => clips.last;

  @override
  CameraClip open(Uri url) {
    final clip = FakeClip(url, fails: failing.contains(url));
    clips.add(clip);
    return clip;
  }
}

/// One clip: started by the app, then moved on by the test ([advance],
/// [finish], [fail]).
class FakeClip extends ChangeNotifier implements CameraClip {
  FakeClip(this.url, {this.fails = false});

  final Uri url;
  final bool fails;

  bool started = false;
  bool disposed = false;
  double _progress = 0;
  bool _finished = false;
  bool _failed = false;

  static const viewKey = ValueKey('fake-clip-view');

  @override
  Future<void> start() async {
    if (fails) throw StateError('No clip');
    started = true;
  }

  @override
  double get progress => _progress;

  @override
  bool get finished => _finished;

  @override
  bool get failed => _failed;

  /// Plays on to [progress] of the way through.
  void advance(double progress) {
    _progress = progress;
    notifyListeners();
  }

  /// Plays to the end.
  void finish() {
    _progress = 1;
    _finished = true;
    notifyListeners();
  }

  /// Stops part way, as a lost connection does.
  void fail() {
    _failed = true;
    notifyListeners();
  }

  @override
  Widget view() => const SizedBox.expand(key: viewKey);

  @override
  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    super.dispose();
  }
}
