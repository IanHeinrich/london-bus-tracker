import 'dart:ui' show FlutterView;

import 'package:bustracker_flutter/app/app.router.dart';
import 'package:bustracker_flutter/ui/common/layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// The pages that open as a dialog on a wide window; the rest stay full
/// pages.
const _dialogPages = {Routes.attributionView};

/// The widest a page dialog gets.
const _dialogMaxWidth = 560.0;

/// The share of the window's height a page dialog may take.
const _dialogMaxHeightShare = 0.85;

/// Gives [onGenerateRoute]'s route for Attribution a dialog over the page
/// below when the window is wide, and leaves every other route, and this
/// one on a phone, as [onGenerateRoute] made them. The dialog keeps the
/// route's settings, so its name and the browser's address are the page's.
///
/// [view] is the window, by default the app's first.
Route<dynamic>? onGenerateRouteWithDialogs(
  Route<dynamic>? Function(RouteSettings settings) onGenerateRoute,
  RouteSettings settings, {
  FlutterView? view,
}) {
  final route = onGenerateRoute(settings);
  final name = settings.name;
  if (route is! MaterialPageRoute ||
      name == null ||
      !_dialogPages.contains(name)) {
    return route;
  }
  final window =
      view ?? SchedulerBinding.instance.platformDispatcher.views.first;
  if (window.physicalSize.width / window.devicePixelRatio <
      wideLayoutBreakpoint) {
    return route;
  }
  return _PageDialogRoute(
    settings: settings,
    barrierDismissible: true,
    barrierLabel: 'Close',
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (context, animation, secondaryAnimation) => Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: _PageDialog(child: Builder(builder: route.builder)),
    ),
    transitionBuilder: (context, animation, secondaryAnimation, child) =>
        FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
  );
}

/// A dialog route whose barrier dims in the theme's scrim, which it can
/// only read once it is on a navigator.
class _PageDialogRoute extends RawDialogRoute<dynamic> {
  _PageDialogRoute({
    required super.pageBuilder,
    super.barrierDismissible,
    super.barrierLabel,
    super.transitionDuration,
    super.transitionBuilder,
    super.settings,
  });

  @override
  Color? get barrierColor => switch (navigator?.context) {
    final context? => Theme.of(
      context,
    ).colorScheme.scrim.withValues(alpha: 0.54),
    null => null,
  };
}

/// A page held to a rounded card over the dimmed page below it: at most 560
/// wide and 85% of the window's height.
class _PageDialog extends StatelessWidget {
  const _PageDialog({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * _dialogMaxHeightShare;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _dialogMaxWidth),
          child: SizedBox(
            height: height,
            child: Material(
              elevation: 8,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
