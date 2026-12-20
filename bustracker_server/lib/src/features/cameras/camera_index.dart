import 'dart:convert';

import 'package:bustracker_server/src/common/clock.dart';
import 'package:bustracker_server/src/common/content_hash.dart';
import 'package:bustracker_server/src/common/rechecked_snapshot.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/feeds/tfl/camera_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'camera_clips.dart';
import 'camera_matcher.dart';

/// The available traffic cameras held in memory, each matched to the stored
/// route shapes it lies beside.
///
/// One per process ([shared]). It reads a fingerprint of the camera table
/// at most once per [recheckEvery], and follows [NetworkIndex.shared] for
/// the route shapes; it rebuilds when either changes, so the hourly camera
/// refresh and the nightly network refresh both re-match. The camera
/// refresher also [invalidate]s it after each run. There is no match table.
class CameraIndex {
  CameraIndex({
    DateTime Function()? clock,
    Duration recheckEvery = const Duration(minutes: 1),
    this.clipsBaseUrl,
  }) {
    _snapshot = RecheckedSnapshot(
      read: _read,
      recheckEvery: recheckEvery,
      clock: clock ?? utcNow,
      failureMessage:
          'Camera index kept its last build: reading the cameras failed',
    );
  }

  /// The process's index, with clips where [CameraClips.baseUrl] says.
  /// Tests may replace it.
  static CameraIndex shared = CameraIndex(clipsBaseUrl: CameraClips.baseUrl);

  /// Where the app fetches clips from (`<clipsBaseUrl>/cams/<id>.mp4`);
  /// null when clips are off. Part of every [CameraSnapshot.version].
  final String? clipsBaseUrl;

  late final RecheckedSnapshot<CameraSnapshot> _snapshot;

  /// How long a built index is used before the camera table is checked
  /// again.
  Duration get recheckEvery => _snapshot.recheckEvery;

  /// The cameras as stored, matched to the route shapes as
  /// [NetworkIndex.shared] has them: at most [recheckEvery] out of date
  /// unless [invalidate]d.
  ///
  /// If reading the tables fails, the last index built is returned and the
  /// failure logged; with none built yet, the failure is thrown.
  Future<CameraSnapshot> current(Session session) async {
    final fresh = _snapshot.fresh;
    if (fresh != null) {
      final network = await NetworkIndex.shared.current(session);
      if (network.fingerprint == fresh.networkFingerprint) return fresh;
    }
    return _snapshot.check(session);
  }

  /// The index [current] would return without reading a table, for the
  /// image route, which then needs no session; null when either index
  /// would read one.
  CameraSnapshot? get warm {
    final fresh = _snapshot.fresh;
    final network = NetworkIndex.shared.warm;
    if (fresh == null || network == null) return null;
    return network.fingerprint == fresh.networkFingerprint ? fresh : null;
  }

  /// Makes the next [current] check the camera table, as after a refresh.
  void invalidate() => _snapshot.invalidate();

  /// The URL of the still of camera [cameraId] on TfL's JamCam bucket, or
  /// null when no available camera has that id. The URL always passed
  /// `isJamCamAsset` when it was stored.
  Future<Uri?> imageUrlOf(Session session, String cameraId) async =>
      (await current(session)).imageUrlOf(cameraId);

  /// The URL of the clip of camera [cameraId] on TfL's JamCam bucket, or
  /// null when no available camera has that id; as [imageUrlOf].
  Future<Uri?> videoUrlOf(Session session, String cameraId) async =>
      (await current(session)).videoUrlOf(cameraId);

  Future<CameraSnapshot> _read(
    Session session,
    CameraSnapshot? previous,
  ) async {
    final network = await NetworkIndex.shared.current(session);
    final rows = await session.db.unsafeQuery(_cameraFingerprintQuery);
    final fingerprint = '${rows.first.first}';
    if (previous != null &&
        previous.cameraFingerprint == fingerprint &&
        previous.networkFingerprint == network.fingerprint) {
      return previous;
    }
    return _load(session, fingerprint, network);
  }

  Future<CameraSnapshot> _load(
    Session session,
    String cameraFingerprint,
    NetworkSnapshot network,
  ) async {
    final cameras = await TrafficCamera.db.find(
      session,
      where: (t) => t.available.equals(true),
      orderBy: (t) => t.cameraId,
    );
    final matcher = CameraMatcher(cameras);
    return CameraSnapshot._(
      cameraFingerprint: cameraFingerprint,
      networkFingerprint: network.fingerprint,
      cameras: cameras,
      routes: {
        for (final route in network.routes)
          _key(route.lineId, route.direction): (
            routeVersion: route.version,
            cameras: matcher.along(route.shape.points),
          ),
      },
      clipsBaseUrl: clipsBaseUrl,
    );
  }
}

/// Every camera row's id and last change: if neither moved, nothing the
/// index holds about cameras did.
const String _cameraFingerprintQuery = '''
SELECT md5(COALESCE(string_agg(
  "cameraId" || ' ' || "updatedAt"::text, ',' ORDER BY "cameraId"), ''))
FROM traffic_camera
''';

/// The cameras beside one route shape, and the shape's version.
typedef RouteCameraMatch = ({String routeVersion, List<RouteCamera> cameras});

/// The cameras as one [CameraIndex] build read them. Immutable, so it may
/// be held across awaits.
class CameraSnapshot {
  CameraSnapshot._({
    required this.cameraFingerprint,
    required this.networkFingerprint,
    required List<TrafficCamera> cameras,
    required Map<String, RouteCameraMatch> routes,
    required this.clipsBaseUrl,
  }) : cameras = List.unmodifiable(cameras),
       version = cameraListVersion(cameras, clipsBaseUrl: clipsBaseUrl),
       _routes = routes,
       _imageUrls = _assetUrls(cameras, (c) => c.imageUrl),
       _videoUrls = _assetUrls(cameras, (c) => c.videoUrl);

  /// What the camera table looked like when this was read.
  final String cameraFingerprint;

  /// The [NetworkSnapshot.fingerprint] of the route shapes matched against.
  final String networkFingerprint;

  /// The available cameras, by camera id.
  final List<TrafficCamera> cameras;

  /// The version of [cameras] and [clipsBaseUrl]; see [cameraListVersion].
  final String version;

  /// Where the app fetches clips from; null when clips are off.
  final String? clipsBaseUrl;

  final Map<String, RouteCameraMatch> _routes;
  final Map<String, Uri> _imageUrls;
  final Map<String, Uri> _videoUrls;

  /// The cameras beside the stored route of [lineId] in [direction], in
  /// order along it; null when no shape is stored for it.
  RouteCameraMatch? along(String lineId, RouteDirection direction) =>
      _routes[_key(lineId, direction)];

  /// The still of available camera [cameraId]; null for any other id.
  Uri? imageUrlOf(String cameraId) => _imageUrls[cameraId];

  /// The clip of available camera [cameraId]; null for any other id.
  Uri? videoUrlOf(String cameraId) => _videoUrls[cameraId];

  /// Each camera's URL as [urlOf] gives it, kept only when it is on the
  /// JamCam bucket ([isJamCamAsset]), checked again here although the
  /// refresh stores no other.
  static Map<String, Uri> _assetUrls(
    List<TrafficCamera> cameras,
    String? Function(TrafficCamera camera) urlOf,
  ) => {
    for (final camera in cameras)
      if (Uri.tryParse(urlOf(camera) ?? '') case final url?
          when isJamCamAsset(url))
        camera.cameraId: url,
  };
}

/// A content hash of the cameras served and where clips come from,
/// independent of row order: [fnv1a64Hex] over their canonical JSON. The
/// same cameras and [clipsBaseUrl] give the same version on any run, so
/// turning clips on or off reaches apps that cached the list.
String cameraListVersion(
  Iterable<TrafficCamera> cameras, {
  String? clipsBaseUrl,
}) {
  final sorted = cameras.toList()
    ..sort((a, b) => a.cameraId.compareTo(b.cameraId));
  final canonical = jsonEncode([
    clipsBaseUrl,
    for (final c in sorted)
      [
        c.cameraId,
        c.name,
        c.view,
        c.lat,
        c.lon,
        c.updatedAt.toUtc().toIso8601String(),
      ],
  ]);
  return fnv1a64Hex(canonical);
}

String _key(String lineId, RouteDirection direction) =>
    '$lineId/${direction.name}';
