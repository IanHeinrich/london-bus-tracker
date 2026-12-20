import 'package:http/http.dart' as http;
import 'package:serverpod/serverpod.dart';

import 'tfl_client.dart';

TflClient? _shared;

/// The one [TflClient] this process uses, so pacing against TfL's per-key
/// limit covers every adapter and every caller.
///
/// Created on first use with `tflAppKey` from passwords (optional: TfL
/// answers keyless at low volume) and kept for the life of the process, so
/// unlike the BODS key, which is read at each poll, a rotated TfL key takes
/// effect only after a restart.
TflClient sharedTflClient(Session session) => _shared ??= TflClient(
  http.Client(),
  appKey: session.passwords['tflAppKey'],
);
