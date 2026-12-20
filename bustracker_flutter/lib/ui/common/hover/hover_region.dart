import 'package:bustracker_flutter/ui/common/hover/hovered.dart';
import 'package:bustracker_flutter/ui/common/hover/map_hover.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Tells [onHover] when a mouse pointer comes into [child] (true) and
/// leaves it (false), showing [cursor] over it. Other pointers do not
/// hover, so on a touch screen it never calls.
///
/// The leaving goes to the [onHover] that was told of the coming, for the
/// [target] it was about. If [target] changes with the pointer inside, the
/// old one is told the pointer left and the new one that it came, once the
/// frame is done; so is a region removed with the pointer inside, which a
/// plain `MouseRegion` never tells.
class HoverRegion extends StatefulWidget {
  const HoverRegion({
    super.key,
    required this.onHover,
    this.target,
    this.cursor = MouseCursor.defer,
    required this.child,
  });

  final ValueChanged<bool>? onHover;

  /// What [onHover] is about; a change counts as leaving one thing for
  /// another.
  final Object? target;
  final MouseCursor cursor;
  final Widget child;

  @override
  State<HoverRegion> createState() => _HoverRegionState();
}

class _HoverRegionState extends State<HoverRegion> {
  /// Told of the pointer coming in, while it is inside; null outside.
  ValueChanged<bool>? _entered;
  bool _inside = false;

  void _enter(PointerEnterEvent event) {
    if (event.kind != PointerDeviceKind.mouse || _inside) return;
    _inside = true;
    final onHover = _entered = widget.onHover;
    onHover?.call(true);
  }

  void _exit(PointerExitEvent event) {
    if (!_inside) return;
    _inside = false;
    final entered = _entered;
    _entered = null;
    entered?.call(false);
  }

  @override
  void didUpdateWidget(HoverRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_inside) return;
    if (widget.target == oldWidget.target) {
      // The same thing: later news goes to the newest callback.
      if (_entered != null) _entered = widget.onHover;
      return;
    }
    final left = _entered;
    final entered = _entered = widget.onHover;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      left?.call(false);
      if (mounted && _inside && identical(_entered, entered)) {
        entered?.call(true);
      }
    });
  }

  @override
  void dispose() {
    final entered = _entered;
    if (_inside && entered != null) {
      SchedulerBinding.instance.addPostFrameCallback((_) => entered(false));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.cursor,
    onEnter: _enter,
    onExit: _exit,
    child: widget.child,
  );
}

/// A row in a sheet that highlights [target] on the map while a mouse
/// pointer is over it, through the map's [MapHoverScope]; nothing while
/// null. Outside the map it is just [child].
class HoverLink extends StatelessWidget {
  const HoverLink({super.key, required this.target, required this.child});

  final Hovered? target;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hover = MapHoverScope.maybeOf(context);
    if (hover == null) return child;
    final target = this.target;
    return HoverRegion(
      target: target,
      onHover: target == null
          ? null
          : (inside) => inside ? hover.enter(target) : hover.leave(target),
      child: child,
    );
  }
}

/// The map under [child]: reports a mouse pointer's moves over it to
/// [hover], and a press on it, and shows the click cursor while the card
/// is up for a bus. Rebuilds only the cursor when the card changes.
class MapHoverRegion extends StatelessWidget {
  const MapHoverRegion({super.key, required this.hover, required this.child});

  final MapHover hover;
  final Widget child;

  void _moved(PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    hover.mapPointerMoved(event.localPosition);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) => hover.mapPointerDown(),
      child: ValueListenableBuilder<HoverCardAt?>(
        valueListenable: hover.card,
        child: child,
        builder: (context, card, child) => MouseRegion(
          cursor: card?.target is HoveredBus
              ? SystemMouseCursors.click
              : MouseCursor.defer,
          onEnter: _moved,
          onHover: _moved,
          onExit: (_) => hover.mapPointerLeft(),
          child: child,
        ),
      ),
    );
  }
}
