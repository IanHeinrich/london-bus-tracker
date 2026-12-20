import 'dart:async';

import 'package:bustracker_server/src/feeds/jamcam/camera_image_source.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../support/failure_of.dart';
import '../support/fake_camera_image_source.dart';

void main() {
  group('Given HttpCameraImageSource over a stand-in bucket', () {
    final still = jamCamStillUrl('00001.07450');
    late List<http.BaseRequest> requested;

    HttpCameraImageSource source(
      Future<http.StreamedResponse> Function(http.BaseRequest) handler, {
      Duration timeout = const Duration(seconds: 10),
    }) => HttpCameraImageSource(
      client: MockClient.streaming((request, _) {
        requested.add(request);
        return handler(request);
      }),
      timeout: timeout,
    );

    setUp(() => requested = []);

    test('when the bucket answers then the file comes with its '
        'Last-Modified', () async {
      final bucket = source(
        (_) async => http.StreamedResponse(
          Stream.value([1, 2, 3]),
          200,
          headers: {'last-modified': 'Sun, 13 Dec 2026 09:58:12 GMT'},
        ),
      );

      final file = await bucket.fetch(still, maxBytes: 10);

      expect(file.bytes, [1, 2, 3]);
      expect(file.lastModified, DateTime.utc(2026, 12, 13, 9, 58, 12));
    });

    test('when the bucket redirects then the redirect is not followed and '
        'the fetch fails', () async {
      final bucket = source(
        (_) async => http.StreamedResponse(
          const Stream.empty(),
          302,
          headers: {'location': 'https://example.com/elsewhere.jpg'},
        ),
      );

      final error = await failureOf<Object>(bucket.fetch(still, maxBytes: 10));

      expect(error, isA<CameraImageException>());
      expect((error as CameraImageException).statusCode, 302);
      expect(requested, hasLength(1));
      expect(requested.single.followRedirects, isFalse);
    });

    test('when the URL is not on the JamCam bucket then nothing is '
        'requested', () async {
      final bucket = source((_) async => throw StateError('not expected'));

      final error = await failureOf<Object>(
        bucket.fetch(Uri.parse('https://example.com/x.jpg'), maxBytes: 10),
      );

      expect(error, isA<CameraImageException>());
      expect(requested, isEmpty);
    });

    test('when the answer comes after the timeout then the fetch fails and '
        'the late body is cancelled', () async {
      final cancelled = Completer<void>();
      final late = StreamController<List<int>>(
        onCancel: () => cancelled.complete(),
      );
      final bucket = source((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return http.StreamedResponse(late.stream, 200);
      }, timeout: const Duration(milliseconds: 20));

      final error = await failureOf<Object>(bucket.fetch(still, maxBytes: 10));

      expect(error, isA<CameraImageException>());
      await cancelled.future.timeout(const Duration(seconds: 5));
    });

    test('when the body stalls past the timeout then the fetch fails and '
        'the body is cancelled', () async {
      final cancelled = Completer<void>();
      final body = StreamController<List<int>>(
        onCancel: () => cancelled.complete(),
      );
      final bucket = source((_) async {
        body.add([1, 2]);
        return http.StreamedResponse(body.stream, 200);
      }, timeout: const Duration(milliseconds: 50));

      final error = await failureOf<Object>(bucket.fetch(still, maxBytes: 10));

      expect(error, isA<CameraImageException>());
      await cancelled.future.timeout(const Duration(seconds: 5));
    });

    test('when the body is larger than allowed then the fetch fails and the '
        'body is cancelled', () async {
      final cancelled = Completer<void>();
      final body = StreamController<List<int>>(
        onCancel: () => cancelled.complete(),
      );
      final bucket = source((_) async {
        body.add(List.filled(11, 0));
        return http.StreamedResponse(body.stream, 200);
      });

      final error = await failureOf<Object>(bucket.fetch(still, maxBytes: 10));

      expect(error, isA<CameraImageException>());
      await cancelled.future.timeout(const Duration(seconds: 5));
    });
  });
}
