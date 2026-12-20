import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/app/app.router.dart';
import 'package:bustracker_flutter/services/appearance_service.dart';
import 'package:bustracker_flutter/services/install_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:stacked/stacked.dart';
import 'package:stacked_services/stacked_services.dart';
import 'package:url_launcher/url_launcher.dart';

/// The one menu from the map: the appearance, whether the map shows
/// traffic cameras, and whether to offer installing the app. What its
/// other choices do is [AppMenuActions].
class AppMenuModel extends ReactiveViewModel {
  AppMenuModel({
    AppearanceService? appearance,
    InstallService? install,
    TrafficCameraService? cameras,
  }) : _appearance = appearance ?? locator<AppearanceService>(),
       _install = install ?? locator<InstallService>(),
       _cameras = cameras ?? locator<TrafficCameraService>();

  final AppearanceService _appearance;
  final InstallService _install;
  final TrafficCameraService _cameras;

  @override
  List<ListenableServiceMixin> get listenableServices => [
    _appearance,
    _install,
    _cameras,
  ];

  /// Whether the map shows traffic cameras, and the Bus and Route sheets
  /// their cards.
  bool get camerasShown => _cameras.shown;

  void setCamerasShown(bool shown) => _cameras.setShown(shown);

  ThemeMode get themeMode => _appearance.themeMode;

  void setThemeMode(ThemeMode mode) => _appearance.setThemeMode(mode);

  /// Whether to offer installing the app: on the web, when the browser has
  /// a way and it is not installed, even after Not now on the card.
  bool get canInstall => _install.canInstall;
}

/// What the menu's choices do once it has closed: the attribution, the
/// privacy page and installing the app. Holds no listeners, so it needs no
/// disposing.
class AppMenuActions {
  AppMenuActions({InstallService? install, NavigationService? navigation})
    : _install = install ?? locator<InstallService>(),
      _navigation = navigation ?? locator<NavigationService>();

  final InstallService _install;
  final NavigationService _navigation;

  /// The privacy page on the web host.
  static final privacyLink = Uri.parse(
    'https://londonbustracker.co.uk/privacy',
  );

  void openAttribution() =>
      _navigation.navigateTo<void>(Routes.attributionView);

  /// Opens the privacy page in the browser.
  Future<void> openPrivacy() async {
    try {
      await launchUrl(privacyLink, mode: LaunchMode.externalApplication);
    } on Object {
      // Nothing can open it.
    }
  }

  /// Shows the browser's install prompt if it gave one, and otherwise the
  /// steps for this browser through [showGuide].
  Future<void> install(
    Future<void> Function(InstallState state) showGuide,
  ) async {
    final state = _install.state;
    if (state == InstallState.promptable) return _install.install();
    if (state != InstallState.unavailable) await showGuide(state);
  }
}
