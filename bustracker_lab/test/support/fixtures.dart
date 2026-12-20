import 'dart:io';
import 'dart:isolate';

/// The path of [name] in this package's `test/fixtures/`, wherever the
/// tests are run from.
String fixture(String name) {
  final library = Isolate.resolvePackageUriSync(
    Uri.parse('package:bustracker_lab/bustracker_lab.dart'),
  )!;
  return File.fromUri(library.resolve('../test/fixtures/$name')).path;
}

String readFixture(String name) => File(fixture(name)).readAsStringSync();
