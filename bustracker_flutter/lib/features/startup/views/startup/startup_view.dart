import 'package:bustracker_flutter/app/app.router.dart';
import 'package:bustracker_flutter/features/startup/views/startup/startup_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:stacked/stacked.dart';

class StartupView extends StackedView<StartupViewModel> {
  const StartupView({super.key, this.requested = Routes.startupView});

  /// The address the app was opened at, which it goes on to.
  final String requested;

  @override
  Widget builder(
    BuildContext context,
    StartupViewModel viewModel,
    Widget? child,
  ) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }

  @override
  StartupViewModel viewModelBuilder(BuildContext context) =>
      StartupViewModel(requested: requested);

  /// Navigates once the first frame is built: not while building it.
  @override
  void onViewModelReady(StartupViewModel viewModel) =>
      WidgetsBinding.instance.addPostFrameCallback((_) => viewModel.start());
}
