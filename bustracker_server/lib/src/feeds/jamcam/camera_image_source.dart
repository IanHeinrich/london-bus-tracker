import 'dart:async';
import 'dart:io' show HttpDate;
import 'dart:typed_data';

import 'package:bustracker_server/src/feeds/tfl/camera_source.dart';
import 'package:http/http.dart' as http;

/// One file read from TfL's JamCam bucket: a camera's still or clip.
class JamCamFile {
  const JamCamFile({required this.bytes, this.lastModified});

  final Uint8List bytes;

  /// The bucket's `Last-Modified`, when it sent one that parses.
  final DateTime? lastModified;
}

/// Reads camera stills and clips from TfL's JamCam bucket.
abstract interface class CameraImageSource {
  /// The file at [url], which must be a JamCam asset ([isJamCamAsset]).
  ///
  /// Throws [CameraImageException] when [url] is anywhere else, when the
  /// bucket does not answer 200 in time, and when the file is larger than
  /// [maxBytes].
  Future<JamCamFile> fetch(Uri url, {required int maxBytes});
}

/// A JamCam file that could not be read.
class CameraImageException implements Exception {
  const CameraImageException(
    this.message, {
    required this.url,
    this.statusCode,
  });

  final String message;

  final Uri url;

  /// The bucket's status, when it answered.
  final int? statusCode;

  @override
  String toString() => 'CameraImageException: $message for $url';
}

/// The bucket over HTTPS, with a client of its own so a slow bucket never
/// holds up the TfL or BODS feeds.
class HttpCameraImageSource implements CameraImageSource {
  HttpCameraImageSource({
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : _client = client ?? http.Client();

  /// The longest the bucket may take to send the headers, and again the
  /// body. A request that runs over is cancelled.
  final Duration timeout;

  final http.Client _client;

  @override
  Future<JamCamFile> fetch(Uri url, {required int maxBytes}) async {
    if (!isJamCamAsset(url)) {
      throw CameraImageException('not on the JamCam bucket', url: url);
    }
    // A redirect could lead anywhere, so it is a failure, not followed.
    final request = http.Request('GET', url)..followRedirects = false;
    final sent = _client.send(request);
    final http.StreamedResponse response;
    try {
      response = await sent.timeout(timeout);
    } on TimeoutException {
      // The answer may still come: drop its body then, so the connection
      // is not left open.
      unawaited(
        sent.then<void>(
          (late) => late.stream.listen(null).cancel(),
          onError: (Object _) {},
        ),
      );
      throw CameraImageException('no answer in $timeout', url: url);
    } on Exception catch (e) {
      throw CameraImageException('request failed: ${e.runtimeType}', url: url);
    }
    final status = response.statusCode;
    if (status != 200) {
      unawaited(response.stream.listen(null).cancel());
      throw CameraImageException(
        'HTTP $status',
        url: url,
        statusCode: status,
      );
    }
    final declared = response.contentLength;
    if (declared != null && declared > maxBytes) {
      unawaited(response.stream.listen(null).cancel());
      throw CameraImageException('$declared bytes is too large', url: url);
    }
    return JamCamFile(
      bytes: await _read(response.stream, maxBytes, url),
      lastModified: _parseDate(response.headers['last-modified']),
    );
  }

  /// The body, at most [maxBytes] of it, within [timeout]. On any failure
  /// the stream is cancelled, so the connection is closed, not left
  /// reading.
  Future<Uint8List> _read(Stream<List<int>> stream, int maxBytes, Uri url) {
    final builder = BytesBuilder(copy: false);
    final done = Completer<Uint8List>();
    late final StreamSubscription<List<int>> subscription;
    late final Timer timer;
    void fail(String message) {
      timer.cancel();
      unawaited(subscription.cancel());
      if (!done.isCompleted) {
        done.completeError(CameraImageException(message, url: url));
      }
    }

    subscription = stream.listen(
      (chunk) {
        builder.add(chunk);
        if (builder.length > maxBytes) fail('more than $maxBytes bytes');
      },
      onError: (Object e) => fail('reading failed: ${e.runtimeType}'),
      onDone: () {
        timer.cancel();
        if (!done.isCompleted) done.complete(builder.takeBytes());
      },
      cancelOnError: true,
    );
    timer = Timer(timeout, () => fail('body not read in $timeout'));
    return done.future;
  }
}

DateTime? _parseDate(String? value) {
  if (value == null) return null;
  try {
    return HttpDate.parse(value);
  } on Exception {
    return null;
  }
}
