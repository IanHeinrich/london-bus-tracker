import 'package:bustracker_flutter/features/camera/widgets/camera_layer/camera_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'fake_cameras_endpoint.dart';

/// Oxford St / Orchard St, just north east of the map's first centre.
const oxfordCamera = '00001.07450';
const oxfordCameraAt = LatLng(51.5080, -0.1270);

/// A second camera, further along the 73.
const angelCamera = '00001.08800';
const angelCameraAt = LatLng(51.5100, -0.1240);

/// Puts both cameras on the server, named as TfL's feed names them.
void addTwoCameras(FakeCamerasEndpoint cameras) => cameras
  ..addCamera(
    oxfordCamera,
    r'OXFORD ST\/ORCHARD ST',
    lat: oxfordCameraAt.latitude,
    lon: oxfordCameraAt.longitude,
    view: 'EAST-A40 twds Marble Arch',
  )
  ..addCamera(
    angelCamera,
    'Angel / Upper St',
    lat: angelCameraAt.latitude,
    lon: angelCameraAt.longitude,
    view: 'Home',
  );

/// [cameraId]'s marker on the map.
Finder cameraMarker(String cameraId) =>
    find.byKey(TrafficCameraLayer.keyFor(cameraId));
