import 'package:flutter/widgets.dart';

/// Builds [builder], first handing [onDependencies] the context each time
/// an inherited value it or [builder] reads changes, such as the window's
/// size. So a view model takes what it needs from them before the build
/// that reads it back, rather than being told on every build.
class DependenciesBuilder extends StatefulWidget {
  const DependenciesBuilder({
    super.key,
    required this.onDependencies,
    required this.builder,
  });

  final void Function(BuildContext context) onDependencies;
  final WidgetBuilder builder;

  @override
  State<DependenciesBuilder> createState() => _DependenciesBuilderState();
}

class _DependenciesBuilderState extends State<DependenciesBuilder> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.onDependencies(context);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
