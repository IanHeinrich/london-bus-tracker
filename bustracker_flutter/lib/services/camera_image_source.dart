import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// One answer from the server's camera route: its status, its headers by
/// lower-case name, and its body.
@immutable
class CameraHttpAnswer {
  const CameraHttpAnswer({
    required this.status,
    this.headers = const {},
    required this.bytes,
  });

  final int status;
  final Map<String, String> headers;
  final Uint8List bytes;
}

/// The server's `/cams/<id>.jpg` route at the app's edge, so that tests
/// never touch the network. Throws when nothing answers.
abstract interface class CameraImageSource {
  Future<CameraHttpAnswer> get(Uri url);
}

/// [CameraImageSource] over HTTP: the browser's fetch on the web.
class HttpCameraImageSource implements CameraImageSource {
  HttpCameraImageSource({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<CameraHttpAnswer> get(Uri url) async {
    final response = await _client.get(url);
    return CameraHttpAnswer(
      status: response.statusCode,
      headers: response.headers,
      bytes: response.bodyBytes,
    );
  }
}

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

final _httpDate = RegExp(
  r'(\d{1,2})[ -]([A-Za-z]{3})[ -](\d{2,4}) (\d{2}):(\d{2}):(\d{2}) GMT',
);

/// An HTTP date header ("Sun, 06 Nov 1994 08:49:37 GMT") in UTC, or null
/// when [value] is missing or not one. `dart:io`'s parser is not on the
/// web.
DateTime? parseHttpDate(String? value) {
  if (value == null) return null;
  final match = _httpDate.firstMatch(value);
  if (match == null) return null;
  final month = _months[match.group(2)!.toLowerCase()];
  if (month == null) return null;
  var year = int.parse(match.group(3)!);
  if (year < 100) year += year < 70 ? 2000 : 1900;
  return DateTime.utc(
    year,
    month,
    int.parse(match.group(1)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
    int.parse(match.group(6)!),
  );
}
