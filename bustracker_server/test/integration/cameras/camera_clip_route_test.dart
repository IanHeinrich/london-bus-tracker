import 'dart:io' show HttpDate;

import 'package:bustracker_server/src/features/cameras/camera_clips.dart';
import 'package:bustracker_server/src/features/cameras/camera_image_route.dart';
import 'package:bustracker_server/src/features/cameras/camera_index.dart';
import 'package:bustracker_server/src/features/cameras/camera_refresh_future_call.dart';
import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/feeds/jamcam/camera_image_source.dart';
import 'package:http/http.dart' as http;
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import '../support/fake_camera_image_source.dart';
import '../support/fake_camera_source.dart';
import '../support/fake_clock.dart';
import '../support/recording_log_writer.dart';
import '../test_tools/serverpod_test_tools.dart';

/// Camera ids only this suite uses.
String _camera(int n) => '99302.${n.toString().padLeft(5, '0')}';

final DateTime _modified = DateTime.utc(2026, 12, 13, 9, 58, 12);

/// A clip the size of a typical real one.
const int _clipLength = 117000;

void main() {
  recordLogs();

  withServerpod(
    'Given the camera clip route',
    // The route reads the cameras through sessions of its own, which see
    // only what is committed.
    rollbackDatabase: RollbackDatabase.disabled,
    (sessionBuilder, endpoints) {
      late FakeCameraImageSource bucket;
      late FakeCameraSource cameras;
      late FakeClock clock;
      late http.Client client;

      setUpAll(() => installCameraRoutes(Serverpod.instance));

      setUp(() async {
        bucket = FakeCameraImageSource();
        cameras = FakeCameraSource();
        clock = FakeClock(DateTime.utc(2026, 12, 13, 10));
        client = http.Client();
        ClientLimits.shared = ClientLimits(clock: clock.call);
        NetworkIndex.shared = NetworkIndex();
        CameraIndex.shared = CameraIndex();
        CameraRoutes.shared = CameraRoutes(source: bucket, clock: clock.call);

        for (final n in [1, 2]) {
          cameras.entries.add(
            jamCamEntry(_camera(n), lat: 51.5 + n / 1000, lon: -0.1),
          );
          bucket.files[jamCamStillUrl(_camera(n))] = JamCamFile(
            bytes: realStill(seed: n),
            lastModified: _modified,
          );
          bucket.files[jamCamClipUrl(_camera(n))] = JamCamFile(
            bytes: fakeClip(_clipLength),
            lastModified: _modified,
          );
        }
        await runCameraRefresh(
          sessionBuilder.build(),
          source: cameras,
          budget: TflBudget(),
        );
      });

      tearDown(() => client.close());

      Uri at(String path) =>
          Uri.parse('http://localhost:${Serverpod.instance.server.port}$path');

      /// A GET of [path] from the client at address [from].
      Future<http.Response> get(
        String path, {
        String from = '203.0.113.10',
        Map<String, String> headers = const {},
      }) => client.get(at(path), headers: {'x-client-ip': from, ...headers});

      String clip(int n) => '/cams/${_camera(n)}.mp4';

      test('when a clip is asked for whole then it comes with its length, '
          'byte ranges offered and no shared-cache lifetime', () async {
        final response = await get(clip(1));

        expect(response.statusCode, 200);
        expect(response.headers['content-type'], 'video/mp4');
        expect(response.headers['accept-ranges'], 'bytes');
        expect(response.headers['cache-control'], 'public, max-age=60');
        expect(response.headers['content-length'], '$_clipLength');
        expect(HttpDate.parse(response.headers['last-modified']!), _modified);
        expect(response.bodyBytes, fakeClip(_clipLength));

        final notModified = await get(
          clip(1),
          headers: {'if-modified-since': HttpDate.format(_modified)},
        );
        expect(notModified.statusCode, 304);
        expect(notModified.bodyBytes, isEmpty);

        final head = await client.head(
          at(clip(1)),
          headers: {'x-client-ip': '203.0.113.10'},
        );
        expect(head.statusCode, 200);
        expect(head.headers['content-length'], '$_clipLength');
        expect(head.headers['accept-ranges'], 'bytes');
        expect(head.bodyBytes, isEmpty);
      });

      test('when a player asks for byte ranges then each is served from one '
          'fetch of the clip', () async {
        final whole = fakeClip(_clipLength);
        Future<http.Response> range(
          String value, [
          Map<String, String>? more,
        ]) => get(clip(1), headers: {'range': value, ...?more});

        final probe = await range('bytes=0-1');
        expect(probe.statusCode, 206);
        expect(probe.headers['content-range'], 'bytes 0-1/$_clipLength');
        expect(probe.headers['content-length'], '2');
        expect(probe.bodyBytes, whole.sublist(0, 2));

        final rest = await range('bytes=100-');
        expect(rest.statusCode, 206);
        expect(
          rest.headers['content-range'],
          'bytes 100-${_clipLength - 1}/$_clipLength',
        );
        expect(rest.bodyBytes, whole.sublist(100));

        final tail = await range('bytes=-50');
        expect(tail.statusCode, 206);
        expect(
          tail.headers['content-range'],
          'bytes ${_clipLength - 50}-${_clipLength - 1}/$_clipLength',
        );
        expect(tail.bodyBytes, whole.sublist(_clipLength - 50));

        final clamped = await range('bytes=116990-999999');
        expect(clamped.statusCode, 206);
        expect(clamped.bodyBytes, whole.sublist(116990));

        final past = await range('bytes=$_clipLength-');
        expect(past.statusCode, 416);
        expect(past.headers['content-range'], 'bytes */$_clipLength');

        final several = await range('bytes=0-1,5-6');
        expect(several.statusCode, 200, reason: 'several ranges: whole clip');
        expect(several.bodyBytes, whole);

        final sameFile = await range('bytes=0-9', {
          'if-range': HttpDate.format(_modified),
        });
        expect(sameFile.statusCode, 206);
        final changed = await range('bytes=0-9', {
          'if-range': HttpDate.format(
            _modified.subtract(const Duration(minutes: 5)),
          ),
        });
        expect(changed.statusCode, 200, reason: 'If-Range of another file');

        expect(bucket.requestsFor(jamCamClipUrl(_camera(1))), 1);
      });

      test('when the bucket has only the short placeholder clip then the clip '
          'is a 404 saying so', () async {
        bucket.files[jamCamClipUrl(_camera(1))] = JamCamFile(
          bytes: fakeClip(12000),
          lastModified: _modified,
        );

        final response = await get(clip(1));

        expect(response.statusCode, 404);
        expect(response.headers['x-camera-state'], 'placeholder');
        expect(response.headers['cache-control'], 'public, max-age=60');
      });

      test('when the camera\'s still is the placeholder then its clip is a '
          'placeholder 404 without fetching the clip', () async {
        bucket.files[jamCamStillUrl(_camera(2))] = JamCamFile(
          bytes: placeholderStill(),
          lastModified: _modified,
        );
        expect((await get('/cams/${_camera(2)}.jpg')).statusCode, 404);

        final response = await get(clip(2));

        expect(response.statusCode, 404);
        expect(response.headers['x-camera-state'], 'placeholder');
        expect(bucket.requestsFor(jamCamClipUrl(_camera(2))), 0);
      });

      test('when an id is not an available camera then the clip is a 404 '
          'without reaching the bucket', () async {
        final response = await get('/cams/99999.99999.mp4');

        expect(response.statusCode, 404);
        expect(response.headers['cache-control'], 'public, max-age=300');
        expect(bucket.requests, isEmpty);
      });

      test('when one client asks for clips too often then it is told to wait, '
          'every range request counted', () async {
        for (var i = 0; i < Limits.cameraClips.burst; i++) {
          final response = await get(clip(1), headers: {'range': 'bytes=0-1'});
          expect(response.statusCode, 206);
        }

        final refused = await get(clip(1));

        expect(refused.statusCode, 429);
        expect(int.parse(refused.headers['retry-after']!), greaterThan(0));
        expect((await get(clip(1), from: '203.0.113.99')).statusCode, 200);
      });

      test('when clips are on then the camera list says where they are, and '
          'turning them on changes its version', () async {
        final off = (await endpoints.cameras.all(sessionBuilder))!;
        expect(off.clipsBaseUrl, isNull);

        CameraIndex.shared = CameraIndex(
          clipsBaseUrl: CameraClips.baseUrlFrom({
            CameraClips.environmentKey: ' https://media.example.test/ ',
          }),
        );
        final on = (await endpoints.cameras.all(sessionBuilder))!;

        expect(on.clipsBaseUrl, 'https://media.example.test');
        expect(on.version, isNot(off.version));
        expect(
          [for (final c in on.cameras) c.cameraId],
          [
            for (final c in off.cameras) c.cameraId,
          ],
        );
        expect(
          await endpoints.cameras.all(
            sessionBuilder,
            knownVersion: off.version,
          ),
          isNotNull,
          reason: 'an app that cached the list without clips gets it again',
        );
      });

      test('when the clips variable is unset, empty or not a web URL then '
          'clips are off', () {
        for (final environment in [
          <String, String>{},
          {CameraClips.environmentKey: ''},
          {CameraClips.environmentKey: '   '},
          {CameraClips.environmentKey: 'media.example.test'},
          {CameraClips.environmentKey: 'ftp://media.example.test'},
        ]) {
          expect(
            CameraClips.baseUrlFrom(environment),
            isNull,
            reason: '$environment',
          );
        }
      });
    },
  );
}
