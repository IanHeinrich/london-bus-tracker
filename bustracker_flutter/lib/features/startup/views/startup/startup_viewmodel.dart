import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/app/app.router.dart';
import 'package:stacked/stacked.dart';
import 'package:stacked_services/stacked_services.dart';

/// The first screen: gives way to the map at once. On the web it then opens
/// the page the browser asked for, over the page that page is normally
/// reached from, so back works as it does in the app. Any other address
/// opens the map.
class StartupViewModel extends BaseViewModel {
  StartupViewModel({
    this.requested = Routes.startupView,
    NavigationService? navigation,
  }) : _navigation = navigation ?? locator<NavigationService>();

  /// The address the app was opened at. On a phone it is always the
  /// startup route itself.
  final String requested;

  /// The pages each address lands on, bottom first.
  static const _pages = {
    Routes.searchView: [Routes.mapView, Routes.searchView],
    Routes.attributionView: [Routes.mapView, Routes.attributionView],
  };

  final NavigationService _navigation;

  void start() {
    final path = Uri.tryParse(requested)?.path ?? requested;
    final pages = _pages[path] ?? const [Routes.mapView];
    _navigation.replaceWith<void>(pages.first);
    for (final page in pages.skip(1)) {
      _navigation.navigateTo<void>(page);
    }
  }
}
