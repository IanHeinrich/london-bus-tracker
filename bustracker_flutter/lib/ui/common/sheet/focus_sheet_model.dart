import 'package:bustracker_core/bustracker_core.dart' show MonotonicClock;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:stacked/stacked.dart';

/// The model of a sheet that shows one focus mode, [self]: its X, back and
/// the title's "show on the map".
abstract class FocusSheetModel<F extends MapFocus> extends BaseViewModel {
  FocusSheetModel({MapFocusService? focus})
    : focus = focus ?? locator<MapFocusService>();

  @protected
  final MapFocusService focus;

  /// The focus mode this sheet shows.
  @protected
  F get self;

  /// The X: closes every focus back to Nearby. Back goes one level.
  void close() => focus.reset();

  /// Back one level: to the mode this one was opened from, or the X in the
  /// second of a wide window's two columns, closing that column.
  void back() => focus.pop();

  /// Brings the sheet's selection back into view on the map.
  void showOnMap() => focus.recentreFrom(self);
}

/// The line colours of a sheet opened with colours of its own, such as a
/// stop's carried to a route or bus opened from it. In the first of a wide
/// window's two columns any line the second gives a colour to takes that
/// colour, so the sheet follows the modes and the focused stop's lines
/// once [followColumns] is called.
mixin ColumnLineColours<F extends MapFocus> on FocusSheetModel<F> {
  late final Map<String, int> _ownSlots = focus.lineSlotsOf(self);

  /// The line colours as the map draws them.
  @protected
  Map<String, int> get lineSlots => focus.slotsBeside(self, _ownSlots);

  /// [lineId]'s colour, as the map draws it.
  @protected
  Color colourOfLine(String lineId) => LineColours.ofLine(lineId, lineSlots);

  @protected
  void followColumns() {
    focus.addListener(_onColumnsChanged);
    focus.stopLines.addListener(_onColumnsChanged);
  }

  void _onColumnsChanged() {
    if (!disposed) notifyListeners();
  }

  @override
  void dispose() {
    focus.removeListener(_onColumnsChanged);
    focus.stopLines.removeListener(_onColumnsChanged);
    super.dispose();
  }
}

/// The live stream's state and the arrivals clock for a sheet of counting
/// times and freshness labels. Rebuilds only when [isReconnecting] changes
/// once [followConnection] is called, not for every live message.
mixin LiveTimes on BaseViewModel {
  @protected
  LiveService get liveService;

  @protected
  ArrivalsService get arrivalsService;

  MonotonicClock get clock => arrivalsService.clock;

  /// Ticks once a second for the freshness labels.
  Listenable get seconds => arrivalsService.seconds;

  bool get isReconnecting =>
      liveService.connection == LiveConnection.reconnecting;

  bool _reconnecting = false;

  @protected
  void followConnection() {
    _reconnecting = isReconnecting;
    liveService.addListener(_onLiveChanged);
  }

  void _onLiveChanged() {
    if (isReconnecting == _reconnecting) return;
    _reconnecting = isReconnecting;
    notifyListeners();
  }

  @override
  void dispose() {
    liveService.removeListener(_onLiveChanged);
    super.dispose();
  }
}

/// A favourites star that ignores taps while one is being saved.
mixin StarToggle on BaseViewModel {
  bool get isStarred;

  @protected
  Future<void> star();

  @protected
  Future<void> unstar();

  bool _starring = false;

  /// Stars it, or unstars it. Returns why it could not, or null.
  Future<Object?> toggleStar() async {
    if (_starring) return null;
    _starring = true;
    try {
      if (isStarred) {
        await unstar();
      } else {
        await star();
      }
      return null;
    } on Object catch (error) {
      return error;
    } finally {
      _starring = false;
    }
  }
}
