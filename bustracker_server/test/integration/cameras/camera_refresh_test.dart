import 'package:bustracker_server/src/features/cameras/camera_index.dart';
import 'package:bustracker_server/src/features/cameras/camera_refresh_future_call.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/fake_camera_source.dart';
import '../support/fake_clock.dart';
import '../support/recording_log_writer.dart';
import '../support/shared_state.dart';
import '../test_tools/serverpod_test_tools.dart';

/// Camera ids only this suite uses, so it never meets another suite's rows
/// on the shared test database.
const _angel = '99101.00001';
const _broken = '99101.00002';
const _elsewhere = '99101.00003';
const _bank = '99101.00004';

void main() {
  final logs = recordLogs();

  withServerpod('Given the hourly camera refresh', (sessionBuilder, endpoints) {
    late FakeCameraSource tfl;
    late FakeClock clock;

    /// Every wait the budget asked for, in order. Each one moves the fake
    /// clock on by its length.
    late List<Duration> waits;

    setUp(() {
      tfl = FakeCameraSource()
        ..entries.addAll([
          jamCamEntry(_angel, lat: 51.5322, lon: -0.1058, name: 'Angel'),
          jamCamEntry(_bank, lat: 51.5133, lon: -0.0890, name: 'Bank'),
        ]);
      clock = FakeClock(DateTime.utc(2026, 12, 13, 10, 7));
      waits = [];
      logs.records.clear();
      resetSharedState();
      NetworkIndex.shared = NetworkIndex();
      CameraIndex.shared = CameraIndex();
    });

    /// A budget of [capacity] at once, refilled at [perMinute], with 30 %
    /// kept back for riders, from which riders have already taken
    /// [taken].
    TflBudget budget({
      int capacity = 10,
      double perMinute = 60,
      int taken = 0,
    }) {
      final budget = TflBudget(
        clock: clock.call,
        delay: (wait) async {
          waits.add(wait);
          clock.advance(wait);
        },
        capacity: capacity,
        perMinute: perMinute,
        batchReserve: 0.3,
      );
      for (var i = 0; i < taken; i++) {
        expect(budget.tryTake(TflDemand.rider), isTrue);
      }
      return budget;
    }

    Future<void> refresh({TflBudget? using, Duration? deadline}) =>
        runCameraRefresh(
          sessionBuilder.build(),
          source: tfl,
          budget: using ?? budget(),
          deadline: deadline ?? Limits.cameraRefreshDeadline,
        );

    Future<CameraList?> all({String? knownVersion}) =>
        endpoints.cameras.all(sessionBuilder, knownVersion: knownVersion);

    Future<List<String>> served() async => [
      for (final camera in (await all())!.cameras) camera.cameraId,
    ];

    Future<Map<String, TrafficCamera>> stored() async => {
      for (final row in await TrafficCamera.db.find(
        sessionBuilder.build(),
        where: (t) => t.cameraId.like('99101.%'),
      ))
        row.cameraId: row,
    };

    bool logged(String message) =>
        logs.records.any((r) => r.message == message);

    test('when TfL lists working, broken and odd cameras then every '
        'well-formed one is stored and only working ones are served', () async {
      tfl.entries.addAll([
        jamCamEntry(_broken, lat: 51.52, lon: -0.10, available: false),
        // Its still is not on the JamCam bucket, so it is never fetched.
        jamCamEntry(
          _elsewhere,
          lat: 51.52,
          lon: -0.11,
          imageUrl: 'https://example.com/jamcams.tfl.gov.uk/99101.00003.jpg',
        ),
        // Not a camera id of the expected form.
        jamCamEntry('9910.000005', lat: 51.52, lon: -0.12),
      ]);

      await refresh();

      final rows = await stored();
      expect(rows.keys, unorderedEquals([_angel, _bank, _broken, _elsewhere]));
      expect(rows[_broken]!.available, isFalse);
      expect(rows[_elsewhere]!.available, isFalse);
      expect(rows[_elsewhere]!.imageUrl, isNull);
      final angel = rows[_angel]!;
      expect(angel.available, isTrue);
      expect(angel.name, 'Angel');
      expect(angel.view, 'East Facing (Home)');
      expect((angel.lat, angel.lon), (51.5322, -0.1058));
      expect(
        angel.imageUrl,
        'https://s3-eu-west-1.amazonaws.com/jamcams.tfl.gov.uk/$_angel.jpg',
      );
      expect(await served(), [_angel, _bank]);
      expect(
        await CameraIndex.shared.imageUrlOf(sessionBuilder.build(), _angel),
        Uri.parse(angel.imageUrl!),
      );
      expect(
        await CameraIndex.shared.imageUrlOf(sessionBuilder.build(), _broken),
        isNull,
      );
      expect(logged('Camera refresh finished'), isTrue);
    });

    test('when the list has not changed then the version stays the same, '
        'across a restart too, and changes with the list', () async {
      await refresh();
      final first = (await all())!;
      final updatedAt = (await stored())[_angel]!.updatedAt;

      await refresh();
      expect((await all())!.version, first.version);
      expect((await stored())[_angel]!.updatedAt, updatedAt);

      // A new process builds its index afresh from the same rows.
      CameraIndex.shared = CameraIndex();
      expect(await all(knownVersion: first.version), isNull);

      tfl.entries[0] = jamCamEntry(
        _angel,
        lat: 51.5322,
        lon: -0.1058,
        name: 'Angel Islington',
      );
      await refresh();
      final renamed = (await all(knownVersion: first.version))!;
      expect(renamed.version, isNot(first.version));
      expect(renamed.cameras.first.name, 'Angel Islington');
    });

    test('when a camera leaves the list then it is deleted and no longer '
        'served', () async {
      await refresh();
      tfl.entries.removeWhere((e) => e['id'] == 'JamCams_$_bank');

      await refresh();

      expect((await stored()).keys, [_angel]);
      expect(await served(), [_angel]);
    });

    test('when TfL writes "available" in another case then the camera is '
        'still served', () async {
      for (final entry in tfl.entries) {
        for (final property in entry['additionalProperties']! as List) {
          final p = property as Map<String, Object?>;
          if (p['key'] == 'available') p['value'] = ' True ';
        }
      }

      await refresh();

      expect(await served(), [_angel, _bank]);
    });

    test('when TfL fails or lists nothing then the stored list is kept and '
        'the failure logged', () async {
      await refresh();
      final before = (await all())!.version;

      tfl.failing = true;
      await refresh();
      expect(logged('Camera refresh failed'), isTrue);
      expect(await served(), [_angel, _bank]);

      logs.records.clear();
      tfl
        ..failing = false
        ..entries.clear();
      await refresh();
      expect(logged('Camera refresh failed'), isTrue);
      expect((await stored()).keys, unorderedEquals([_angel, _bank]));
      expect((await all())!.version, before);
    });

    test('when riders have spent the budget then the refresh waits for it '
        'to refill above the reserve, then finishes', () async {
      // Empty, one back a second, three kept for riders.
      await refresh(using: budget(taken: 10));

      expect(waits, const [Duration(seconds: 4)]);
      expect(tfl.requests, 1);
      expect(await served(), [_angel, _bank]);
      expect(logged('Camera refresh finished'), isTrue);
    });

    test('when no token can come before the deadline then the refresh fails '
        'without asking TfL', () async {
      final spent = budget(perMinute: 0, taken: 10);

      await refresh(using: spent, deadline: const Duration(minutes: 1));

      expect(waits, [spent.backgroundPatience]);
      expect(tfl.requests, 0);
      expect(logged('Camera refresh failed'), isTrue);
      expect(await stored(), isEmpty);
    });
  });
}
