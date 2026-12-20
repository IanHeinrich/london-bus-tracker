import 'dart:async';

import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart'
    show BusHits;
import 'package:bustracker_flutter/ui/common/hover/hovered.dart';
import 'package:bustracker_flutter/ui/common/hover/stop_peeks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// The map's hover card: what it is about, and where the pointer was, in
/// the map's coordinates, when it came to it.
typedef HoverCardAt = ({Hovered target, Offset at});

/// The one thing a mouse pointer highlights on the map at a time, a bus
/// ([bus]), a stop ([stop]) or a traffic camera ([camera]), shared by the
/// side panel's lists and the map itself so both draw the same highlight.
///
/// A list row reports its bus, stop or camera as the pointer comes and
/// goes ([enter], [leave]). Over the map, what the pointer is over is
/// picked against where the bus layer last painted its buses ([BusHits]),
/// then the stop marker the pointer is in ([mapStopHovered]), then the
/// camera marker ([mapCameraHovered]), as they are drawn: a bus drawn over
/// a stop wins, but not over the stop drawn above the buses ([stopOnTop]),
/// as a click there opens the stop. It is picked:
///
/// * on a move ([mapPointerMoved]), at once for the first move since the
///   last frame and after the next frame for any more, so at most once a
///   frame;
/// * after a frame in which the bus layer painted anew (the buses moved,
///   came or went, or the camera moved) while the pointer rests on the map,
///   at most every [recheckEvery], and after that wait if nothing else
///   paints, so a bus that drives off or vanishes loses its highlight.
///
/// A thing hovered on the map also gets the hover [card], and a stop's
/// card its next arrivals from [peeks]. A camera's card waits for the
/// pointer to rest on it for [cameraRest], so passing over cameras asks
/// for no pictures. A press on the map hides the card until the pointer
/// moves again, so a pan never drags it along.
///
/// Only a mouse hovers, so on a touch screen nothing here changes.
class MapHover {
  MapHover({required BusHits hits, this.peeks, String? Function()? stopOnTop})
    : _hits = hits,
      _stopOnTop = stopOnTop;

  final BusHits _hits;

  /// The stop drawn above the buses, if any.
  final String? Function()? _stopOnTop;

  /// A hovered stop's next arrivals and lines, for its card.
  final StopPeeks? peeks;

  /// How often at most a resting pointer is looked at again as the buses
  /// or the camera move under it.
  static const recheckEvery = Duration(milliseconds: 100);

  /// How long the pointer rests on a camera before its card shows.
  static const cameraRest = Duration(milliseconds: 150);

  final _bus = ValueNotifier<String?>(null);
  final _stop = ValueNotifier<String?>(null);
  final _camera = ValueNotifier<String?>(null);
  final _card = ValueNotifier<HoverCardAt?>(null);

  /// The bus highlighted, by plate, or null.
  ValueListenable<String?> get bus => _bus;

  /// The stop highlighted, by NaPTAN id, or null.
  ValueListenable<String?> get stop => _stop;

  /// The traffic camera highlighted, by id, or null.
  ValueListenable<String?> get camera => _camera;

  /// The card over the map for what the pointer is over there, or null.
  ValueListenable<HoverCardAt?> get card => _card;

  /// What is highlighted, as one of [bus], [stop] and [camera].
  Hovered? _target;

  /// Whether the highlight came from the pointer on the map rather than a
  /// list row.
  bool _fromMap = false;

  /// Where the pointer is over the map, or null when it is not.
  Offset? _pointer;

  /// The stop marker the pointer is in, if any.
  String? _stopUnder;

  /// The camera marker the pointer is in, if any.
  String? _cameraUnder;

  /// The wait before a camera's card shows, and the camera it is for.
  Timer? _cameraCard;
  HoveredCamera? _cameraCardFor;

  void _cancelCameraCard() {
    _cameraCard?.cancel();
    _cameraCard = null;
    _cameraCardFor = null;
  }

  /// Whether a press on the map holds the hover off until the next move.
  bool _pressed = false;

  /// Whether the pointer was looked at since the last frame, a later look
  /// being due after the next ([_pending]).
  bool _lookedThisFrame = false;
  bool _pending = false;

  /// Whether a callback waits for the end of the next frame.
  bool _watching = false;

  /// The bus layer's paint ([BusHits.version]) last looked at, when, and
  /// the wait for the next look when nothing paints.
  int? _seenVersion;
  Duration? _lastRecheck;
  Timer? _recheck;
  bool _disposed = false;

  /// The pointer is over [target]'s row in a list.
  void enter(Hovered target) {
    if (_disposed) return;
    _show(target, fromMap: false);
  }

  /// The pointer has left [target]'s row.
  void leave(Hovered target) {
    if (_disposed || _fromMap || target != _target) return;
    _show(null, fromMap: false);
  }

  /// The pointer moved over the map, to [at] in its coordinates.
  void mapPointerMoved(Offset at) {
    if (_disposed) return;
    _pointer = at;
    _pressed = false;
    _watch();
    if (_lookedThisFrame) {
      _lookAfterFrame();
    } else {
      _look();
    }
  }

  /// The pointer left the map, onto the panel or a button over it, or off
  /// the window.
  void mapPointerLeft() {
    if (_disposed) return;
    _pointer = null;
    _stopUnder = null;
    _cameraUnder = null;
    _pending = false;
    _cancelRecheck();
    if (_fromMap) _show(null, fromMap: true);
  }

  /// A button went down on the map: the card goes until the next move.
  void mapPointerDown() {
    if (_disposed) return;
    _pressed = true;
    _pending = false;
    _cancelRecheck();
    if (_fromMap) _show(null, fromMap: true);
  }

  /// The pointer came into ([inside]) or left the marker of [naptanId].
  void mapStopHovered(String naptanId, bool inside) {
    if (_disposed) return;
    if (inside) {
      _stopUnder = naptanId;
    } else if (_stopUnder == naptanId) {
      _stopUnder = null;
    }
    if (_pointer != null && !_pressed) _lookAfterFrame();
  }

  /// The pointer came into ([inside]) or left the camera [cameraId]'s
  /// marker.
  void mapCameraHovered(String cameraId, bool inside) {
    if (_disposed) return;
    if (inside) {
      _cameraUnder = cameraId;
    } else if (_cameraUnder == cameraId) {
      _cameraUnder = null;
    }
    if (_pointer != null && !_pressed) _lookAfterFrame();
  }

  /// Drops the highlight, as when the focus changes.
  void clear() {
    if (_disposed) return;
    _show(null, fromMap: _fromMap);
  }

  /// Looks at the pointer once the next frame is done, asking for one only
  /// if none is coming.
  void _lookAfterFrame() {
    _pending = true;
    _watch();
    final scheduler = SchedulerBinding.instance;
    if (!scheduler.hasScheduledFrame) scheduler.scheduleFrame();
  }

  /// Runs [_afterFrame] when the next frame is done, while the pointer is
  /// on the map. Asks for no frame.
  void _watch() {
    if (_watching || _disposed || _pointer == null) return;
    _watching = true;
    SchedulerBinding.instance.addPostFrameCallback(_afterFrame);
  }

  void _afterFrame(Duration time) {
    _watching = false;
    if (_disposed || _pointer == null) return;
    _lookedThisFrame = false;
    if (!_pressed) {
      if (_pending) {
        _look(time);
      } else if (_hits.version != _seenVersion) {
        final last = _lastRecheck;
        if (last == null || time - last >= recheckEvery) {
          _look(time);
        } else {
          _recheck ??= Timer(recheckEvery - (time - last), () {
            _recheck = null;
            if (!_disposed && _pointer != null && !_pressed) _look();
          });
        }
      }
    }
    _watch();
  }

  void _cancelRecheck() {
    _recheck?.cancel();
    _recheck = null;
  }

  /// Picks what the pointer is over on the map: the bus painted there,
  /// else the stop it is in, else the camera it is in, else nothing; the
  /// stop drawn above the buses before any bus.
  void _look([Duration? time]) {
    _lookedThisFrame = true;
    _pending = false;
    _cancelRecheck();
    _seenVersion = _hits.version;
    if (time != null) _lastRecheck = time;
    final at = _pointer;
    if (_disposed || at == null || _pressed) return;
    final under = _stopUnder;
    final onTop = under != null && under == _stopOnTop?.call();
    final plate = onTop ? null : _hits.at(at);
    if (plate != null) {
      _show(HoveredBus(plate), fromMap: true, at: at);
    } else if (under != null) {
      _show(HoveredStop(under), fromMap: true, at: at);
    } else if (_cameraUnder case final camera?) {
      _show(HoveredCamera(camera), fromMap: true, at: at);
    } else if (_fromMap) {
      _show(null, fromMap: true);
    }
  }

  void _show(Hovered? target, {required bool fromMap, Offset? at}) {
    _target = target;
    _fromMap = fromMap;
    final stop = target is HoveredStop ? target.naptanId : null;
    _bus.value = target is HoveredBus ? target.plate : null;
    _stop.value = stop;
    _camera.value = target is HoveredCamera ? target.cameraId : null;
    if (!fromMap || target == null || at == null) {
      _cancelCameraCard();
      _card.value = null;
    } else if (target is HoveredCamera) {
      // A camera's card waits for the pointer to rest, and then shows where
      // it rested.
      if (_card.value?.target != target && _cameraCardFor != target) {
        _card.value = null;
        _cancelCameraCard();
        _cameraCardFor = target;
        _cameraCard = Timer(cameraRest, () {
          _cameraCard = null;
          _cameraCardFor = null;
          final now = _pointer;
          if (_disposed || _target != target || !_fromMap) return;
          if (now == null || _pressed) return;
          _card.value = (target: target, at: now);
        });
      }
    } else if (_card.value?.target != target) {
      _cancelCameraCard();
      _card.value = (target: target, at: at);
    }
    peeks?.want(fromMap ? stop : null);
  }

  void dispose() {
    _disposed = true;
    _cancelRecheck();
    _cancelCameraCard();
    peeks?.dispose();
    _bus.dispose();
    _stop.dispose();
    _camera.dispose();
    _card.dispose();
  }
}

/// Hands the map's [MapHover] to the sheets over it, whose rows highlight
/// their bus or stop.
class MapHoverScope extends InheritedWidget {
  const MapHoverScope({super.key, required this.hover, required super.child});

  final MapHover hover;

  /// The nearest scope's hover, or null outside the map. Does not
  /// subscribe [context] to changes.
  static MapHover? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MapHoverScope>()?.hover;

  @override
  bool updateShouldNotify(MapHoverScope oldWidget) =>
      !identical(oldWidget.hover, hover);
}
