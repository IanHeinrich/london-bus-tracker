/// How many calls of one kind a client may make: [perMinute] on average,
/// and up to [burst] at once after a quiet spell.
class RateLimit {
  const RateLimit(this.name, {required this.perMinute, required this.burst});

  /// Keeps two limits with the same numbers apart: without it they would be
  /// one constant, and share a client's bucket.
  final String name;

  final double perMinute;

  final int burst;

  /// How long an unused allowance takes to refill from empty.
  Duration get refillTime => Duration(
    microseconds: (burst / perMinute * Duration.microsecondsPerMinute).ceil(),
  );
}

/// Every limit that keeps the public endpoints up and fair, in one place.
///
/// The per-client limits are generous because carriers and offices put many
/// riders behind one address.
abstract final class Limits {
  /// Every call to the live, network, arrivals and search endpoints, per
  /// client. An open stream counts once, when it opens.
  static const RateLimit calls = RateLimit('calls', perMinute: 300, burst: 60);

  /// Searches per client, on top of [calls]: each one scans every stop.
  static const RateLimit search = RateLimit('search', perMinute: 60, burst: 30);

  /// `arrivals.nearbyArrivals` per client, on top of [calls]. The app asks
  /// every 30 s, and each call can cost up to 12 TfL requests.
  static const RateLimit atStops = RateLimit('atStops', perMinute: 6, burst: 6);

  /// Arrivals calls for one stop or one bus that reach TfL, per client, on
  /// top of [calls]. An answer the cache holds costs nothing here. Well
  /// under the process's TfL budget, so no one client can spend it.
  static const RateLimit tflFetches = RateLimit(
    'tflFetches',
    perMinute: 30,
    burst: 10,
  );

  /// Nearby-row stops per client that have to reach TfL, on top of the
  /// batch calls' own limit. Two full batches at once, then twelve stops
  /// every 24 s: enough for the app's Nearby rows at the fastest pace
  /// (twelve every 30 s), and far under the batch share, so no one client
  /// can push the Nearby pace on its own. A stop over it is answered from
  /// what is held, or not at all, and does not count as batch demand.
  static const RateLimit tflBatchFetches = RateLimit(
    'tflBatchFetches',
    perMinute: 30,
    burst: 24,
  );

  /// How many clients' worth of [search], [tflFetches] and
  /// [tflBatchFetches] one IPv6 /56 gets, however many of its 256 /64s ask:
  /// each /64 counts as a client of its own, and together they could
  /// otherwise spend the process's whole TfL budget. At 2 a /56 can reach
  /// about half of [tflPerMinute]; unrelated phones on one mobile network may
  /// share a /56, so 1 would be mean.
  static const int ipv6GroupClients = 2;

  /// Static network data per client (lines, a route's shape or stops, one
  /// stop), instead of [calls]: cheap, cacheable on the device, and asked
  /// for in bulk on a first load, so it must not crowd out arrivals and
  /// search.
  static const RateLimit networkData = RateLimit(
    'networkData',
    perMinute: 300,
    burst: 120,
  );

  /// Traffic-camera stills (`/cams/<id>.jpg`) per client. Only Cloudflare's
  /// misses reach the server, so this is mostly for direct callers.
  static const RateLimit cameraImages = RateLimit(
    'cameraImages',
    perMinute: 60,
    burst: 30,
  );

  /// Traffic-camera clips (`/cams/<id>.mp4`) per client, every request
  /// counted, range requests included: a browser makes two or three for one
  /// play. Clips are not cached by Cloudflare, so every one reaches us.
  static const RateLimit cameraClips = RateLimit(
    'cameraClips',
    perMinute: 30,
    burst: 15,
  );

  /// Stills and clips fetched from TfL's JamCam bucket a minute, across the
  /// whole process. A request the camera caches answer costs nothing here.
  static const double cameraFetchesPerMinute = 120;

  /// The most JamCam fetches let through at once, after a quiet spell.
  static const int cameraFetchBurst = 60;

  /// How long a fetched still or clip is served before it is fetched again.
  /// TfL replaces both every five minutes or so.
  static const Duration cameraHeldFor = Duration(seconds: 60);

  /// The oldest still or clip served while the JamCam bucket is failing.
  static const Duration cameraStaleFor = Duration(minutes: 10);

  /// How long a failed fetch of one camera's still or clip is remembered,
  /// so a failing bucket is not asked again on every request.
  static const Duration cameraFailureMemory = Duration(seconds: 10);

  /// The most camera stills held at once (about 16 KB each).
  static const int cameraImageEntries = 200;

  /// The most bytes of camera stills held at once.
  static const int cameraImageBytes = 8 * 1024 * 1024;

  /// The largest still accepted from the bucket. Real ones are 9 to 21 KB.
  static const int cameraImageMaxBytes = 256 * 1024;

  /// The most camera clips held at once (about 120 KB each).
  static const int cameraClipEntries = 40;

  /// The most bytes of camera clips held at once. The server container has
  /// 448 MB; stills and clips together stay under 20 MB.
  static const int cameraClipBytes = 12 * 1024 * 1024;

  /// The largest clip accepted from the bucket. Real ones are 51 to 245 KB.
  static const int cameraClipMaxBytes = 1024 * 1024;

  /// Live streams one client may hold open at once: an IPv4 address.
  static const int streamsPerClient = 4;

  /// Live streams one IPv6 /56 may hold open at once. Counted per /56, not
  /// per /64, so a holder of many /64s cannot take many clients' places.
  static const int streamsPerIpv6Group = 8;

  /// What a client refused a stream over [streamsPerClient] is told to
  /// wait: a stream frees its place only when it closes.
  static const Duration streamRetryAfter = Duration(seconds: 30);

  /// The most clients whose allowances are remembered. Beyond it the least
  /// recently seen is forgotten, so a flood of new addresses costs bounded
  /// memory; a forgotten client starts again with full allowances.
  static const int maxClients = 20000;

  /// The time from the start of one BODS poll to the start of the next. The
  /// feed is rebuilt about every 10 s and a bus reports about every 45 s, so
  /// polling faster gains nothing.
  static const Duration livePollInterval = Duration(seconds: 15);

  /// The least time between two snapshots on one live stream. A
  /// subscription that comes sooner waits, and only the latest waiting one
  /// is answered, so an app sending a burst (a pinch-zoom, say) costs one
  /// viewport selection per this, not one per message.
  static const Duration liveSnapshotSpacing = Duration(milliseconds: 250);

  /// Live streams the whole process serves at once. Each costs a viewport
  /// selection per tick and a WebSocket; memory is the limit (the container
  /// has 448 MB). A load test measured about 230 MB with 100 streams and 500
  /// clients polling, about 0.5 MB a stream, so 300 should stay near 350 MB
  /// with room for GC and the network refresh.
  static const int maxOpenStreams = 300;

  /// TfL requests a minute across every caller, below the key's 500 so
  /// clients can never exhaust it.
  static const double tflPerMinute = 250;

  /// The most TfL requests let through at once. Small, because
  /// `TflClient` spaces requests 200 ms apart and queues the rest: this
  /// bounds that queue to about five seconds.
  static const int tflBurst = 25;

  /// The share of [tflBurst] kept for a stop the rider opened or a bus:
  /// Nearby-row refreshes and the background refreshes stop while no more
  /// than this remains.
  static const double tflBatchReserve = 0.3;

  /// The shortest Nearby refresh interval the server hands out: TfL
  /// updates a prediction about every 30 s, so asking sooner gains nothing.
  static const Duration nearbyMinInterval = Duration(seconds: 30);

  /// The longest Nearby refresh interval. A held answer counts as fresh
  /// for Nearby for half the interval (at least 30 s), so at this pace a
  /// row is served at most a minute old, and the app holds it for the
  /// interval plus 30 s. The interval itself stays within the oldest
  /// answer the cache serves at all (`ArrivalsCache.maxStaleAge`).
  static const Duration nearbyMaxInterval = Duration(seconds: 120);

  /// How often the Nearby interval is looked at.
  static const Duration nearbyPaceUpdate = Duration(seconds: 10);

  /// How long after a change the interval is left alone, plus 1.1 × the
  /// new interval: the demand window, so the demand measured is all at the
  /// new pace, and one refresh of every client, jitter included.
  static const Duration nearbyPaceSettle = Duration(seconds: 60);

  /// The most the Nearby interval moves in one update, up or down.
  static const double nearbyPaceStep = 1.25;

  /// The Nearby interval grows while batch demand is over the share the
  /// budget gives batches, and shrinks only while it is under this part of
  /// it, so it holds still in between rather than swinging.
  static const double nearbyShrinkBelow = 0.75;

  /// How long a background refresh waits for a request above the reserve
  /// before it may take one from the reserve, so sustained rider demand
  /// slows it but cannot stop it.
  static const Duration tflBackgroundPatience = Duration(seconds: 30);

  /// The longest a network refresh may run. Past it the refresh fails and
  /// the next scheduled run starts afresh, instead of joining a stuck one.
  static const Duration networkRefreshDeadline = Duration(minutes: 30);

  /// The longest a camera refresh waits for the TfL budget. Past it the run
  /// fails and the next hourly one starts afresh.
  static const Duration cameraRefreshDeadline = Duration(minutes: 10);
}
