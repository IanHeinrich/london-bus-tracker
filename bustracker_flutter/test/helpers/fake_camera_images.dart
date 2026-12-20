import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bustracker_flutter/services/camera_image_source.dart';

/// A 1 by 1 PNG, which the image codec decodes, standing in for a JPEG.
final cameraStillBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
  'WjR9awAAAABJRU5ErkJggg==',
);

/// How the fake server answers for one camera's still.
sealed class FakeStill {
  const FakeStill();
}

/// A still taken [age] before the server's clock answers.
final class StillTaken extends FakeStill {
  const StillTaken(this.age);

  final Duration age;
}

/// TfL's placeholder: 404 with `X-Camera-State: placeholder`.
final class StillTurnedAway extends FakeStill {
  const StillTurnedAway();
}

/// The server busy: 429 with `Retry-After` [seconds].
final class StillBusy extends FakeStill {
  const StillBusy(this.seconds);

  final int seconds;
}

/// No answer ever comes, as a stalled connection.
final class StillStalled extends FakeStill {
  const StillStalled();
}

/// Any other refusal, with [status].
final class StillFailing extends FakeStill {
  const StillFailing([this.status = 503]);

  final int status;
}

/// The server's `/cams/<id>.jpg` route at the app's edge: answers each
/// camera as [stills] says (a 404 for one it does not list), stamping
/// `Date` with the server's clock [serverNow] and `Last-Modified` that
/// less the still's age. Records every camera asked for, in order.
class FakeCameraImages implements CameraImageSource {
  FakeCameraImages({DateTime Function()? serverNow})
    : serverNow = serverNow ?? (() => DateTime.utc(2026, 12, 6, 12));

  /// The server's clock; [pumpApp] sets it to its fake clock.
  DateTime Function() serverNow;

  final stills = <String, FakeStill>{};

  /// Every camera id asked for, in order.
  final requests = <String>[];

  @override
  Future<CameraHttpAnswer> get(Uri url) async {
    final name = url.pathSegments.last;
    final id = name.endsWith('.jpg')
        ? name.substring(0, name.length - 4)
        : name;
    requests.add(id);
    final now = serverNow();
    final date = httpDate(now);
    switch (stills[id]) {
      case StillTaken(:final age):
        return CameraHttpAnswer(
          status: 200,
          headers: {
            'content-type': 'image/jpeg',
            'date': date,
            'last-modified': httpDate(now.subtract(age)),
          },
          bytes: cameraStillBytes,
        );
      case StillTurnedAway():
        return CameraHttpAnswer(
          status: 404,
          headers: {'date': date, 'x-camera-state': 'placeholder'},
          bytes: Uint8List(0),
        );
      case StillBusy(:final seconds):
        return CameraHttpAnswer(
          status: 429,
          headers: {'date': date, 'retry-after': '$seconds'},
          bytes: Uint8List(0),
        );
      case StillStalled():
        return Completer<CameraHttpAnswer>().future;
      case StillFailing(:final status):
        return CameraHttpAnswer(
          status: status,
          headers: {'date': date},
          bytes: Uint8List(0),
        );
      case null:
        return CameraHttpAnswer(
          status: 404,
          headers: {'date': date},
          bytes: Uint8List(0),
        );
    }
  }
}

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// [time] as an HTTP date header: "Sun, 06 Dec 2026 12:00:00 GMT".
String httpDate(DateTime time) {
  final t = time.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${_days[t.weekday - 1]}, ${two(t.day)} ${_months[t.month - 1]} '
      '${t.year} ${two(t.hour)}:${two(t.minute)}:${two(t.second)} GMT';
}
