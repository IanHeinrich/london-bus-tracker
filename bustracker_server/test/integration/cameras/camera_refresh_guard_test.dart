import 'package:bustracker_server/src/features/cameras/camera_index.dart';
import 'package:bustracker_server/src/features/cameras/camera_refresh_future_call.dart';
import 'package:bustracker_server/src/features/cameras/camera_refresher.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/fake_camera_source.dart';
import '../support/recording_log_writer.dart';
import '../support/shared_state.dart';
import '../test_tools/serverpod_test_tools.dart';

/// Camera ids only this suite uses.
String _camera(int n) => '99103.${n.toString().padLeft(5, '0')}';

/// Comfortably over [CameraRefresher.guardFrom].
const int _stored = 30;

void main() {
  final logs = recordLogs();

  withServerpod('Given a stored camera list of $_stored working cameras', (
    sessionBuilder,
    endpoints,
  ) {
    late FakeCameraSource tfl;

    /// Lists cameras 1 to [count], all working but [broken].
    void list(int count, {Set<int> broken = const {}}) => tfl.entries
      ..clear()
      ..addAll([
        for (var n = 1; n <= count; n++)
          jamCamEntry(
            _camera(n),
            lat: 51.5 + n / 1000,
            lon: -0.1,
            available: !broken.contains(n),
          ),
      ]);

    Future<void> refresh() => runCameraRefresh(
      sessionBuilder.build(),
      source: tfl,
      budget: TflBudget(),
    );

    Future<int> served() async =>
        (await endpoints.cameras.all(sessionBuilder))!.cameras.length;

    bool failed() =>
        logs.records.any((r) => r.message == 'Camera refresh failed');

    setUp(() async {
      tfl = FakeCameraSource();
      resetSharedState();
      NetworkIndex.shared = NetworkIndex();
      CameraIndex.shared = CameraIndex();
      list(_stored);
      await refresh();
      expect(await served(), _stored);
      logs.records.clear();
    });

    final lists = <(String, int, int, bool)>[
      ('TfL lists under half of them', 14, 0, false),
      ('TfL lists them all but under half as working', _stored, 16, false),
      ('TfL lists half of them', 15, 0, true),
    ];
    for (final (situation, listed, broken, taken) in lists) {
      test(
        'when $situation then the run is '
        '${taken ? 'taken' : 'refused and the stored list kept'}',
        () async {
          list(listed, broken: {for (var n = 1; n <= broken; n++) n});

          await refresh();

          final kept = taken ? listed : _stored;
          expect(failed(), !taken);
          expect(await TrafficCamera.db.count(sessionBuilder.build()), kept);
          expect(await served(), kept);
        },
      );
    }
  });
}
