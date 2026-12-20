import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bustracker_server/src/feeds/jamcam/camera_image_source.dart';
import 'package:bustracker_server/src/feeds/tfl/camera_source.dart';
import 'package:image/image.dart' as img;

/// The still of camera [cameraId] on the JamCam bucket, as the camera list
/// gives it.
Uri jamCamStillUrl(String cameraId) =>
    Uri.parse('https://$jamCamHost$jamCamPathPrefix$cameraId.jpg');

/// The clip of camera [cameraId] on the JamCam bucket.
Uri jamCamClipUrl(String cameraId) =>
    Uri.parse('https://$jamCamHost$jamCamPathPrefix$cameraId.mp4');

/// TfL's JamCam bucket, with the files a test puts in it and no network.
class FakeCameraImageSource implements CameraImageSource {
  /// The bucket's files, by URL.
  final Map<Uri, JamCamFile> files = {};

  /// Every URL asked for, in order.
  final List<Uri> requests = [];

  /// When set, every request fails as the bucket being down would.
  bool failing = false;

  /// When set, every request waits for it before answering.
  Completer<void>? gate;

  @override
  Future<JamCamFile> fetch(Uri url, {required int maxBytes}) async {
    requests.add(url);
    if (!isJamCamAsset(url)) {
      throw CameraImageException('not on the JamCam bucket', url: url);
    }
    await gate?.future;
    if (failing) {
      throw CameraImageException('HTTP 503', url: url, statusCode: 503);
    }
    final file = files[url];
    if (file == null) {
      throw CameraImageException('HTTP 404', url: url, statusCode: 404);
    }
    if (file.bytes.length > maxBytes) {
      throw CameraImageException('too large', url: url);
    }
    return file;
  }

  /// How many times [url] was asked for.
  int requestsFor(Uri url) => requests.where((u) => u == url).length;
}

/// A JPEG like a working camera's: 352 by 288, coloured, a little noisy.
Uint8List realStill({int seed = 1}) {
  final random = math.Random(seed);
  final image = img.Image(width: 352, height: 288);
  for (final pixel in image) {
    final noise = random.nextInt(21) - 10;
    pixel
      ..r = (pixel.x * 255 ~/ 352 + noise).clamp(0, 255)
      ..g = (pixel.y * 255 ~/ 288 + noise).clamp(0, 255)
      ..b = ((pixel.x + pixel.y + seed * 40) % 256 + noise).clamp(0, 255);
  }
  return img.encodeJpg(image, quality: 80);
}

/// A JPEG like TfL's placeholder: flat mid-grey with a band of text-like
/// marks, which change from frame to frame with [seed].
Uint8List placeholderStill({int seed = 1}) {
  final random = math.Random(seed);
  final image = img.Image(width: 352, height: 288);
  img.fill(image, color: img.ColorRgb8(128, 128, 128));
  for (var y = 120; y < 160; y++) {
    for (var x = 40; x < 312; x++) {
      if (random.nextInt(4) == 0) {
        final shade = random.nextBool() ? 255 : 0;
        image.setPixelRgb(x, y, shade, shade, shade);
      }
    }
  }
  return img.encodeJpg(image, quality: 80);
}

/// [length] bytes standing in for an MP4 clip: byte `i` is `i % 251`, so a
/// range can be checked by its content.
Uint8List fakeClip(int length) =>
    Uint8List.fromList([for (var i = 0; i < length; i++) i % 251]);
