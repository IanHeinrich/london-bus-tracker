import 'dart:ui' show FontFeature, FrameTiming;

import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// A small readout of frame times in the top-left corner, for checking the
/// map holds 60 fps (`--dart-define=SHOW_FPS=true`, or in stress mode).
///
/// Shows the average build (UI thread) and raster times and the share of
/// frames over the 16.7 ms budget, across the last [window] frames. It
/// updates twice a second at most, so it barely adds frames of its own.
/// Frame timings are reported in profile and release builds; in debug
/// they are not representative.
class FpsOverlay extends StatefulWidget {
  const FpsOverlay({super.key});

  /// How many recent frames the figures cover.
  static const window = 120;

  /// One frame at 60 Hz.
  static const budget = Duration(microseconds: 16667);

  @override
  State<FpsOverlay> createState() => _FpsOverlayState();
}

class _FpsOverlayState extends State<FpsOverlay> {
  final _timings = <FrameTiming>[];
  DateTime _shownAt = DateTime.fromMillisecondsSinceEpoch(0);
  String _readout = 'build – · raster – · slow –';

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }

  void _onTimings(List<FrameTiming> timings) {
    _timings.addAll(timings);
    if (_timings.length > FpsOverlay.window) {
      _timings.removeRange(0, _timings.length - FpsOverlay.window);
    }
    final now = DateTime.now();
    if (now.difference(_shownAt) < const Duration(milliseconds: 500)) return;
    _shownAt = now;
    if (!mounted || _timings.isEmpty) return;

    var build = 0;
    var raster = 0;
    var slow = 0;
    for (final timing in _timings) {
      build += timing.buildDuration.inMicroseconds;
      raster += timing.rasterDuration.inMicroseconds;
      if (timing.buildDuration > FpsOverlay.budget ||
          timing.rasterDuration > FpsOverlay.budget) {
        slow++;
      }
    }
    final n = _timings.length;
    String ms(int micros) => (micros / n / 1000).toStringAsFixed(1);
    setState(() {
      _readout =
          'build ${ms(build)} · raster ${ms(raster)} ms · '
          'slow ${(100 * slow / n).round()}%';
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topLeft,
          child: Container(
            margin: const EdgeInsets.all(4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: palette.card.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              _readout,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 10,
                color: palette.muted,
                decoration: TextDecoration.none,
                fontWeight: FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
