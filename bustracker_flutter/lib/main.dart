import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/app/app.router.dart';
import 'package:bustracker_flutter/app/page_dialog_route.dart';
import 'package:bustracker_flutter/features/startup/views/startup/startup_view.dart';
import 'package:bustracker_flutter/services/appearance_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/live_bus_positions.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/synthetic_bus_fleet.dart';
import 'package:bustracker_flutter/ui/common/busy_notice.dart';
import 'package:bustracker_flutter/ui/common/fps_overlay.dart';
import 'package:bustracker_flutter/ui/common/update_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:stacked_services/stacked_services.dart';

/// `--dart-define=BUS_STRESS=500` fills the map with that many made-up
/// moving buses instead of the live ones, to measure the bus layer.
const _stressBuses = int.fromEnvironment('BUS_STRESS');

/// `--dart-define=SHOW_FPS=true` shows frame times; stress mode always does.
const _showFps = bool.fromEnvironment('SHOW_FPS') || _stressBuses > 0;

Future<void> main() async {
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  await setupLocator();
  await locator<AppearanceService>().load();
  runApp(
    MainApp(
      buses: _stressBuses > 0
          ? SyntheticBusFleet(count: _stressBuses)
          : LiveBusPositions(),
      showFps: _showFps,
    ),
  );
}

class MainApp extends StatelessWidget {
  const MainApp({super.key, required this.buses, this.showFps = false});

  /// The buses every map draws.
  final BusPositionsProvider buses;

  /// Whether to show the frame-time readout over every screen.
  final bool showFps;

  @override
  Widget build(BuildContext context) {
    final appearance = locator<AppearanceService>();
    return ListenableBuilder(
      listenable: appearance,
      builder: (context, _) => MaterialApp(
        title: 'London Bus Tracker',
        theme: buildAppTheme(Brightness.light),
        darkTheme: buildAppTheme(Brightness.dark),
        themeMode: appearance.themeMode,
        initialRoute: Routes.startupView,
        onGenerateInitialRoutes: _startupFirst,
        onGenerateRoute: _onGenerateRoute,
        navigatorKey: StackedService.navigatorKey,
        navigatorObservers: [StackedService.routeObserver],
        builder: (context, child) => UpdateNotice(
          child: BusyNotice(
            child: BusPositionsScope(
              buses: buses,
              child: showFps
                  ? Stack(children: [child!, const FpsOverlay()])
                  : child!,
            ),
          ),
        ),
      ),
    );
  }

  /// The app's routes, with Attribution as a dialog on a wide window.
  static Route<dynamic>? _onGenerateRoute(RouteSettings settings) =>
      onGenerateRouteWithDialogs(StackedRouter().onGenerateRoute, settings);

  /// Every launch starts on startup, which goes on to [requested]: on the
  /// web the browser's address, on a phone the startup route itself.
  static List<Route<dynamic>> _startupFirst(String requested) => [
    MaterialPageRoute<dynamic>(
      settings: const RouteSettings(name: Routes.startupView),
      builder: (context) => StartupView(requested: requested),
    ),
  ];
}
