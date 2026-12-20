import 'package:bustracker_flutter/services/foreground_watcher.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Moves the app through the lifecycle to [state], as the platform does.
Future<void> moveLifecycle(WidgetTester tester, AppLifecycleState state) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.lifecycle.name,
    SystemChannels.lifecycle.codec.encodeMessage(state.toString()),
    (_) {},
  );
  await tester.pump();
}

/// Shows or hides the browser page, as a phone does to a tab it sends to
/// the background or brings back. Flutter's lifecycle is moved apart from
/// it, with [moveLifecycle], as the browser's events can come in any order.
Future<void> setPageVisible(
  WidgetTester tester, {
  required bool visible,
}) async {
  ForegroundWatcher.debugPageVisible = visible;
  addTearDown(() => ForegroundWatcher.debugPageVisible = null);
  ForegroundWatcher.debugPageChanged();
  await tester.pump();
}

/// What the platform's back button does.
Future<void> pressBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}
