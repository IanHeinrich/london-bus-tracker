import 'package:bustracker_core/bustracker_core.dart'
    as core
    show RouteDirection, RouteLine;
import 'package:bustracker_server/src/features/network/route_shape_line.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

/// Each line's route lines, built from the stored shapes and kept until a
/// shape's version changes.
///
/// A map returned for a line is the same instance for as long as its shape
/// versions are unchanged, which is how a tracker tells that the shapes
/// under it changed. A line with no stored shape gets an empty map.
class RouteLineCache {
  /// The most lines whose shapes are loaded in one query, so a cold start
  /// (about 1,400 shapes of some 170 points each) is read in pieces rather
  /// than as one large result.
  static const int loadChunk = 50;

  final Map<String, _CachedLine> _byLine = {};

  /// The route lines of each of [lineIds], one per stored direction.
  ///
  /// Reads every shape's version (a few kilobytes) on each call, and the
  /// full shapes only of lines whose versions changed.
  Future<Map<String, Map<core.RouteDirection, core.RouteLine>>> linesFor(
    Session session,
    Set<String> lineIds,
  ) async {
    if (lineIds.isEmpty) return const {};
    final stored = <String, Map<String, String>>{};
    for (final row in await session.db.unsafeQuery(_versionsQuery)) {
      final [lineId as String, direction as String, version as String] = row;
      (stored[lineId] ??= {})[direction] = version;
    }

    final changed = {
      for (final id in lineIds)
        if (!_sameVersions(_byLine[id]?.versions, stored[id] ?? const {})) id,
    };
    final pending = changed.toList();
    for (var i = 0; i < pending.length; i += loadChunk) {
      final chunk = pending.skip(i).take(loadChunk).toSet();
      final shapes = await RouteShape.db.find(
        session,
        where: (t) => t.lineId.inSet(chunk),
      );
      final versions = {for (final id in chunk) id: <String, String>{}};
      final lines = {
        for (final id in chunk) id: <core.RouteDirection, core.RouteLine>{},
      };
      for (final shape in shapes) {
        versions[shape.lineId]![shape.direction.name] = shape.version;
        final line = routeLineOrNull(shape.points);
        final direction = core.RouteDirection.values.byName(
          shape.direction.name,
        );
        if (line != null) lines[shape.lineId]![direction] = line;
      }
      for (final id in chunk) {
        _byLine[id] = _CachedLine(versions[id]!, Map.unmodifiable(lines[id]!));
      }
    }
    return {for (final id in lineIds) id: _byLine[id]!.lines};
  }
}

const String _versionsQuery =
    'SELECT "lineId", "direction", "version" FROM route_shape';

class _CachedLine {
  _CachedLine(this.versions, this.lines);

  /// Version by direction name.
  final Map<String, String> versions;

  final Map<core.RouteDirection, core.RouteLine> lines;
}

bool _sameVersions(Map<String, String>? cached, Map<String, String> stored) {
  if (cached == null || cached.length != stored.length) return false;
  for (final entry in stored.entries) {
    if (cached[entry.key] != entry.value) return false;
  }
  return true;
}
