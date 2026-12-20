import 'package:bustracker_lab/bustracker_lab.dart';
import 'package:test/test.dart';

import '../support/capture_harness.dart';

void main() {
  final start = DateTime.utc(2026, 12, 7, 10);

  group('refuses to start', () {
    for (final (arguments, variables, message)
        in <
          (
            List<String>,
            Map<String, String?>,
            String,
          )
        >[
          (['extra'], {}, 'Unexpected arguments: extra'),
          (
            ['--bods-interval', '0'],
            {},
            '--bods-interval must be a time from 1s',
          ),
          (
            ['--tfl-interval', '99999999999999999999d'],
            {},
            '--tfl-interval must be a time from 1s to 3650d',
          ),
          (
            ['--duration', '3651d'],
            {},
            '--duration must be a time up to 3650d',
          ),
          (['--tfl-batch', '0'], {}, '--tfl-batch must be a whole number'),
          (
            ['--route-snapshot-interval', '12h'],
            {},
            '--route-snapshot-interval must be a time of at least 1d',
          ),
          (
            ['--until', 'x'],
            {},
            '--until must be an ISO-8601 time with its zone',
          ),
          (
            ['--until', '2026-12-14T10:00'],
            {},
            '--until must be an ISO-8601 time with its zone',
          ),
          (
            ['--until', '2026-12-14'],
            {},
            '--until must be an ISO-8601 time with its zone',
          ),
          (
            ['--min-free-gb=-1'],
            {},
            '--min-free-gb must be a number from 0 to 1000000',
          ),
          (
            ['--min-free-gb', '1000001'],
            {},
            '--min-free-gb must be a number from 0 to 1000000',
          ),
          ([], {'BODS_API_KEY': null}, 'BODS_API_KEY is not set.'),
          (
            [],
            {'CAPTURE_HEALTHCHECK_URL': 'ping-secret-uuid-0001'},
            'CAPTURE_HEALTHCHECK_URL must be an http or https URL.',
          ),
        ]) {
      test(
        '${[...arguments, ...variables.keys].join(' ')}: $message',
        () async {
          final h = Harness(start);
          variables.forEach((name, value) {
            value == null
                ? h.variables.remove(name)
                : h.variables[name] = value;
          });

          expect(await h.run(arguments: arguments), exitUsage);

          expect(h.warn.single, startsWith(message));
          expect(h.warn.single, isNot(contains('ping-secret')));
          expect(h.http[Feed.bods], isEmpty);
        },
      );
    }
  });
}
