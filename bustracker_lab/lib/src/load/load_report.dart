import 'package:bustracker_lab/src/load/load_metrics.dart';

/// [results] as a Markdown table, one row per step, then each step's
/// failures by type.
String loadReport(List<LoadStepResult> results) {
  final out = StringBuffer()
    ..writeln(
      '| clients | streams open | opened | refused/failed | dropped '
      '| first snapshot ms p50/p95 | delta latency ms p50/p95/max | deltas '
      '| atStop ms p50/p95 | nearbyArrivals ms p50/p95 | search ms p50/p95 '
      '| call errors | RSS MB end/max | CPU % of a core |',
    )
    ..writeln('|${List.filled(14, '---').join('|')}|');
  for (final r in results) {
    final m = r.metrics;
    final p = r.process;
    final cells = [
      '${r.clients}',
      '${m.openAtEnd}',
      '${m.streamsOpened}',
      '${_sum(m.streamFailures)}',
      '${_sum(m.streamDrops)}',
      _quantiles(m.firstSnapshotMs, const [0.5, 0.95]),
      _quantiles(m.deltaLatencyMs, const [0.5, 0.95, 1]),
      '${m.deltaLatencyMs.length}',
      _quantiles(m.callMs['arrivals.atStop'] ?? const [], const [
        0.5,
        0.95,
      ]),
      _quantiles(m.callMs['arrivals.nearbyArrivals'] ?? const [], const [
        0.5,
        0.95,
      ]),
      _quantiles(m.callMs['search.search'] ?? const [], const [
        0.5,
        0.95,
      ]),
      '${_sum(m.callErrors)}',
      p == null ? '-' : '${_mb(p.rssEndBytes)}/${_mb(p.rssMaxBytes)}',
      p == null ? '-' : p.cpuPercent.toStringAsFixed(0),
    ];
    out.writeln('| ${cells.join(' | ')} |');
  }
  for (final r in results) {
    final m = r.metrics;
    final calls = {
      for (final e in m.callMs.entries) e.key: e.value.length,
    };
    out
      ..writeln()
      ..writeln(
        '${r.clients} clients, ${r.elapsed.inSeconds}s: '
        '${m.snapshots} snapshots, ${m.vehicles} buses sent; '
        'calls answered $calls',
      );
    for (final (label, counts) in [
      ('stream refused/failed', m.streamFailures),
      ('stream dropped', m.streamDrops),
      ('call errors', m.callErrors),
    ]) {
      if (counts.isNotEmpty) out.writeln('  $label: $counts');
    }
  }
  return out.toString();
}

int _sum(Map<String, int> counts) => counts.values.fold(0, (a, b) => a + b);

String _quantiles(List<int> values, List<double> qs) {
  if (values.isEmpty) return '-';
  return qs.map((q) => '${percentile(values, q)}').join('/');
}

String _mb(int bytes) => (bytes / (1 << 20)).toStringAsFixed(0);
