import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/location_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/search_service.dart';
import 'package:stacked/stacked.dart';
import 'package:stacked_services/stacked_services.dart';

/// What the search screen is showing under its field.
enum SearchStatus {
  /// Nothing typed.
  empty,

  /// Too little typed to search for.
  short,

  /// Waiting for the typing to pause, or for the server.
  searching,

  /// The server's answer, which may be empty.
  done,

  /// The server could not be asked.
  failed,
}

/// Searches as the rider types, then puts the map in the mode of the chosen
/// result and goes back to it: from the search page, or by [close] where
/// the search sits over the map, in a wide window's side panel.
///
/// With a keyboard, [moveHighlight] moves a highlight through the results
/// and [openHighlighted] opens it.
class SearchViewModel extends BaseViewModel {
  SearchViewModel({
    SearchService? search,
    LocationService? location,
    MapFocusService? focus,
    NavigationService? navigation,
    VoidCallback? close,
  }) : _close = close,
       _search = search ?? locator<SearchService>(),
       _location = location ?? locator<LocationService>(),
       _focus = focus ?? locator<MapFocusService>(),
       _navigation = navigation ?? locator<NavigationService>();

  /// How long the typing pauses before a search is sent.
  static const debounce = Duration(milliseconds: 300);

  final SearchService _search;
  final LocationService _location;
  final MapFocusService _focus;
  final NavigationService _navigation;
  final VoidCallback? _close;

  Timer? _timer;
  int _searches = 0;
  String _query = '';
  SearchResults? _results;
  SearchStatus _status = SearchStatus.empty;
  int? _highlighted;

  /// What the rider has typed, trimmed.
  String get query => _query;

  SearchStatus get status => _status;

  /// The matching lines, in the server's order.
  List<BusLine> get lines => _results?.lines ?? const [];

  /// The matching stops, in the server's order.
  List<StopSummary> get stops => _results?.stops ?? const [];

  /// The highlighted result, counting the [lines] and then the [stops], or
  /// null when none is.
  int? get highlighted => _highlighted;

  int get _resultCount => lines.length + stops.length;

  /// Takes the field's new text: searches once the typing has paused for
  /// [debounce], and drops any answer still to come for earlier text.
  void onQueryChanged(String text) {
    _timer?.cancel();
    _searches++;
    _query = text.trim();
    _results = null;
    _highlighted = null;
    if (_query.isEmpty) {
      _status = SearchStatus.empty;
    } else if (_query.length < SearchService.minQueryLength) {
      _status = SearchStatus.short;
    } else {
      _status = SearchStatus.searching;
      _timer = Timer(debounce, _run);
    }
    notifyListeners();
  }

  /// Asks again after a failure.
  void retry() {
    if (_status != SearchStatus.failed) return;
    _status = SearchStatus.searching;
    notifyListeners();
    _run();
  }

  Future<void> _run() async {
    _timer = null;
    final mine = ++_searches;
    final near = _location.position ?? _search.mapCentre.value;
    SearchResults? results;
    try {
      results = await _search.search(
        _query,
        nearLat: near.latitude,
        nearLon: near.longitude,
      );
    } on Object {
      results = null;
    }
    if (mine != _searches) return;
    _results = results;
    _highlighted = null;
    _status = results == null ? SearchStatus.failed : SearchStatus.done;
    notifyListeners();
  }

  /// Moves the highlight [by] results, down for positive, from the first
  /// when none is highlighted, and no further than the first or the last.
  /// Returns false when there are no results to move through.
  bool moveHighlight(int by) {
    final count = _resultCount;
    if (count == 0) return false;
    final from = _highlighted ?? (by > 0 ? -1 : 0);
    final to = (from + by).clamp(0, count - 1);
    if (to == _highlighted) return true;
    _highlighted = to;
    notifyListeners();
    return true;
  }

  /// Opens the highlighted result, or the first when none is. Returns
  /// false when there is none to open.
  bool openHighlighted() {
    final index = _highlighted ?? 0;
    final lines = this.lines;
    final stops = this.stops;
    if (index < lines.length) {
      openLine(lines[index]);
      return true;
    }
    if (index - lines.length < stops.length) {
      openStop(stops[index - lines.length].stop.naptanId);
      return true;
    }
    return false;
  }

  /// Back to the map, showing [line] outbound.
  void openLine(BusLine line) {
    _leave();
    _focus.push(RouteFocus(line.lineId, RouteDirection.outbound));
  }

  /// Back to the map, showing the stop [naptanId].
  void openStop(String naptanId) {
    _leave();
    _focus.push(StopFocus(naptanId));
  }

  void _leave() {
    final close = _close;
    if (close != null) {
      close();
    } else {
      _navigation.back<void>();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searches++;
    super.dispose();
  }
}
