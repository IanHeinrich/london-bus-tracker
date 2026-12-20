import 'package:latlong2/latlong.dart';

import 'fake_network_endpoint.dart';

/// Angel Station, the stop the stop sheet's tests open.
const angel = '490000007F';
const angelAt = LatLng(51.5320, -0.1060);

/// Catalogues Angel Station on [network], served by the 38 and the 73.
void addAngelStation(FakeNetworkEndpoint network) => network
  ..addStop(
    angel,
    'Angel Station',
    lat: angelAt.latitude,
    lon: angelAt.longitude,
    letter: 'F',
    towards: 'Oxford Circus',
    lines: ['38', '73'],
  )
  ..addLine('38')
  ..addLine('73');
