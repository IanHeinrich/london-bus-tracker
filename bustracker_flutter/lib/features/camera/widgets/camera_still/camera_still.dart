import 'package:bustracker_core/bustracker_core.dart' show MonotonicClock;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/traffic_camera_images.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/freshness_label.dart';
import 'package:flutter/material.dart';

/// How a camera still's age reads: "Just now", "3 min ago", and past
/// [oldAfter] in amber; past [unavailableAfter] it is not shown at all.
abstract final class CameraAge {
  /// Past this a still is old: its age turns amber.
  static const oldAfter = Duration(minutes: 10);

  /// Past this a still is treated as unavailable.
  static const unavailableAfter = Duration(minutes: 60);

  /// "Just now", "3 min ago", or "Age unknown" when the server did not
  /// say.
  static String words(Duration? age) {
    if (age == null) return 'Age unknown';
    if (age.inMinutes < 1) return 'Just now';
    return '${age.inMinutes} min ago';
  }

  /// The words for a screen reader: "3 minutes old".
  static String spoken(Duration? age) {
    if (age == null) return 'of unknown age';
    final minutes = age.inMinutes;
    if (minutes < 1) return 'less than a minute old';
    return minutes == 1 ? '1 minute old' : '$minutes minutes old';
  }

  static bool isOld(Duration? age) => age != null && age > oldAfter;

  static bool isTooOld(Duration? age) => age != null && age > unavailableAfter;
}

/// A traffic camera's picture in its frame: never cropped, on the dark
/// viewfinder ground so letterboxing looks deliberate, at TfL's 352 by 288.
///
/// Over it, 8 px in from the edges: the still's age at the bottom left
/// (amber past [CameraAge.oldAfter]) and [action], such as the clip's
/// pill, at the bottom right. Without a still, a state in the middle:
/// a spinner while [loading], "Camera turned away right now" for TfL's
/// placeholder, "Image unavailable right now" for anything else or a
/// still past [CameraAge.unavailableAfter], with Try again ([onRetry]).
/// While loading with a still, a small spinner sits over it.
///
/// [clip], when playing, takes the still's place in the same frame, its
/// age chip saying "Clip", with a 2 px line along the bottom at
/// [clipProgress].
///
/// [compact], for thumbnails, has no age chip, no words and no Try again.
/// The age counts on [clock], rechecked on each of [ticks].
class CameraStill extends StatefulWidget {
  const CameraStill({
    super.key,
    required this.image,
    required this.problem,
    required this.loading,
    required this.clock,
    required this.ticks,
    this.onRetry,
    this.action,
    this.clip,
    this.clipProgress,
    this.compact = false,
    this.radius = 12,
  });

  static const aspectRatio = 352 / 288;

  /// The share of the frame's height TfL's caption bar takes at its
  /// bottom, which the overlays keep clear of: 18 px of 288.
  static const captionBar = 18 / 288;

  final CameraImage? image;
  final CameraImageProblem? problem;
  final bool loading;
  final MonotonicClock clock;
  final Listenable ticks;
  final VoidCallback? onRetry;
  final Widget? action;
  final Widget? clip;
  final double? clipProgress;
  final bool compact;
  final double radius;

  static const turnedAwayText = 'Camera turned away right now';
  static const unavailableText = 'Image unavailable right now';
  static const retryText = 'Try again';
  static const clipText = 'Clip';

  @override
  State<CameraStill> createState() => _CameraStillState();
}

/// Ticks on the still's age: its words and whether it is old or too old.
class _CameraStillState
    extends TickingWordsState<CameraStill, (String, bool, bool)> {
  @override
  Listenable get ticks => widget.ticks;

  @override
  bool get ticking => widget.image != null;

  @override
  (String, bool, bool) words() => _state(_age());

  Duration? _age() => widget.image?.age(widget.clock);

  (String, bool, bool) _state(Duration? age) =>
      (CameraAge.words(age), CameraAge.isOld(age), CameraAge.isTooOld(age));

  @override
  Widget build(BuildContext context) {
    final age = _age();
    final shown = this.shown = _state(age);
    final tooOld = shown.$3;
    final image = tooOld ? null : widget.image;
    final problem = tooOld
        ? CameraImageProblem.unavailable
        : (image == null ? widget.problem : null);
    final inset = widget.compact ? 4.0 : 8.0;
    final label = image != null
        ? 'Traffic camera image, ${CameraAge.spoken(age)}'
        : switch (problem) {
            CameraImageProblem.turnedAway => CameraStill.turnedAwayText,
            CameraImageProblem.unavailable => CameraStill.unavailableText,
            null => 'Traffic camera image loading',
          };
    return AspectRatio(
      aspectRatio: CameraStill.aspectRatio,
      child: LayoutBuilder(
        builder: (context, constraints) => _frame(
          context,
          lift: inset + constraints.maxHeight * CameraStill.captionBar,
          inset: inset,
          image: image,
          problem: problem,
          label: label,
          shown: shown,
        ),
      ),
    );
  }

  Widget _frame(
    BuildContext context, {
    required double lift,
    required double inset,
    required CameraImage? image,
    required CameraImageProblem? problem,
    required String label,
    required (String, bool, bool) shown,
  }) {
    final palette = context.palette;
    final compact = widget.compact;
    final clip = widget.clip;
    final progress = widget.clipProgress;
    final action = widget.action;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: ColoredBox(
        color: palette.viewfinder,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              container: true,
              image: true,
              label: label,
              child: image == null
                  ? const SizedBox.expand()
                  : Image.memory(
                      image.bytes,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      excludeFromSemantics: true,
                      errorBuilder: (context, error, stack) =>
                          const SizedBox.expand(),
                    ),
            ),
            ?clip,
            if (clip == null && problem != null)
              _Problem(
                problem: problem,
                compact: compact,
                onRetry: problem == CameraImageProblem.unavailable
                    ? widget.onRetry
                    : null,
              )
            else if (clip == null && widget.loading)
              Center(
                child: SizedBox.square(
                  dimension: compact ? 16 : 24,
                  child: CircularProgressIndicator(
                    strokeWidth: compact ? 2 : 2.5,
                    color: palette.onViewfinder.withValues(alpha: 0.7),
                  ),
                ),
              ),
            // A clip is the same moment as the still: it says so, not
            // "Live".
            if (!compact && image != null)
              Positioned(
                left: inset,
                bottom: lift,
                child: _AgeChip(
                  words: clip == null
                      ? shown.$1
                      : '${CameraStill.clipText} · ${shown.$1}',
                  old: shown.$2,
                ),
              ),
            if (action != null)
              Positioned(right: inset, bottom: lift, child: action),
            if (progress != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 2,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: progress.clamp(0.0, 1.0),
                    heightFactor: 1,
                    child: ColoredBox(color: palette.onViewfinder),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AgeChip extends StatelessWidget {
  const _AgeChip({required this.words, required this.old});

  final String words;
  final bool old;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: old ? palette.amber : palette.viewfinderChip,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          child: Text(
            words,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: old ? palette.onAmber : palette.onViewfinder,
            ),
          ),
        ),
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.problem, required this.compact, this.onRetry});

  final CameraImageProblem problem;
  final bool compact;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final icon = Icon(
      problem == CameraImageProblem.turnedAway
          ? Icons.videocam_off_outlined
          : Icons.image_not_supported_outlined,
      size: compact ? 18 : 28,
      color: palette.viewfinderMuted,
    );
    if (compact) return Center(child: ExcludeSemantics(child: icon));
    final onRetry = this.onRetry;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(height: 6),
            Text(
              problem == CameraImageProblem.turnedAway
                  ? CameraStill.turnedAwayText
                  : CameraStill.unavailableText,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: palette.viewfinderMuted),
            ),
            if (onRetry != null)
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: palette.onViewfinder,
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text(CameraStill.retryText),
              ),
          ],
        ),
      ),
    );
  }
}

/// Builds with the still of the camera [cameraId], watched from
/// [TrafficCameraImages] while this is shown, rebuilding as it changes.
class CameraFeedBuilder extends StatefulWidget {
  const CameraFeedBuilder({
    super.key,
    required this.cameraId,
    required this.builder,
    this.images,
  });

  final String cameraId;
  final Widget Function(
    BuildContext context,
    CameraImageFeed feed,
    TrafficCameraImages images,
  )
  builder;

  /// The stills; the app's own when null.
  final TrafficCameraImages? images;

  @override
  State<CameraFeedBuilder> createState() => _CameraFeedBuilderState();
}

class _CameraFeedBuilderState extends State<CameraFeedBuilder> {
  late TrafficCameraImages _images;
  late CameraImageFeed _feed;

  @override
  void initState() {
    super.initState();
    _images = widget.images ?? locator<TrafficCameraImages>();
    _feed = _images.watch(widget.cameraId)..addListener(_changed);
  }

  @override
  void didUpdateWidget(CameraFeedBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cameraId == widget.cameraId) return;
    _feed
      ..removeListener(_changed)
      ..close();
    _feed = _images.watch(widget.cameraId)..addListener(_changed);
  }

  @override
  void dispose() {
    _feed
      ..removeListener(_changed)
      ..close();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _feed, _images);
}

/// A still's age as words, "3 min ago", in amber past
/// [CameraAge.oldAfter], rechecked on each of [ticks]; nothing without
/// a still.
class CameraAgeText extends StatelessWidget {
  const CameraAgeText({
    super.key,
    required this.image,
    required this.clock,
    required this.ticks,
    this.prefix = '',
    this.fontSize = 12,
  });

  final CameraImage? image;
  final MonotonicClock clock;
  final Listenable ticks;

  /// Words before the age, such as "Faces east · ".
  final String prefix;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final image = this.image;
    final palette = context.palette;
    return ListenableBuilder(
      listenable: ticks,
      builder: (context, _) {
        final age = image?.age(clock);
        final old = CameraAge.isOld(age);
        return Text.rich(
          TextSpan(
            children: [
              if (prefix.isNotEmpty) TextSpan(text: prefix),
              if (image != null)
                TextSpan(
                  text: CameraAge.words(age),
                  style: old
                      ? TextStyle(
                          color: palette.amber,
                          fontWeight: FontWeight.w600,
                        )
                      : null,
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: fontSize, color: palette.muted),
        );
      },
    );
  }
}
