/// The thresholds a [DisplayTrack] and a [ClockSkew] work to.
///
/// The defaults are reasoned from the feed, not tuned, except where one
/// says it was fit to a replay: fixes arrive about every 45 s and about
/// 18 s late, the server sends deltas every 15 s poll, and its speed is a
/// smoothed average (Kalman q 0.02).
class DisplayTuning {
  /// Creates tuning; every argument defaults to the documented value.
  const DisplayTuning({
    this.maxExtrapolation = const Duration(seconds: 120),
    this.movingSpeedFactor = 1.3,
    this.stopDwell = const Duration(seconds: 15),
    this.stopEase = const Duration(seconds: 3),
    this.atStopRadiusMetres = 20,
    this.blendDuration = const Duration(milliseconds: 2500),
    this.fadeDuration = const Duration(milliseconds: 300),
    this.largeBackwardsMetres = 300,
    this.largeForwardMetres = 500,
    this.holdJoinMetres = 5,
    this.maxHold = const Duration(seconds: 8),
    this.negligibleBehindMetres = 15,
    this.maxGlideMetres = 500,
    this.maxUnseenGap = const Duration(seconds: 1),
    this.catchUpMin = const Duration(milliseconds: 600),
    this.catchUpMax = const Duration(milliseconds: 1500),
    this.catchUpMetresForMax = 3000,
    this.recalibrationGap = const Duration(seconds: 90),
    this.recalibrationPulse = const Duration(milliseconds: 800),
    this.clockWindow = const Duration(minutes: 2),
    this.clockSlewUpRate = 0.1,
    this.clockSlewDownRate = 0.01,
    this.clockStepAhead = const Duration(seconds: 5),
  }) : assert(movingSpeedFactor > 0),
       assert(atStopRadiusMetres >= 0),
       assert(largeBackwardsMetres >= 0),
       assert(largeForwardMetres >= 0),
       assert(holdJoinMetres >= 0),
       assert(negligibleBehindMetres >= 0),
       assert(maxGlideMetres >= 0),
       assert(catchUpMetresForMax > 0),
       assert(clockSlewUpRate > 0 && clockSlewUpRate < 1),
       assert(clockSlewDownRate > 0 && clockSlewDownRate < 1);

  /// How far past an update's recorded time the bus is extrapolated along
  /// its line; after that it holds, and the app can show it as stale.
  ///
  /// Default 120 s. A fix is about 18 s old when the server first sees it
  /// and 90% follow the last within 60 s, so with a 15 s poll a fresh one
  /// is normally in hand within about 95 s. The server flags a bus stale at
  /// 90 s, before this cap, and its own estimator caps at 300 s; drawing a
  /// bus moving on a guess for longer than two minutes invents progress.
  final Duration maxExtrapolation;

  /// How much faster than the server's speed `v` a bus is extrapolated
  /// between the stops it is given, when it is given its line's stops.
  /// Without stops it runs at `v`, unscaled.
  ///
  /// Default 1.3. `v` is a smoothed average (Kalman q 0.02) that takes in
  /// the time spent standing at stops, so on a route 73 replay a moving bus
  /// ran at 1.3-1.5 times it and the drawn bus fell a median 50-60 m short
  /// of the next fix. With [stopDwell] this cut the median correction at
  /// the phone from 62 m to 48 m. Fit on only 140 samples: re-tune on a
  /// week of captured data.
  final double movingSpeedFactor;

  /// How long the extrapolated bus pauses at each stop it reaches, when it
  /// is given its line's stops, before it carries on at
  /// [movingSpeedFactor] times `v`. A bus within [atStopRadiusMetres] of a
  /// stop at its update is taken to have started this pause at the update's
  /// recorded time.
  ///
  /// Default 15 s. Without a pause the extrapolation overshot a stopped bus
  /// by about 90 m, which then held or faded; pausing for good at the next
  /// stop measured worse, a median 78 m behind, so the pause is bounded.
  /// Fit with [movingSpeedFactor] on the same 140 samples: re-tune them
  /// together.
  final Duration stopDwell;

  /// How long the extrapolated bus takes to slow to a stand at a stop, and
  /// to get back up to speed after its [stopDwell], when it is given its
  /// line's stops: a constant deceleration, and a constant acceleration.
  ///
  /// Each ease is centred on the moment the unsmoothed model (stopping and
  /// starting instantly) arrives or departs, and covers the same distance
  /// in the same time, so the two trajectories agree outside those windows:
  /// the bus reaches the stop half this later and leaves half this earlier,
  /// standing still for [stopDwell] less this, and the timing fitted for
  /// [movingSpeedFactor] and [stopDwell] is unchanged. Within a window the
  /// eased bus is at most an eighth of this times its speed behind. An
  /// ease is shortened to fit a shorter [stopDwell], and to half the time
  /// between stops closer together than the easing needs.
  ///
  /// Default 3 s, chosen by eye rather than measured: about 20 m to slow
  /// from 13 m/s, and never more than about 5 m from the fitted model.
  final Duration stopEase;

  /// A bus whose update puts it within this many metres of a stop, either
  /// side, is taken to be standing at it: it pauses there for what is left
  /// of [stopDwell], counted from the update's recorded time, rather than
  /// running on to it and pausing again.
  ///
  /// Default 20 m, reasoned rather than measured: a little over GPS's p90
  /// 17 m from the line, so a bus standing at a stop is caught despite the
  /// noise in its fix.
  final double atStopRadiusMetres;

  /// How long a correction takes to ease the drawn bus onto a new
  /// trajectory, and a glide in two dimensions to reach a new position. A
  /// correction behind whose trajectory passes the drawn position within
  /// this eases too; one further behind holds.
  ///
  /// Default 2.5 s: long enough to read as motion rather than a jump, and
  /// short against the 15 s between updates, so a correction is done well
  /// before the next arrives.
  final Duration blendDuration;

  /// How long each half of a discontinuity fade takes: the bus fades out
  /// where it was over this, then fades in at its new place over this. A
  /// bus appearing for the first time only fades in. A large correction
  /// along the same line and direction slides instead (see [catchUpMin]).
  ///
  /// Default 0.3 s, so 0.6 s in all: long enough to read as a deliberate
  /// fade, short enough that the bus is not lost from view.
  final Duration fadeDuration;

  /// A correction further than this many metres behind the drawn position,
  /// on the same line and direction, always slides back to it along the
  /// line (see [catchUpMin]) instead of holding.
  ///
  /// Default 300 m: about a minute of travel at a typical 5 m/s London bus
  /// speed. GPS sits a median 6 m (p90 17 m) from the line, so only
  /// extrapolation past a stop or a matching change gets near this. Most
  /// corrections behind fade well before it, by [maxHold].
  final double largeBackwardsMetres;

  /// A correction further than this many metres ahead of the drawn position,
  /// on the same line and direction, slides forward to it along the line
  /// (see [catchUpMin]) instead of easing over [blendDuration].
  ///
  /// Default 500 m. The backtest's along-line error at the next fix is a
  /// median 68 m, p90 156 m; a jump several times that means a gap in the
  /// feed or a matching change, and easing 500 m in [blendDuration] would
  /// already race the bus along at around 300 m/s at its fastest.
  final double largeForwardMetres;

  /// When a held bus starts moving again, it eases from standstill to the
  /// new trajectory's speed over the last this-many metres the trajectory
  /// covers before it reaches the held position, and as many after.
  ///
  /// Default 5 m: about 2 s of ramp at 5 m/s, and never more than a quarter
  /// of this (1.25 m) ahead of where the bus would otherwise be drawn.
  final double holdJoinMetres;

  /// The longest a correction behind may hold the bus still: one whose
  /// trajectory will not pass the drawn position within this (it is
  /// stopped, slow, or capped by [maxExtrapolation] short of it) fades
  /// instead, unless it is within [negligibleBehindMetres].
  ///
  /// Default 8 s: long enough to absorb a typical overshoot (a 40 m
  /// correction at 5 m/s), short enough that a frozen bus does not read as
  /// broken. Corrections ahead never hold.
  final Duration maxHold;

  /// A correction behind by no more than this many metres holds the bus
  /// for however long it takes, never fading.
  ///
  /// Default 15 m, under GPS's p90 17 m from the line: a bus standing at a
  /// stop jitters by this much from fix to fix, and drawing it that far
  /// ahead is within the noise, where fading on every fix would flicker.
  final double negligibleBehindMetres;

  /// A move in two dimensions (off route, or between off route and on route)
  /// further than this many metres fades instead of gliding.
  ///
  /// Default 500 m. A diverted bus at 10 m/s covers about 450 m between
  /// fixes 45 s apart, which should still read as movement; further than
  /// that is a jump, not a journey.
  final double maxGlideMetres;

  /// An update that starts after a gap longer than this since the track was
  /// last drawn snaps to its target instead of easing or holding (or fades,
  /// if the change is a discontinuity), as nobody saw the position it would
  /// have eased from.
  ///
  /// Default 1 s: a dropped frame or a 100 ms hitch still eases, while a bus
  /// that was off screen or a backgrounded app does not glide in from a
  /// stale place.
  final Duration maxUnseenGap;

  /// The shortest a catch-up slide takes: a correction beyond
  /// [largeBackwardsMetres] behind or [largeForwardMetres] ahead, on the
  /// same line and direction, moves the drawn bus along the line to the new
  /// trajectory over a time that grows with the distance, easing in and out
  /// and landing at the trajectory's own speed, instead of fading out and
  /// in somewhere else. Typically the bus lost GPS for a few minutes.
  ///
  /// Default 0.6 s, what a 300 m slide takes: about as long as the fade it
  /// replaces, and long enough for the eye to follow the bus there.
  final Duration catchUpMin;

  /// The longest a catch-up slide takes, reached at [catchUpMetresForMax].
  ///
  /// Default 1.5 s: long enough to follow a slide across the map, short
  /// against the 15 s between updates, and not so long that the user waits
  /// on the animation to see where the bus is.
  final Duration catchUpMax;

  /// The slide distance at which a catch-up takes [catchUpMax]. Between
  /// that and [catchUpMin] the time grows with the square root of the
  /// distance, as a move with a bounded acceleration does, so a long slide
  /// takes longer without crawling.
  ///
  /// Default 3000 m: about 0.77 s for 800 m, and 1.5 s from 3 km, beyond
  /// which a gap is rare enough that capping the time costs nothing.
  final double catchUpMetresForMax;

  /// An update recorded more than this after the one before it is a fresh
  /// fix after a gap: [DisplayState.recalibration] pulses when it is drawn
  /// (or as its catch-up slide lands), so the user sees the bus was found
  /// again even when the correction is small.
  ///
  /// Default 90 s, the server's stale threshold: a bus the app was showing
  /// as stale gets a visible sign that it is live again.
  final Duration recalibrationGap;

  /// How long [DisplayState.recalibration] runs from 0 to 1 after a
  /// catch-up slide lands, or a fix after [recalibrationGap] is first
  /// drawn: the length of the pulse the app draws at the bus.
  ///
  /// Default 0.8 s, chosen by eye rather than measured: long enough for a
  /// ring to grow and fade, short of the next correction's [blendDuration].
  final Duration recalibrationPulse;

  /// How long a [ClockSkew] keeps a clock sample; its estimate is the best
  /// sample in this window.
  ///
  /// Default 2 minutes: eight 15 s polls, enough for the least-delayed one
  /// to be close to the network's floor, and longer than any stall that
  /// delivers a run of late messages.
  final Duration clockWindow;

  /// The fastest a [ClockSkew]'s applied offset rises to a larger
  /// estimate, in seconds per second of device time.
  ///
  /// Default 0.1: a less-delayed message 500 ms better than the estimate
  /// is taken in over 5 s, running buses 10% fast meanwhile. Below 1, as is
  /// every rate here, so server time never runs backwards.
  final double clockSlewUpRate;

  /// The fastest a [ClockSkew]'s applied offset falls to a smaller
  /// estimate, in seconds per second of device time.
  ///
  /// Default 0.01: the estimate only falls when its best sample ages out of
  /// [clockWindow], which is network noise, not the clocks moving (two
  /// clocks drift by parts per million), so it follows slowly: 100 ms over
  /// 10 s, invisible.
  final double clockSlewDownRate;

  /// How far a [ClockSkew] sample may be above the applied offset before
  /// the offset steps to it at once instead of slewing. It only ever steps
  /// up, so a negative value acts as zero.
  ///
  /// Default 5 s. A sample is the true offset less its message's network
  /// delay, so it can only be below the truth: one well above the applied
  /// offset means the device clock lost time, as a page's clock does while
  /// a phone browser has it frozen in the background. Slewing at
  /// [clockSlewUpRate] would then take ten times the lost time to catch
  /// up, holding every bus at its last fix meanwhile. Ordinary network
  /// delays stay well under this; a first message delayed by more (a
  /// stalled cold start, a very slow link) also steps, forwards, which
  /// only corrects the estimate sooner.
  final Duration clockStepAhead;
}
