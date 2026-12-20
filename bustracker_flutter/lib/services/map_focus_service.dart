import 'dart:collection';

import 'package:bustracker_client/bustracker_client.dart' show RouteDirection;
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/foundation.dart';
import 'package:stacked/stacked.dart';

/// What the one map is showing, which decides its bottom sheet.
sealed class MapFocus {
  const MapFocus();
}

/// Home: the stops near the rider and their favourites.
final class NearbyFocus extends MapFocus {
  const NearbyFocus();

  @override
  bool operator ==(Object other) => other is NearbyFocus;

  @override
  int get hashCode => (NearbyFocus).hashCode;

  @override
  String toString() => 'NearbyFocus()';
}

/// One stop and the buses due at it.
final class StopFocus extends MapFocus {
  const StopFocus(this.naptanId);

  final String naptanId;

  @override
  bool operator ==(Object other) =>
      other is StopFocus && other.naptanId == naptanId;

  @override
  int get hashCode => Object.hash(StopFocus, naptanId);

  @override
  String toString() => 'StopFocus($naptanId)';
}

/// One line in one direction.
final class RouteFocus extends MapFocus {
  const RouteFocus(this.lineId, this.direction);

  final String lineId;
  final RouteDirection direction;

  @override
  bool operator ==(Object other) =>
      other is RouteFocus &&
      other.lineId == lineId &&
      other.direction == direction;

  @override
  int get hashCode => Object.hash(RouteFocus, lineId, direction);

  @override
  String toString() => 'RouteFocus($lineId, ${direction.name})';
}

/// One bus, followed by the camera. [fromStop] is the NaPTAN id of the stop
/// it was opened from, whose arrival range the sheet shows.
final class BusFocus extends MapFocus {
  const BusFocus(this.plate, {this.fromStop});

  final String plate;
  final String? fromStop;

  @override
  bool operator ==(Object other) =>
      other is BusFocus && other.plate == plate && other.fromStop == fromStop;

  @override
  int get hashCode => Object.hash(BusFocus, plate, fromStop);

  @override
  String toString() => 'BusFocus($plate, fromStop: $fromStop)';
}

/// One traffic camera, by TfL's id (`00001.07450`). [from] is the bus or
/// route it was opened from, whose line its sheet places it on; null when
/// it was opened on its own, from the map.
///
/// Named for TfL's cameras, not flutter_map's `MapCamera`, the map's view.
final class CameraFocus extends MapFocus {
  const CameraFocus(this.cameraId, {this.from});

  final String cameraId;

  /// A [BusFocus] or [RouteFocus], or null.
  final MapFocus? from;

  @override
  bool operator ==(Object other) =>
      other is CameraFocus && other.cameraId == cameraId && other.from == from;

  @override
  int get hashCode => Object.hash(CameraFocus, cameraId, from);

  @override
  String toString() => 'CameraFocus($cameraId, from: $from)';
}

/// The lines at a focused stop, in the order its sheet lists them (which
/// is the order their colours are kept apart in), and the one its chips
/// filter to.
@immutable
class StopLines {
  const StopLines(this.naptanId, this.lineIds, {this.filter});

  final String naptanId;

  /// Lower-case line ids.
  final List<String> lineIds;

  /// The one line shown, or null for every line.
  final String? filter;

  @override
  bool operator ==(Object other) =>
      other is StopLines &&
      other.naptanId == naptanId &&
      listEquals(other.lineIds, lineIds) &&
      other.filter == filter;

  @override
  int get hashCode => Object.hash(naptanId, Object.hashAll(lineIds), filter);
}

/// The stack of focus modes the map has been through, Nearby at the bottom.
///
/// Back pops the top mode before it leaves the map ([canPop]). Listeners
/// are told whenever [current] changes.
///
/// It also carries what a focus mode's sheet tells the map: the focused
/// stop's lines and filter ([stopLines]), and the rider asking to go back
/// to the selection ([recentreRequests]); and with each mode, the line
/// colours it was opened with ([lineSlots]).
class MapFocusService with ListenableServiceMixin {
  final _stack = <MapFocus>[const NearbyFocus()];
  final _slots = <Map<String, int>>[const {}];
  final _stopLines = ValueNotifier<StopLines?>(null);
  final _recentres = ValueNotifier<int>(0);

  /// The focused stop's lines as its sheet last told them, or null. Cleared
  /// whenever [current] changes.
  ValueListenable<StopLines?> get stopLines => _stopLines;

  /// The palette slots, by lower-case line id, that [current] was opened
  /// with: a stop's, carried to a route or bus opened from it and on from
  /// there, so a line keeps the colour the stop gave it. Empty for a mode
  /// opened fresh, whose lines take their own colours.
  Map<String, int> get lineSlots => _slots.last;

  /// Counts the rider's asks to bring the selection back into view.
  ValueListenable<int> get recentreRequests => _recentres;

  /// The stop sheet's lines for [naptanId], keeping its filter. Ignored
  /// unless that stop is focused.
  void setStopLines(String naptanId, List<String> lineIds) {
    if (current != StopFocus(naptanId)) return;
    final held = _stopLines.value;
    _stopLines.value = StopLines(
      naptanId,
      List.unmodifiable(lineIds),
      filter: held?.naptanId == naptanId ? held?.filter : null,
    );
  }

  /// Shows only [lineId]'s buses at the focused stop [naptanId], or every
  /// line's when null.
  void filterStopLines(String naptanId, String? lineId) {
    if (current != StopFocus(naptanId)) return;
    final held = _stopLines.value;
    _stopLines.value = StopLines(
      naptanId,
      held?.naptanId == naptanId ? held!.lineIds : const [],
      filter: lineId,
    );
  }

  /// The line the focused stop [naptanId] is filtered to, or null.
  String? stopFilter(String naptanId) {
    final held = _stopLines.value;
    return held?.naptanId == naptanId ? held?.filter : null;
  }

  /// Asks the map to bring the selection back into view.
  void recentre() => _recentres.value++;

  /// Asks the map to bring [from]'s selection into view, from its sheet's
  /// title. From the mode under [current], as in the first of a wide
  /// window's two columns, first goes back to [from], closing the second
  /// column, so the map shows [from] and not [current].
  void recentreFrom(MapFocus from) {
    if (_isUnderCurrent(from)) pop();
    recentre();
  }

  /// The focused stop [naptanId]'s lines as its sheet last told them, or
  /// null while it has told none.
  List<String>? toldStopLines(String naptanId) {
    final told = _stopLines.value;
    return told != null && told.naptanId == naptanId && told.lineIds.isNotEmpty
        ? told.lineIds
        : null;
  }

  /// The palette slots the map draws [current]'s lines in: a focused
  /// stop's kept apart in the order its sheet told them ([stopLines]), or
  /// in [stopLinesUntilTold]'s until it has; else [lineSlots].
  Map<String, int> currentSlots({List<String> stopLinesUntilTold = const []}) {
    final top = current;
    if (top is! StopFocus) return lineSlots;
    return LineColours.slotsAt(
      toldStopLines(top.naptanId) ?? stopLinesUntilTold,
    );
  }

  /// The slots the sheet of [focus] draws its lines in: [own], its own,
  /// but any line [current] gives a colour to in that colour, so a line has
  /// one colour in both of a wide window's columns and on the map, which
  /// draws [current]. Just [own] for [current] itself.
  Map<String, int> slotsBeside(MapFocus focus, Map<String, int> own) {
    if (focus == current) return own;
    final top = currentSlots();
    return top.isEmpty ? own : {...own, ...top};
  }

  void _changed() {
    _stopLines.value = null;
    notifyListeners();
  }

  /// The mode the map is in.
  MapFocus get current => _stack.last;

  /// Every mode from Nearby up to [current].
  List<MapFocus> get stack => UnmodifiableListView(_stack);

  /// Whether there is a mode under [current] to go back to.
  bool get canPop => _stack.length > 1;

  /// Goes to [focus], keeping the current mode to come back to, with the
  /// line colours [lineSlots] it is opened with. Pushing the mode already
  /// shown changes nothing; Nearby is only ever the bottom.
  void push(MapFocus focus, {Map<String, int> lineSlots = const {}}) {
    if (focus == current) return;
    if (focus is NearbyFocus) {
      reset();
      return;
    }
    _stack.add(focus);
    _slots.add(Map.unmodifiable(lineSlots));
    _changed();
  }

  /// Goes back to the mode under [current]. Returns false, changing
  /// nothing, at Nearby.
  bool pop() {
    if (!canPop) return false;
    _stack.removeLast();
    _slots.removeLast();
    _changed();
    return true;
  }

  /// Swaps [current] for [focus], as switching a route's direction or
  /// tapping another bus does, keeping its [lineSlots]. At Nearby, pushes
  /// instead.
  void replace(MapFocus focus) {
    if (focus == current) return;
    if (!canPop || focus is NearbyFocus) {
      push(focus);
      return;
    }
    _stack[_stack.length - 1] = focus;
    _changed();
  }

  /// Whether [from] is the mode under [current], which a wide window's
  /// first column shows beside it.
  bool _isUnderCurrent(MapFocus from) =>
      from != current && canPop && _stack[_stack.length - 2] == from;

  /// The palette slots [focus] was opened with, as [lineSlots] gives
  /// them for [current]: those of the highest mode in the stack equal to
  /// it, else [lineSlots].
  Map<String, int> lineSlotsOf(MapFocus focus) {
    final at = _stack.lastIndexOf(focus);
    return at < 0 ? lineSlots : _slots[at];
  }

  /// Opens [focus], with the line colours [lineSlots], from the sheet of
  /// the mode [from]. From [current], as on a phone or in one column,
  /// pushes it. From the mode under [current], as in the first of a wide
  /// window's two columns, opens it in place of [current], so the second
  /// column switches rather than the stack going deeper.
  void openFrom(
    MapFocus from,
    MapFocus focus, {
    Map<String, int> lineSlots = const {},
  }) {
    if (!_isUnderCurrent(from)) {
      push(focus, lineSlots: lineSlots);
      return;
    }
    if (focus == current) return;
    if (focus is NearbyFocus) {
      reset();
      return;
    }
    if (focus == from) {
      pop();
      return;
    }
    _stack[_stack.length - 1] = focus;
    _slots[_slots.length - 1] = Map.unmodifiable(lineSlots);
    _changed();
  }

  /// Swaps the mode [from] for [focus], as [replace] does [current],
  /// keeping its [lineSlots]. When [from] is the mode under [current], as
  /// in the first of a wide window's two columns, [current] goes too: it
  /// was opened from [from], such as a stop picked on a route's other
  /// direction, and does not belong beside [focus]. So [focus] ends up the
  /// current mode, in the second column beside the mode under it.
  void replaceFrom(MapFocus from, MapFocus focus) {
    if (!_isUnderCurrent(from)) {
      replace(focus);
      return;
    }
    _stack.removeLast();
    _slots.removeLast();
    if (focus is NearbyFocus) {
      _stack.removeRange(1, _stack.length);
      _slots.removeRange(1, _slots.length);
    } else if (focus != current) {
      if (canPop) {
        _stack[_stack.length - 1] = focus;
      } else {
        _stack.add(focus);
        _slots.add(const {});
      }
    }
    _changed();
  }

  /// Back to Nearby alone.
  void reset() {
    if (_stack.length == 1) return;
    _stack.removeRange(1, _stack.length);
    _slots.removeRange(1, _slots.length);
    _changed();
  }

  /// Lets go of the notifiers, for a service being thrown away.
  void dispose() {
    _stopLines.dispose();
    _recentres.dispose();
  }
}
