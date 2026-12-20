import 'dart:async';
import 'dart:io' show HttpDate;

import 'package:bustracker_server/src/features/cameras/camera_image_route.dart';
import 'package:bustracker_server/src/features/cameras/camera_index.dart';
import 'package:bustracker_server/src/features/cameras/camera_placeholder.dart';
import 'package:bustracker_server/src/features/cameras/camera_refresh_future_call.dart';
import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/feeds/jamcam/camera_image_source.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import '../support/fake_camera_image_source.dart';
import '../support/fake_camera_source.dart';
import '../support/fake_clock.dart';
import '../support/recording_log_writer.dart';
import '../test_tools/serverpod_test_tools.dart';

/// Camera ids only this suite uses.
String _camera(int n) => '99301.${n.toString().padLeft(5, '0')}';

final DateTime _modified = DateTime.utc(2026, 12, 13, 9, 58, 12);

/// The headers every `/cams` answer lets a page on another origin read.
const String _exposed =
    'Date, Last-Modified, X-Camera-State, Retry-After, Content-Range, '
    'Accept-Ranges';

void main() {
  recordLogs();

  withServerpod(
    'Given the camera still route',
    // The route reads the cameras through sessions of its own, which see
    // only what is committed.
    rollbackDatabase: RollbackDatabase.disabled,
    (sessionBuilder, endpoints) {
      late FakeCameraImageSource bucket;
      late FakeCameraSource cameras;
      late FakeClock clock;
      late http.Client client;

      setUpAll(() => installCameraRoutes(Serverpod.instance));

      setUp(() {
        bucket = FakeCameraImageSource();
        cameras = FakeCameraSource();
        clock = FakeClock(DateTime.utc(2026, 12, 13, 10));
        client = http.Client();
        ClientLimits.shared = ClientLimits(clock: clock.call);
        NetworkIndex.shared = NetworkIndex();
        CameraIndex.shared = CameraIndex();
        CameraRoutes.shared = CameraRoutes(source: bucket, clock: clock.call);
      });

      tearDown(() => client.close());

      /// Lists cameras 1 to [count], and [unavailable] as not working, with
      /// a real still of each in the bucket.
      Future<void> listCameras(
        int count, {
        List<int> unavailable = const [],
      }) async {
        for (final n in [for (var n = 1; n <= count; n++) n, ...unavailable]) {
          cameras.entries.add(
            jamCamEntry(
              _camera(n),
              lat: 51.5 + n / 1000,
              lon: -0.1,
              available: !unavailable.contains(n),
            ),
          );
          bucket.files[jamCamStillUrl(_camera(n))] = JamCamFile(
            bytes: realStill(seed: n),
            lastModified: _modified,
          );
        }
        await runCameraRefresh(
          sessionBuilder.build(),
          source: cameras,
          budget: TflBudget(),
        );
      }

      Uri at(String path) =>
          Uri.parse('http://localhost:${Serverpod.instance.server.port}$path');

      /// A GET of [path] from the client at address [from].
      Future<http.Response> get(
        String path, {
        String from = '203.0.113.10',
        Map<String, String> headers = const {},
      }) => client.get(at(path), headers: {'x-client-ip': from, ...headers});

      String still(int n) => '/cams/${_camera(n)}.jpg';

      test(
        'when a working camera is asked for then its still comes with '
        'cache headers, and a copy as new gets 304 without the bucket',
        () async {
          await listCameras(1);

          final first = await get(still(1));

          expect(first.statusCode, 200);

          expect(first.headers['access-control-expose-headers'], _exposed);
          expect(first.headers['content-type'], 'image/jpeg');
          expect(
            first.headers['cache-control'],
            'public, max-age=60, s-maxage=60',
          );
          expect(HttpDate.parse(first.headers['last-modified']!), _modified);
          expect(
            first.bodyBytes,
            bucket.files[jamCamStillUrl(_camera(1))]!.bytes,
          );

          final again = await get(
            still(1),
            headers: {'if-modified-since': HttpDate.format(_modified)},
          );
          expect(again.statusCode, 304);
          expect(again.headers['access-control-expose-headers'], _exposed);
          expect(again.bodyBytes, isEmpty);
          expect(HttpDate.parse(again.headers['last-modified']!), _modified);

          final older = await get(
            still(1),
            headers: {
              'if-modified-since': HttpDate.format(
                _modified.subtract(const Duration(minutes: 5)),
              ),
            },
          );
          expect(older.statusCode, 200);

          final head = await client.head(
            at(still(1)),
            headers: {'x-client-ip': '203.0.113.10'},
          );
          expect(head.statusCode, 200);
          expect(head.headers['access-control-expose-headers'], _exposed);
          expect(head.bodyBytes, isEmpty);
          expect(
            head.headers['content-length'],
            '${bucket.files[jamCamStillUrl(_camera(1))]!.bytes.length}',
          );

          expect(bucket.requests, [jamCamStillUrl(_camera(1))]);
        },
      );

      test('when an id is not an available camera then the answer is 404 '
          'without reaching the bucket', () async {
        await listCameras(1, unavailable: [7]);

        for (final path in [
          still(7),
          '/cams/99999.99999.jpg',
          '/cams/1.jpg',
          '/cams/${_camera(1)}.png',
          '/cams/${_camera(1)}.jpg/more',
          '/cams/',
          '/cams',
        ]) {
          final response = await get(path);
          expect(response.statusCode, 404, reason: path);
          expect(
            response.headers['access-control-expose-headers'],
            _exposed,
            reason: path,
          );
          expect(
            response.headers['cache-control'],
            'public, max-age=300',
            reason: path,
          );
        }
        final post = await client.post(at(still(1)));
        expect(post.statusCode, 405);

        expect(bucket.requests, isEmpty);

        final health = await client.get(at('/livez'));
        expect(health.statusCode, 200, reason: 'other paths pass through');
      });

      test(
        'when the bucket holds the grey placeholder then the still is a '
        '404 saying so, and a real still is served once it returns',
        () async {
          await listCameras(1);
          bucket.files[jamCamStillUrl(_camera(1))] = JamCamFile(
            bytes: placeholderStill(),
            lastModified: _modified,
          );

          final grey = await get(still(1));

          expect(grey.statusCode, 404);

          expect(grey.headers['access-control-expose-headers'], _exposed);
          expect(grey.headers['x-camera-state'], 'placeholder');
          expect(grey.headers['cache-control'], 'public, max-age=60');

          bucket.files[jamCamStillUrl(_camera(1))] = JamCamFile(
            bytes: realStill(seed: 9),
            lastModified: _modified.add(const Duration(minutes: 5)),
          );
          clock.advance(Limits.cameraHeldFor);
          final back = await get(still(1));
          expect(back.statusCode, 200);
          expect(back.headers['x-camera-state'], isNull);
        },
      );

      test('when the bucket fails then the held still is served for up to 10 '
          'minutes, and after that the answer is 503', () async {
        await listCameras(1);
        final held = (await get(still(1))).bodyBytes;

        bucket.failing = true;
        clock.advance(const Duration(minutes: 2));
        final stale = await get(still(1));
        expect(stale.statusCode, 200);
        expect(stale.bodyBytes, held);
        expect(HttpDate.parse(stale.headers['last-modified']!), _modified);
        expect(
          stale.headers['cache-control'],
          'public, max-age=10, s-maxage=10',
        );
        expect(bucket.requests, hasLength(2));

        clock.advance(const Duration(seconds: 5));
        await get(still(1));
        expect(
          bucket.requests,
          hasLength(2),
          reason: 'a failure is remembered for 10 s',
        );

        clock.advance(const Duration(minutes: 9));
        final gone = await get(still(1));
        expect(gone.statusCode, 503);
        expect(gone.headers['cache-control'], 'no-store');
        expect(int.parse(gone.headers['retry-after']!), greaterThan(0));
      });

      test('when the bucket fails and nothing is held then the answer is '
          '503', () async {
        await listCameras(1);
        bucket.failing = true;

        final response = await get(still(1));

        expect(response.statusCode, 503);
        expect(response.headers['access-control-expose-headers'], _exposed);
        expect(response.headers['retry-after'], isNotNull);
      });

      test(
        'when the bucket holds a JPEG far larger than a camera still then '
        'it is refused without decoding, and the refusal remembered',
        () async {
          await listCameras(1);
          bucket.files[jamCamStillUrl(_camera(1))] = JamCamFile(
            bytes: img.encodeJpg(img.Image(width: maxStillSide + 1, height: 8)),
            lastModified: _modified,
          );

          final refused = await get(still(1));
          expect(refused.statusCode, 503);

          clock.advance(const Duration(seconds: 5));
          expect((await get(still(1))).statusCode, 503);
          expect(bucket.requests, hasLength(1));
        },
      );

      test('when many ask for one camera at once then the bucket is asked '
          'once', () async {
        await listCameras(1);
        final gate = bucket.gate = Completer<void>();

        final responses = [
          for (var i = 0; i < 6; i++)
            get(still(1), from: '203.0.113.${20 + i}'),
        ];
        await Future<void>.delayed(const Duration(milliseconds: 300));
        gate.complete();

        for (final response in await Future.wait(responses)) {
          expect(response.statusCode, 200);
        }
        expect(bucket.requests, hasLength(1));
      });

      test('when one client asks too often then it is told to wait, and '
          'others are not', () async {
        await listCameras(1);

        for (var i = 0; i < Limits.cameraImages.burst; i++) {
          expect((await get(still(1))).statusCode, 200);
        }
        final refused = await get(still(1));
        expect(refused.statusCode, 429);
        expect(refused.headers['access-control-expose-headers'], _exposed);
        expect(int.parse(refused.headers['retry-after']!), greaterThan(0));
        expect(refused.headers['cache-control'], 'no-store');

        expect((await get(still(1), from: '203.0.113.99')).statusCode, 200);

        clock.advance(Limits.cameraImages.refillTime);
        expect((await get(still(1))).statusCode, 200);
      });

      test('when the process has spent its bucket fetches then new cameras '
          'wait, while held ones are still served', () async {
        const count = Limits.cameraFetchBurst + 1;
        await listCameras(count);

        for (var n = 1; n < count; n++) {
          final response = await get(still(n), from: '198.51.100.$n');
          expect(response.statusCode, 200, reason: 'camera $n');
        }
        final spent = await get(still(count), from: '198.51.100.250');
        expect(spent.statusCode, 503);
        expect(int.parse(spent.headers['retry-after']!), greaterThan(0));
        expect((await get(still(1), from: '198.51.100.251')).statusCode, 200);
        expect(bucket.requests, hasLength(Limits.cameraFetchBurst));

        clock.advance(const Duration(seconds: 1));
        expect(
          (await get(still(count), from: '198.51.100.252')).statusCode,
          200,
        );
        expect(bucket.requests, hasLength(count));
      });
    },
  );
}
