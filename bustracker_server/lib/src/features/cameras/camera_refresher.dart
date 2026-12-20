import 'dart:async';

import 'package:bustracker_server/src/common/background_refresh.dart';
import 'package:bustracker_server/src/feeds/tfl/camera_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'camera_index.dart';

/// What one camera refresh did, for the log line that closes it.
class CameraRefreshReport {
  CameraRefreshReport({required this.listed});

  /// Cameras the source listed.
  final int listed;

  /// Of [listed], those available.
  int available = 0;

  int inserted = 0;

  /// Stored cameras whose details changed.
  int updated = 0;

  /// Stored cameras the source no longer lists.
  int deleted = 0;

  Map<String, Object> toLogPayload() => {
    'listed': listed,
    'available': available,
    'inserted': inserted,
    'updated': updated,
    'deleted': deleted,
  };
}

/// Copies TfL's camera list from a [CameraSource] into the database.
///
/// Every camera listed is stored, available or not; cameras no longer
/// listed are deleted. Idempotent: a row is written only when its content
/// differs, so a second run over the same list changes nothing, `updatedAt`
/// included. All in one transaction, so a failed run keeps the old list. An
/// empty list is taken as a feed fault and changes nothing, and so is one
/// that lists less than [minKeptFraction] of the cameras stored, or of the
/// available cameras stored, once there are [guardFrom] of them: more than
/// that going at once looks like a change in TfL's format, not in its
/// cameras. The [CameraIndex] is invalidated after each run.
class CameraRefresher {
  CameraRefresher(this._source);

  /// The least share of the stored cameras, and of the stored available
  /// cameras, a run must list to be taken.
  static const double minKeptFraction = 0.5;

  /// How many stored cameras (or stored available cameras) there must be
  /// before [minKeptFraction] applies, so a small list can still change
  /// freely.
  static const int guardFrom = 20;

  final CameraSource _source;

  static final SingleRun<CameraRefreshReport> _run = SingleRun(
    whenDone: () => CameraIndex.shared.invalidate(),
  );

  /// Runs one refresh, or joins the one already running in this process.
  ///
  /// Throws if the list cannot be read or stored, is empty, or is too much
  /// smaller than the stored one ([minKeptFraction]).
  Future<CameraRefreshReport> refresh(Session session) =>
      _run(() => _refresh(session));

  Future<CameraRefreshReport> _refresh(Session session) async {
    final listed = {
      for (final camera in await _source.cameras()) camera.cameraId: camera,
    };
    if (listed.isEmpty) {
      throw const FormatException('The camera list is empty');
    }
    final report = CameraRefreshReport(listed: listed.length)
      ..available = listed.values.where((c) => c.available).length;
    await session.db.transaction((transaction) async {
      final stored = {
        for (final row in await TrafficCamera.db.find(
          session,
          transaction: transaction,
        ))
          row.cameraId: row,
      };
      _guard(
        what: 'cameras',
        listed: report.listed,
        stored: stored.length,
      );
      _guard(
        what: 'available cameras',
        listed: report.available,
        stored: stored.values.where((row) => row.available).length,
      );
      final now = DateTime.now().toUtc();
      final inserts = <TrafficCamera>[];
      final updates = <TrafficCamera>[];
      for (final camera in listed.values) {
        final existing = stored[camera.cameraId];
        final fresh = _row(camera, existing, now);
        if (existing == null) {
          inserts.add(fresh);
        } else if (!_sameContent(existing, fresh)) {
          updates.add(fresh);
        }
      }
      final gone = [
        for (final row in stored.values)
          if (!listed.containsKey(row.cameraId)) row,
      ];
      if (gone.isNotEmpty) {
        await TrafficCamera.db.delete(session, gone, transaction: transaction);
      }
      if (inserts.isNotEmpty) {
        await TrafficCamera.db.insert(
          session,
          inserts,
          transaction: transaction,
        );
      }
      if (updates.isNotEmpty) {
        await TrafficCamera.db.update(
          session,
          updates,
          transaction: transaction,
        );
      }
      report
        ..inserted = inserts.length
        ..updated = updates.length
        ..deleted = gone.length;
    });
    return report;
  }

  /// Throws when [listed] is under [minKeptFraction] of [stored], once
  /// [stored] reaches [guardFrom].
  static void _guard({
    required String what,
    required int listed,
    required int stored,
  }) {
    if (stored >= guardFrom && listed < stored * minKeptFraction) {
      throw FormatException(
        'The camera list has $listed $what against $stored stored: '
        'kept the stored list',
      );
    }
  }

  /// [camera] as a row: [existing] with the listed details, or a new row.
  static TrafficCamera _row(
    ListedCamera camera,
    TrafficCamera? existing,
    DateTime now,
  ) {
    return TrafficCamera(
      id: existing?.id,
      cameraId: camera.cameraId,
      name: camera.name,
      view: camera.view,
      lat: camera.position.lat,
      lon: camera.position.lon,
      available: camera.available,
      imageUrl: camera.imageUrl?.toString(),
      videoUrl: camera.videoUrl?.toString(),
      updatedAt: now,
    );
  }

  static bool _sameContent(TrafficCamera a, TrafficCamera b) =>
      a.name == b.name &&
      a.view == b.view &&
      a.lat == b.lat &&
      a.lon == b.lon &&
      a.available == b.available &&
      a.imageUrl == b.imageUrl &&
      a.videoUrl == b.videoUrl;
}
