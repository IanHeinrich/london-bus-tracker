// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// StackedLocatorGenerator
// **************************************************************************

// ignore_for_file: public_member_api_docs, implementation_imports, depend_on_referenced_packages

import 'package:stacked_services/src/dialog/dialog_service.dart';
import 'package:stacked_services/src/navigation/navigation_service.dart';
import 'package:stacked_shared/stacked_shared.dart';

import '../services/api_service.dart';
import '../services/appearance_service.dart';
import '../services/arrivals_service.dart';
import '../services/camera_clip_player.dart';
import '../services/favourites_service.dart';
import '../services/install_service.dart';
import '../services/line_status_service.dart';
import '../services/live_service.dart';
import '../services/location_service.dart';
import '../services/map_focus_service.dart';
import '../services/map_style_service.dart';
import '../services/network_service.dart';
import '../services/route_shape_service.dart';
import '../services/search_service.dart';
import '../services/traffic_camera_images.dart';
import '../services/traffic_camera_service.dart';
import '../services/update_service.dart';

final locator = StackedLocator.instance;

Future<void> setupLocator({
  String? environment,
  EnvironmentFilter? environmentFilter,
}) async {
  // Register environments
  locator.registerEnvironment(
    environment: environment,
    environmentFilter: environmentFilter,
  );

  // Register dependencies
  locator.registerLazySingleton(() => NavigationService());
  locator.registerLazySingleton(() => DialogService());
  locator.registerLazySingleton(() => MapStyleService());
  locator.registerLazySingleton(() => ApiService());
  locator.registerLazySingleton(() => LiveService());
  locator.registerLazySingleton(() => RouteShapeService());
  locator.registerLazySingleton(() => MapFocusService());
  locator.registerLazySingleton(() => NetworkService());
  locator.registerLazySingleton(() => ArrivalsService());
  locator.registerLazySingleton(() => FavouritesService());
  locator.registerLazySingleton(() => SearchService());
  locator.registerLazySingleton(() => AppearanceService());
  locator.registerLazySingleton(() => LocationService());
  locator.registerLazySingleton(() => InstallService());
  locator.registerLazySingleton(() => UpdateService());
  locator.registerLazySingleton(() => TrafficCameraService());
  locator.registerLazySingleton(() => TrafficCameraImages());
  locator.registerLazySingleton(() => LineStatusService());
  locator.registerLazySingleton<CameraClipPlayer>(
    () => VideoCameraClipPlayer(),
  );
}
