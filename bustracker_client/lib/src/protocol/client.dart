/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'dart:async' as _ida;
import 'package:bustracker_client/src/protocol/features/arrivals/bus_journey.dart'
    as _ioppdh0d;
import 'package:bustracker_client/src/protocol/features/arrivals/nearby_arrivals.dart'
    as _i0v00i2e;
import 'package:bustracker_client/src/protocol/features/arrivals/stop_arrivals.dart'
    as _i1eiqiuf;
import 'package:bustracker_client/src/protocol/features/cameras/camera_list.dart'
    as _ikrbf7u4;
import 'package:bustracker_client/src/protocol/features/cameras/route_cameras.dart'
    as _iin3f4s7;
import 'package:bustracker_client/src/protocol/features/line_status/line_statuses.dart'
    as _i4a1qk7n;
import 'package:bustracker_client/src/protocol/features/live/live_snapshot.dart'
    as _i6md9cge;
import 'package:bustracker_client/src/protocol/features/live/live_subscription.dart'
    as _i1dbt3sf;
import 'package:bustracker_client/src/protocol/features/live/live_update.dart'
    as _ic2gv6gl;
import 'package:bustracker_client/src/protocol/features/network/bus_line.dart'
    as _ix2offzp;
import 'package:bustracker_client/src/protocol/features/network/route_direction.dart'
    as _i0lbymoy;
import 'package:bustracker_client/src/protocol/features/network/route_shape.dart'
    as _i3mgstah;
import 'package:bustracker_client/src/protocol/features/network/route_stops.dart'
    as _ibx605hw;
import 'package:bustracker_client/src/protocol/features/network/stop_detail.dart'
    as _i8awe9m1;
import 'package:bustracker_client/src/protocol/features/network/stop_summary.dart'
    as _i0ylt1on;
import 'package:bustracker_client/src/protocol/features/network/stops_in_bounds.dart'
    as _icccyt1k;
import 'package:bustracker_client/src/protocol/features/search/search_results.dart'
    as _iw2h0wjc;
import 'package:bustracker_client/src/protocol/features/status/server_status.dart'
    as _i0czrune;
import 'package:http/http.dart' as _i85jenna;
import 'package:serverpod_client/serverpod_client.dart' as _isc;
import 'protocol.dart' as _il2as5qe;

/// Arrival predictions joined to live positions.
///
/// Public, within each client's [Limits]; every call may throw
/// [RateLimitedException]. Predictions are fetched only when asked for,
/// shared for 30 s ([ArrivalsCache]) and within the process's [TflBudget].
/// Each call counts as someone watching, so the live feed stays polled and
/// the buses can be joined.
///
/// TfL is asked only about stops the network index holds, and plates the
/// live feed currently reports or a held stop answer names; anything else
/// gets an empty answer, so a bad id costs neither a request nor a cache
/// entry. A call for one stop or one bus that has to reach TfL also counts
/// against the client's [Limits.tflFetches].
/// {@category Endpoint}
class EndpointArrivals extends _isc.EndpointRef {
  EndpointArrivals(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'arrivals';

  /// The buses predicted at the stop [naptanId] (e.g. `490000007F`), soonest
  /// first, each with an arrival range and its live position when there is
  /// one. A stop the network does not hold has none.
  ///
  /// Throws [ArrivalsUnavailableException] when predictions cannot be
  /// fetched and none under two minutes old are held.
  _ida.Future<_i1eiqiuf.StopArrivals> atStop(String naptanId) =>
      caller.callServerEndpoint<_i1eiqiuf.StopArrivals>(
        'arrivals',
        'atStop',
        {'naptanId': naptanId},
      );

  /// The buses predicted at each of the Nearby stops [naptanIds], as
  /// [atStop] answers them, one entry per id in the order asked so the
  /// answers zip with the ids, and how many seconds the app should wait
  /// before asking again ([NearbyPace]): 30 while TfL demand is low, up to
  /// 120 when Nearby refreshes from everyone would outrun the TfL budget.
  /// A stop asked for twice is fetched once.
  ///
  /// TfL answers one stop per request (`StopPoint/{id}/Arrivals` takes no
  /// list of ids), so the stops not held fresh are fetched each on its own,
  /// together, through the shared cache, as [TflDemand.batch]: they give way
  /// to [atStop] and [forBus] when the TfL budget runs low.
  ///
  /// An entry is null when that stop's predictions cannot be fetched and
  /// none under two minutes old are held; the other stops are answered
  /// regardless.
  ///
  /// A held answer younger than half that interval, and at least 30 s, is
  /// served without asking TfL, so what the app shows is never much older
  /// than it would be at the fastest pace; [atStop] and [forBus] still
  /// treat answers over 30 s as stale.
  ///
  /// Counts against the client's [Limits.atStops] as well, and each stop
  /// that has to reach TfL against its [Limits.tflBatchFetches]; a stop
  /// over that is answered from what is held, or null. Throws
  /// [InvalidBoundsException] for more than [maxBatch] ids, without
  /// counting the call.
  _ida.Future<_i0v00i2e.NearbyArrivals> nearbyArrivals(
    List<String> naptanIds,
  ) => caller.callServerEndpoint<_i0v00i2e.NearbyArrivals>(
    'arrivals',
    'nearbyArrivals',
    {'naptanIds': naptanIds},
  );

  /// Where the bus with [plate] (e.g. `LTZ1521`, spaces ignored) is, and
  /// the stops ahead on its current trip with arrival ranges. A plate that
  /// neither the live feed currently reports nor any held stop answer
  /// predicts (a bus with no GPS fix is still predicted at stops), or an id
  /// not shaped like one, has no vehicle and no calls, and TfL is not
  /// asked.
  ///
  /// Throws [ArrivalsUnavailableException] as [atStop] does.
  _ida.Future<_ioppdh0d.BusJourney> forBus(String plate) =>
      caller.callServerEndpoint<_ioppdh0d.BusJourney>(
        'arrivals',
        'forBus',
        {'plate': plate},
      );
}

/// TfL's traffic cameras: the whole list, and those along a route.
///
/// Public, within each client's [Limits]; every call may throw
/// [RateLimitedException]. Both count against [Limits.networkData], like
/// the rest of the static network. Neither reaches TfL: the list is
/// refreshed hourly in the background.
/// {@category Endpoint}
class EndpointCameras extends _isc.EndpointRef {
  EndpointCameras(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'cameras';

  /// Every available camera, and where clips are fetched from.
  ///
  /// Null when [knownVersion] matches the current version, so the app keeps
  /// its cached copy.
  _ida.Future<_ikrbf7u4.CameraList?> all({String? knownVersion}) =>
      caller.callServerEndpoint<_ikrbf7u4.CameraList?>(
        'cameras',
        'all',
        {'knownVersion': knownVersion},
      );

  /// The available cameras beside the route of [lineId] (e.g. `73` or
  /// `N73`) in [direction], in order along its route shape, each at every
  /// pass. Null when no shape is stored for that line and direction.
  _ida.Future<_iin3f4s7.RouteCameras?> alongRoute(
    String lineId,
    _i0lbymoy.RouteDirection direction,
  ) => caller.callServerEndpoint<_iin3f4s7.RouteCameras?>(
    'cameras',
    'alongRoute',
    {
      'lineId': lineId,
      'direction': direction,
    },
  );
}

/// The disruptions TfL reports in force now on bus lines.
///
/// Public, within each client's [Limits]; every call may throw
/// [RateLimitedException]. TfL's statuses are fetched only when asked for,
/// shared for five minutes and within the process's TfL budget
/// ([LineStatusCache]). Nothing is stored.
/// {@category Endpoint}
class EndpointLineStatus extends _isc.EndpointRef {
  EndpointLineStatus(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'lineStatus';

  /// The disruptions on [lineIds] (e.g. `73`, `N73`), at most 30 of them.
  ///
  /// Null when nothing is held and TfL cannot be reached.
  _ida.Future<_i4a1qk7n.LineStatuses?> disruptions(List<String> lineIds) =>
      caller.callServerEndpoint<_i4a1qk7n.LineStatuses?>(
        'lineStatus',
        'disruptions',
        {'lineIds': lineIds},
      );
}

/// Live bus positions.
///
/// Public, within each client's [Limits]; every call, and opening a
/// stream, may throw [RateLimitedException]. Each call counts as someone
/// watching, and an open stream holds demand for its whole life, which
/// keeps the feed polled.
/// {@category Endpoint}
class EndpointLive extends _isc.EndpointRef {
  EndpointLive(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'live';

  /// Every live bus on [lineId] (e.g. `73` or `N73`), wherever it is:
  /// outbound first, then inbound, then any with no direction, each along
  /// the route in order of `s`, those with none last. At most [maxVehicles];
  /// `truncated` says whether any were left out. An unknown line gives none.
  ///
  /// Counts as someone watching, so the feed stays polled while the app
  /// polls this.
  _ida.Future<_i6md9cge.LiveSnapshot> lineVehicles(String lineId) =>
      caller.callServerEndpoint<_i6md9cge.LiveSnapshot>(
        'live',
        'lineVehicles',
        {'lineId': lineId},
      );

  /// The live map's stream. Send a [LiveSubscription] to start and another
  /// whenever the viewport, line filter or followed bus changes.
  ///
  /// Each subscription is answered at once with a snapshot
  /// ([LiveUpdate.isSnapshot]) that replaces the app's set of buses; a
  /// burst of subscriptions is answered once, for the latest
  /// ([Limits.liveSnapshotSpacing]). After each poll attempt, failed or
  /// not, comes a delta: buses added or whose fix, flags, direction or line
  /// changed, and the plates of any that left or were forgotten. The
  /// selection is the snapshot's (at most [maxVehicles], nearest the centre)
  /// plus the followed bus wherever it is.
  ///
  /// Fails with [RateLimitedException] when the client is over its call
  /// allowance or already holds [Limits.streamsPerClient] streams, with
  /// [TooManyStreamsException] when the process is at its stream cap, and
  /// with [InvalidBoundsException] for a subscription whose box
  /// [LiveViewport] refuses. Any of them ends the stream; open a new one to
  /// go on. A stream that sends no subscription within
  /// [LiveStream.firstSubscriptionTimeout] is closed.
  _ida.Stream<_ic2gv6gl.LiveUpdate> subscribe(
    _ida.Stream<_i1dbt3sf.LiveSubscription> subscriptions,
  ) =>
      caller.callStreamingServerEndpoint<
        _ida.Stream<_ic2gv6gl.LiveUpdate>,
        _ic2gv6gl.LiveUpdate
      >(
        'live',
        'subscribe',
        {},
        {'subscriptions': subscriptions},
      );
}

/// The static bus network: lines, route shapes and stops.
///
/// Public, within each client's [Limits]; every call may throw
/// [RateLimitedException]. Lines, route shapes, route stops and one stop
/// count against [Limits.networkData]; the viewport queries against
/// [Limits.calls]. It serves only public network data and never anything
/// about who is asking.
/// {@category Endpoint}
class EndpointNetwork extends _isc.EndpointRef {
  EndpointNetwork(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'network';

  /// Every bus line, in route-number order: 1, 2, ... 10, ... then lettered
  /// routes by prefix (C1, ... N73, ... SL1).
  _ida.Future<List<_ix2offzp.BusLine>> lines() =>
      caller.callServerEndpoint<List<_ix2offzp.BusLine>>(
        'network',
        'lines',
        {},
      );

  /// The shape of [lineId] (e.g. `73` or `N73`) in [direction].
  ///
  /// Null when [knownVersion] matches the stored version, so the app keeps
  /// its cached copy. Also null when no shape is stored for that line and
  /// direction.
  _ida.Future<_i3mgstah.RouteShape?> routeShape(
    String lineId,
    _i0lbymoy.RouteDirection direction, {
    String? knownVersion,
  }) => caller.callServerEndpoint<_i3mgstah.RouteShape?>(
    'network',
    'routeShape',
    {
      'lineId': lineId,
      'direction': direction,
      'knownVersion': knownVersion,
    },
  );

  /// Stops inside the box, nearest its centre first, at most
  /// [maxStopsInBounds] of them; `truncated` says whether any were left out.
  ///
  /// Throws [InvalidBoundsException] for an inverted or out-of-range box, or
  /// one larger than [maxLatSpan] by [maxLonSpan].
  _ida.Future<_icccyt1k.StopsInBounds> stopsInBounds(
    double minLat,
    double minLon,
    double maxLat,
    double maxLon,
  ) => caller.callServerEndpoint<_icccyt1k.StopsInBounds>(
    'network',
    'stopsInBounds',
    {
      'minLat': minLat,
      'minLon': minLon,
      'maxLat': maxLat,
      'maxLon': maxLon,
    },
  );

  /// The stop with [naptanId] and every line calling at it, in route-number
  /// order with outbound first, each with the name of the stop its stored
  /// route ends at. Null for an unknown stop.
  _ida.Future<_i8awe9m1.StopDetail?> stop(String naptanId) =>
      caller.callServerEndpoint<_i8awe9m1.StopDetail?>(
        'network',
        'stop',
        {'naptanId': naptanId},
      );

  /// The stops of [lineId] (e.g. `73` or `N73`) in [direction], in calling
  /// order, each with its metres along the route shape (`stopS`). Null when
  /// no shape is stored for that line and direction.
  _ida.Future<_ibx605hw.RouteStops?> routeStops(
    String lineId,
    _i0lbymoy.RouteDirection direction,
  ) => caller.callServerEndpoint<_ibx605hw.RouteStops?>(
    'network',
    'routeStops',
    {
      'lineId': lineId,
      'direction': direction,
    },
  );

  /// Up to [limit] stops inside the box, nearest its centre first, each with
  /// the names of the lines calling at it. [limit] defaults to
  /// [defaultStopSummaries] and is capped at [maxStopSummaries]; zero or
  /// less gives none.
  ///
  /// Throws [InvalidBoundsException] for a box [stopsInBounds] would refuse.
  _ida.Future<List<_i0ylt1on.StopSummary>> stopSummaries(
    double minLat,
    double minLon,
    double maxLat,
    double maxLon, {
    int? limit,
  }) => caller.callServerEndpoint<List<_i0ylt1on.StopSummary>>(
    'network',
    'stopSummaries',
    {
      'minLat': minLat,
      'minLon': minLon,
      'maxLat': maxLat,
      'maxLon': maxLon,
      'limit': limit,
    },
  );
}

/// Finding lines and stops by what a rider types.
///
/// Public, within each client's [Limits.calls] and [Limits.search]; a
/// search may throw [RateLimitedException]. It serves only public network
/// data and never anything about who is asking.
/// {@category Endpoint}
class EndpointSearch extends _isc.EndpointRef {
  EndpointSearch(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'search';

  /// Lines whose public name starts with [query], ignoring case, in
  /// route-number order; and up to [maxStops] stops whose name contains
  /// [query], ignoring case, or whose NaPTAN id is [query], ignoring case.
  /// Both are matched in memory against the network index, so the query
  /// has no wildcards at all.
  ///
  /// Stops come nearest ([nearLat], [nearLon]) first when both are given and
  /// finite, otherwise by name; a stop with exactly [query] as its id comes
  /// first either way. A [query] under [minQueryLength] or over
  /// [maxQueryLength] characters after trimming finds nothing.
  _ida.Future<_iw2h0wjc.SearchResults> search(
    String query, {
    double? nearLat,
    double? nearLon,
  }) => caller.callServerEndpoint<_iw2h0wjc.SearchResults>(
    'search',
    'search',
    {
      'query': query,
      'nearLat': nearLat,
      'nearLon': nearLon,
    },
  );
}

/// Liveness, and nothing else.
///
/// Public like every endpoint, and answered without touching any limit or
/// table: the app calls it at boot to tell an unreachable server from a
/// broken one. It must never grow a field that depends on who is asking.
/// {@category Endpoint}
class EndpointStatus extends _isc.EndpointRef {
  EndpointStatus(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'status';

  _ida.Future<_i0czrune.ServerStatus> health() =>
      caller.callServerEndpoint<_i0czrune.ServerStatus>(
        'status',
        'health',
        {},
      );
}

class Client extends _isc.ServerpodClientShared {
  Client(
    String host, {
    dynamic securityContext,
    Duration? streamingConnectionTimeout,
    Duration? connectionTimeout,
    Function(
      _isc.MethodCallContext,
      Object,
      StackTrace,
    )?
    onFailedCall,
    Function(_isc.MethodCallContext)? onSucceededCall,
    bool? disconnectStreamsOnLostInternetConnection,
    _i85jenna.Client? httpClientOverride,
  }) : super(
         host,
         _il2as5qe.Protocol(),
         securityContext: securityContext,
         streamingConnectionTimeout: streamingConnectionTimeout,
         connectionTimeout: connectionTimeout,
         onFailedCall: onFailedCall,
         onSucceededCall: onSucceededCall,
         disconnectStreamsOnLostInternetConnection:
             disconnectStreamsOnLostInternetConnection,
         httpClientOverride: httpClientOverride,
       ) {
    arrivals = EndpointArrivals(this);
    cameras = EndpointCameras(this);
    lineStatus = EndpointLineStatus(this);
    live = EndpointLive(this);
    network = EndpointNetwork(this);
    search = EndpointSearch(this);
    status = EndpointStatus(this);
  }

  late final EndpointArrivals arrivals;

  late final EndpointCameras cameras;

  late final EndpointLineStatus lineStatus;

  late final EndpointLive live;

  late final EndpointNetwork network;

  late final EndpointSearch search;

  late final EndpointStatus status;

  @override
  Map<String, _isc.EndpointRef> get endpointRefLookup => {
    'arrivals': arrivals,
    'cameras': cameras,
    'lineStatus': lineStatus,
    'live': live,
    'network': network,
    'search': search,
    'status': status,
  };

  @override
  Map<String, _isc.ModuleEndpointCaller> get moduleLookup => {};
}
