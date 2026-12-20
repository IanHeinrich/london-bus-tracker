import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

void main() {
  withServerpod('Given the status endpoint', (sessionBuilder, endpoints) {
    test(
      'when calling health then it reports a UTC time close to now and the '
      'test run mode',
      () async {
        final status = await endpoints.status.health(sessionBuilder);
        expect(status.serverTime.isUtc, isTrue);
        expect(
          DateTime.now().toUtc().difference(status.serverTime).abs(),
          lessThan(const Duration(minutes: 1)),
        );
        expect(status.runMode, 'test');
      },
    );
  });
}
