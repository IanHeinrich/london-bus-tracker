import 'package:bustracker_client/bustracker_client.dart';
import 'package:latlong2/latlong.dart';

import 'fake_network_endpoint.dart';

/// The stop the map's focus tests open, by Charing Cross, served by 38 and
/// 73.
const focusStop = 'cx';
const focusStopAt = LatLng(51.5080, -0.1270);

/// Where route 73 outbound starts and ends: due north for about 2 km.
const focusRouteStart = LatLng(51.5074, -0.1278);
const focusRouteEnd = LatLng(51.5254, -0.1278);

/// Puts on [network] the stop [focusStop], route 73 both ways, with stops
/// r1, r2 and r3 outbound, and route 38 running east past the stop.
void addFocusNetwork(FakeNetworkEndpoint network) => network
  ..addLine('38')
  ..addLine('73')
  ..addStop(
    focusStop,
    'Charing Cross',
    lat: focusStopAt.latitude,
    lon: focusStopAt.longitude,
    letter: 'K',
    lines: ['38', '73'],
  )
  ..addRoute(
    '73',
    [focusRouteStart, focusRouteEnd],
    stops: {
      'r1': focusRouteStart,
      'r2': const LatLng(51.5164, -0.1278),
      'r3': focusRouteEnd,
    },
  )
  ..addRoute('73', [
    focusRouteEnd,
    focusRouteStart,
  ], direction: RouteDirection.inbound)
  ..addRoute('38', [
    const LatLng(51.5080, -0.1400),
    const LatLng(51.5080, -0.1100),
  ]);
