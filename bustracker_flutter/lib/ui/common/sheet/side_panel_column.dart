import 'package:flutter/widgets.dart';

/// Which of a wide window's side panel columns the sheet under it is in.
/// The second column's X goes back one level, closing that column; any
/// other sheet's X closes every focus back to Nearby.
class SidePanelColumn extends InheritedWidget {
  const SidePanelColumn({
    super.key,
    required this.second,
    required super.child,
  });

  /// Whether this is the second of two columns.
  final bool second;

  /// Whether [context]'s sheet is in the second of two columns.
  static bool isSecond(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SidePanelColumn>()?.second ??
      false;

  @override
  bool updateShouldNotify(SidePanelColumn oldWidget) =>
      second != oldWidget.second;
}
