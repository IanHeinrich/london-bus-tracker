import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The channel url_launcher's default platform implementation opens links
/// on: the phone's edge.
const _launcher = MethodChannel('plugins.flutter.io/url_launcher');

/// Opens no links for the rest of the test, adding each one the app asks
/// for to the list returned.
List<MethodCall> recordLaunches(WidgetTester tester) {
  final launched = <MethodCall>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_launcher, (call) async {
    launched.add(call);
    return true;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_launcher, null));
  return launched;
}
