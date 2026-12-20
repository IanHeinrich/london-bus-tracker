import 'package:stacked/stacked_annotations.dart';
import 'package:stacked_services/stacked_services.dart';

import 'package:bustracker_flutter/features/map/views/map/map_view.dart';

import 'package:bustracker_flutter/services/map_style_service.dart';

import 'package:bustracker_flutter/services/api_service.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/route_shape_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/network_service.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/services/favourites_service.dart';
import 'package:bustracker_flutter/services/search_service.dart';
import 'package:bustracker_flutter/services/appearance_service.dart';
import 'package:bustracker_flutter/services/location_service.dart';
import 'package:bustracker_flutter/services/install_service.dart';
import 'package:bustracker_flutter/services/update_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:bustracker_flutter/services/line_status_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_images.dart';
import 'package:bustracker_flutter/services/camera_clip_player.dart';
import 'package:bustracker_flutter/features/startup/views/startup/startup_view.dart';

import 'package:bustracker_flutter/features/search/views/search/search_view.dart';
import 'package:bustracker_flutter/features/attribution/views/attribution/attribution_view.dart';

// @stacked-import

@StackedApp(
  routes: [
    // The paths are the web app's addresses: the map is the home page.
    // Every launch goes through startup first (main.dart), whatever the
    // address, which then opens the page asked for.
    MaterialRoute(page: StartupView, path: '/startup'),
    MaterialRoute(page: MapView, path: '/'),
    MaterialRoute(page: SearchView, path: '/search'),
    MaterialRoute(page: AttributionView, path: '/attribution'),
    // @stacked-route
  ],
  dependencies: [
    LazySingleton<NavigationService>(classType: NavigationService),
    LazySingleton<DialogService>(classType: DialogService),
    LazySingleton<MapStyleService>(classType: MapStyleService),
    LazySingleton<ApiService>(classType: ApiService),
    LazySingleton<LiveService>(classType: LiveService),
    LazySingleton<RouteShapeService>(classType: RouteShapeService),
    LazySingleton<MapFocusService>(classType: MapFocusService),
    LazySingleton<NetworkService>(classType: NetworkService),
    LazySingleton<ArrivalsService>(classType: ArrivalsService),
    LazySingleton<FavouritesService>(classType: FavouritesService),
    LazySingleton<SearchService>(classType: SearchService),
    LazySingleton<AppearanceService>(classType: AppearanceService),
    LazySingleton<LocationService>(classType: LocationService),
    LazySingleton<InstallService>(classType: InstallService),
    LazySingleton<UpdateService>(classType: UpdateService),
    LazySingleton<TrafficCameraService>(classType: TrafficCameraService),
    LazySingleton<TrafficCameraImages>(classType: TrafficCameraImages),
    LazySingleton<LineStatusService>(classType: LineStatusService),
    LazySingleton<VideoCameraClipPlayer>(
      classType: VideoCameraClipPlayer,
      asType: CameraClipPlayer,
    ),
    // @stacked-service
  ],
)
class App {}
