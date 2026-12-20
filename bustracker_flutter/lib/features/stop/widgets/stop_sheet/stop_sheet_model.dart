import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart'
    show GeoPoint, distanceMetres;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/features/stop/widgets/stop_sheet/headway_notes.dart';
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/services/favourites_service.dart';
import 'package:bustracker_flutter/services/line_status_service.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/location_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/network_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:bustracker_flutter/ui/common/sheet/focus_sheet_model.dart';
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/foundation.dart' show protected;
import 'package:flutter/painting.dart' show Color;

/// One line in a stop's filter: its id and public name.
typedef StopLineChoice = ({String lineId, String name});

/// One stop and the buses due at it.
///
/// The stop and its lines come from [NetworkService], asked for again with
/// each arrivals answer until they load; the arrivals from
/// [ArrivalsService], polled while the sheet is open. A row opens its bus,
/// and a line's badge opens the route. The walk to the stop is estimated
/// from the rider's location when it is known.
///
/// The lines and the filter go to [MapFocusService], so the map shows the
/// same lines, in the same colours, as the chips and badges here.
///
/// A stuck bus's row links to the working traffic camera in its stuck
/// window, from [TrafficCameraService]; each row may carry a note on the
/// wait after it on its line and direction, from every arrival whatever the
/// filter; and the stop's lines' disruptions come from [LineStatusService]
/// while the sheet is open.
class StopSheetModel extends FocusSheetModel<StopFocus>
    with LiveTimes, StarToggle {
  StopSheetModel({
    required this.naptanId,
    NetworkService? network,
    ArrivalsService? arrivals,
    FavouritesService? favourites,
    LiveService? live,
    LocationService? location,
    TrafficCameraService? cameras,
    LineStatusService? lineStatus,
    super.focus,
  }) : _network = network ?? locator<NetworkService>(),
       arrivalsService = arrivals ?? locator<ArrivalsService>(),
       _favourites = favourites ?? locator<FavouritesService>(),
       liveService = live ?? locator<LiveService>(),
       _location = location ?? locator<LocationService>(),
       _cameras = cameras ?? locator<TrafficCameraService>(),
       _lineStatus = lineStatus ?? locator<LineStatusService>();

  final String naptanId;

  @override
  @protected
  final ArrivalsService arrivalsService;

  @override
  @protected
  final LiveService liveService;

  final NetworkService _network;
  final FavouritesService _favourites;
  final LocationService _location;
  final TrafficCameraService _cameras;
  final LineStatusService _lineStatus;

  /// How much longer than the straight line a walk on the streets is.
  static const walkDetour = 1.3;

  /// Walking pace, in metres a minute.
  static const walkMetresPerMinute = 80.0;

  ArrivalsFeed<StopArrivals>? _feed;
  StopDetail? _detail;
  bool _detailLoaded = false;
  bool _detailLoading = false;
  List<String> _toldLines = const [];

  /// [lineSlots] as last worked out, until the lines or the modes change.
  Map<String, int>? _slots;

  /// The spacing notes by arrival key, worked out from [_notesOf].
  Map<String, String> _notes = const {};
  StopArrivals? _notesOf;

  /// The disruptions on [_statusLines], while the sheet is open.
  LineStatusWatch? _status;

  /// Every line seen at the stop since the sheet opened: a line that drops
  /// out of one answer and comes back is not asked about afresh.
  final _statusLines = <String>{};

  @override
  StopFocus get self => StopFocus(naptanId);

  /// The stop and its lines, or null until loaded or for an unknown stop.
  StopDetail? get detail => _detail;

  bool get isUnknown => _detailLoaded && _detail == null;

  /// About how many minutes the rider is from the stop on foot, or null
  /// while their location or the stop is not known.
  int? get walkMinutes {
    final rider = _location.position;
    final stop = _detail?.stop;
    if (rider == null || stop == null) return null;
    final metres = distanceMetres(
      GeoPoint(rider.latitude, rider.longitude),
      GeoPoint(stop.lat, stop.lon),
    );
    return (metres * walkDetour / walkMetresPerMinute).ceil();
  }

  /// The lines to filter by, in route-number order: the stop's own, then
  /// any others with buses due.
  List<StopLineChoice> get lines {
    final seen = <String>{};
    return [
      for (final line in _detail?.lines ?? const <StopLine>[])
        if (seen.add(line.lineId.toLowerCase()))
          (lineId: line.lineId.toLowerCase(), name: line.name),
      for (final arrival in _all)
        if (seen.add(arrival.lineId.toLowerCase()))
          (lineId: arrival.lineId.toLowerCase(), name: arrival.lineName),
    ];
  }

  /// The line the arrivals are filtered to, or null for every line: as
  /// the map has it while this stop is the focus, else as the rider last
  /// chose here, as in the first of a wide window's two columns.
  String? get lineFilter =>
      focus.current == self ? focus.stopFilter(naptanId) : _filter;
  String? _filter;

  /// The palette slots of [lines], kept apart in their order, as the map
  /// draws them and as a route or bus opened from here keeps them; in the
  /// first of a wide window's two columns, any line the second gives a
  /// colour to in that colour.
  Map<String, int> get lineSlots => _slots ??= focus.slotsBeside(
    self,
    LineColours.slotsAt([for (final line in lines) line.lineId]),
  );

  /// This sheet's level in the focus stack, from its opening.
  int _level = -1;

  /// [lineId]'s colour, as the map draws it, or null if not in [lines].
  Color? colourOf(String lineId) {
    final slot = lineSlots[LineColours.normalise(lineId)];
    return slot == null ? null : LineColours.of(slot);
  }

  List<StopArrival> get _all => _feed?.value?.arrivals ?? const [];

  /// The buses due, soonest first, on [lineFilter] when set.
  List<StopArrival> get arrivals {
    final filter = lineFilter;
    if (filter == null) return _all;
    return [
      for (final arrival in _all)
        if (arrival.lineId.toLowerCase() == filter) arrival,
    ];
  }

  /// The time on the latest arrivals.
  AnswerTime? get answeredAt => _feed?.answeredAt;

  /// The note on the wait after [arrival] on its line and direction, such
  /// as "Two together, then 16 min gap", or null. Worked out from every
  /// arrival, so a filter does not change it.
  String? noteOf(StopArrival arrival) {
    final answer = _feed?.value;
    if (answer == null) return null;
    if (!identical(answer, _notesOf)) {
      _notesOf = answer;
      _notes = headwayNotes(answer);
    }
    return _notes[headwayKeyOf(arrival)];
  }

  /// The working traffic camera in a stuck bus's window
  /// ([TrafficCameraService.stuckBehind] behind it to
  /// [TrafficCameraService.stuckAhead] ahead), nearest along the route
  /// first, or null: for a bus not stuck, off its route, or with the
  /// cameras turned off.
  String? stuckCameraOf(StopArrival arrival) {
    final vehicle = arrival.vehicle;
    final direction = vehicle?.direction;
    final s = vehicle?.s;
    if (vehicle?.stuckSince == null ||
        direction == null ||
        s == null ||
        !_cameras.shown) {
      return null;
    }
    final found = _cameras.aheadOf(
      vehicle!.lineId,
      direction,
      s,
      behind: TrafficCameraService.stuckBehind,
      within: TrafficCameraService.stuckAhead,
    );
    if (found.isEmpty) return null;
    // Route order puts the farthest behind first; the nearest is wanted.
    final nearest = found.reduce(
      (a, b) => b.metres.abs() < a.metres.abs() ? b : a,
    );
    return nearest.camera.cameraId;
  }

  /// The disruptions on the stop's lines, on [lineFilter] when set, in the
  /// server's order; empty until known and after a failure.
  List<LineDisruption> get disruptions {
    final filter = lineFilter;
    return [
      for (final disruption in _status?.disruptions ?? const <LineDisruption>[])
        if (filter == null || disruption.lineId.toLowerCase() == filter)
          disruption,
    ];
  }

  /// Whether the arrivals could not be loaded and none are held.
  bool get arrivalsUnavailable => _feed?.value == null && _feed?.error != null;

  @override
  bool get isStarred => _favourites.isStopStarred(naptanId);

  void onReady() {
    _favourites.addListener(notifyListeners);
    followConnection();
    _location.addListener(notifyListeners);
    _level = focus.stack.lastIndexOf(self);
    focus.addListener(_onFocusChanged);
    focus.stopLines.addListener(_onStopLinesChanged);
    _cameras.addListener(_onCamerasChanged);
    _feed = arrivalsService.watchStop(naptanId)..addListener(_onArrivals);
    _status = _lineStatus.watch(const [])..addListener(notifyListeners);
    unawaited(_favourites.load().catchError((Object _) {}));
    unawaited(_loadDetail());
  }

  void _onArrivals() {
    _slots = null;
    if (!_detailLoaded) unawaited(_loadDetail(tellRider: false));
    _tellLines();
    _askStuckCameras();
    notifyListeners();
  }

  /// The cameras' list, a route's cameras or the rider's setting changed:
  /// cameras turned on are asked for at once.
  void _onCamerasChanged() {
    if (disposed) return;
    _askStuckCameras();
    notifyListeners();
  }

  /// Asks for the cameras along the routes of the stuck buses due, those
  /// not answered yet, and for the camera list.
  void _askStuckCameras() {
    if (disposed || !_cameras.shown) return;
    var asked = false;
    for (final arrival in _all) {
      final vehicle = arrival.vehicle;
      final direction = vehicle?.direction;
      if (vehicle?.stuckSince == null ||
          direction == null ||
          vehicle?.s == null ||
          _cameras.answeredAlongRoute(vehicle!.lineId, direction)) {
        continue;
      }
      asked = true;
      unawaited(
        _cameras.alongRoute(vehicle.lineId, direction).then((_) {
          if (!disposed) notifyListeners();
        }),
      );
    }
    if (asked) unawaited(_cameras.load());
  }

  /// A change of focus. Back on this stop at this sheet's level with the
  /// sheet still open, as when a wide window's second column closes beside
  /// it, tells the map the lines and filter again, which the change
  /// cleared. Otherwise the colours may follow a new second column.
  void _onFocusChanged() {
    if (disposed) return;
    _slots = null;
    if (focus.current == self &&
        focus.stack.length - 1 == _level &&
        focus.stopLines.value == null) {
      _toldLines = const [];
      _tellLines();
      final filter = _filter;
      if (filter != null) focus.filterStopLines(naptanId, filter);
    }
    notifyListeners();
  }

  /// The focused stop's lines changed: beside it, in the first of two
  /// columns, the colours follow them.
  void _onStopLinesChanged() {
    _slots = null;
    if (!disposed && focus.current != self) notifyListeners();
  }

  void _tellLines() {
    final ids = [for (final line in lines) line.lineId];
    _status?.lineIds = _statusLines..addAll(ids);
    if (_sameIds(ids, _toldLines)) return;
    _toldLines = ids;
    focus.setStopLines(naptanId, ids);
  }

  static bool _sameIds(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Asks for the stop and its lines, unless already asking. A failure is
  /// tried again on the next arrivals answer.
  Future<void> _loadDetail({bool tellRider = true}) async {
    if (_detailLoading) return;
    _detailLoading = true;
    StopDetail? detail;
    try {
      detail = await _network.stop(naptanId, tellRider: tellRider);
    } on Object {
      return;
    } finally {
      _detailLoading = false;
    }
    if (disposed) return;
    _detail = detail;
    _detailLoaded = true;
    _slots = null;
    _tellLines();
    notifyListeners();
  }

  /// Shows only [lineId]'s buses, here and on the map, or every line's when
  /// null.
  void filterBy(String? lineId) {
    _filter = lineId?.toLowerCase();
    focus.filterStopLines(naptanId, _filter);
    notifyListeners();
  }

  void openBus(StopArrival arrival) => focus.openFrom(
    self,
    BusFocus(arrival.plate, fromStop: naptanId),
    lineSlots: lineSlots,
  );

  /// Opens the traffic camera [cameraId] by [arrival]'s stuck bus, as if
  /// from the bus opened here; back returns to this stop.
  void openCamera(StopArrival arrival, String cameraId) => focus.openFrom(
    self,
    CameraFocus(cameraId, from: BusFocus(arrival.plate, fromStop: naptanId)),
    lineSlots: lineSlots,
  );

  /// Opens [arrival]'s line in its direction: the prediction's, else the
  /// line's one direction at this stop, else outbound.
  void openRoute(StopArrival arrival) {
    final lineId = arrival.lineId.toLowerCase();
    final directions = {
      for (final line in _detail?.lines ?? const <StopLine>[])
        if (line.lineId.toLowerCase() == lineId) line.direction,
    };
    final direction =
        arrival.direction ??
        (directions.length == 1 ? directions.single : RouteDirection.outbound);
    focus.openFrom(self, RouteFocus(lineId, direction), lineSlots: lineSlots);
  }

  @override
  Future<void> star() async => _favourites.addStop(await _summary());

  @override
  Future<void> unstar() => _favourites.removeStop(naptanId);

  /// The stop as a favourite keeps it: its details, with the names of the
  /// lines calling at it. Throws [StateError] for a stop the server does
  /// not know.
  Future<StopSummary> _summary() async {
    final detail = _detail ?? await _network.stop(naptanId);
    if (detail == null) throw StateError('Unknown stop $naptanId');
    return StopSummary(
      stop: detail.stop,
      lineNames: {for (final line in detail.lines) line.name}.toList(),
    );
  }

  @override
  void dispose() {
    focus.removeListener(_onFocusChanged);
    focus.stopLines.removeListener(_onStopLinesChanged);
    _favourites.removeListener(notifyListeners);
    _location.removeListener(notifyListeners);
    _feed?.removeListener(_onArrivals);
    _feed?.close();
    _cameras.removeListener(_onCamerasChanged);
    _status?.removeListener(notifyListeners);
    _status?.close();
    super.dispose();
  }
}
