import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:bustracker_flutter/ui/common/update_notice.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/fake_update_source.dart';
import '../../helpers/lifecycle.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeClock clock;

  setUp(() => clock = FakeClock());

  Future<void> start(
    WidgetTester tester,
    FakeUpdateSource update, {
    String appBuild = 'v0.1.8',
  }) async {
    await moveLifecycle(tester, AppLifecycleState.resumed);
    await pumpApp(tester, clock: clock, update: update, appBuild: appBuild);
  }

  /// Ten minutes in the foreground, the time between checks.
  Future<void> waitForCheck(WidgetTester tester) async {
    clock.advance(const Duration(minutes: 10));
    await tester.pump(const Duration(minutes: 10));
    await tester.pumpAndSettle();
  }

  /// Away for [away], then back.
  Future<void> away(WidgetTester tester, Duration away) async {
    await moveLifecycle(tester, AppLifecycleState.paused);
    clock.advance(away);
    await moveLifecycle(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  testWidgets('a newer version found while in use is offered once, and '
      'Reload reloads the page', (tester) async {
    final update = FakeUpdateSource(live: '0.1.9');
    await start(tester, update);
    expect(find.text(UpdateNotice.text), findsNothing);

    await waitForCheck(tester);
    expect(find.text(UpdateNotice.text), findsOneWidget);
    expect(update.reloads, 0);

    await tester.tap(find.text(UpdateNotice.reloadText));
    expect(update.reloads, 1);

    await tester.tap(find.text(UpdateNotice.laterText));
    await tester.pumpAndSettle();
    expect(find.text(UpdateNotice.text), findsNothing);

    await waitForCheck(tester);
    expect(update.checks, 2);
    expect(find.text(UpdateNotice.text), findsNothing);
  });

  testWidgets('a newer version found on coming back after 5 min away '
      'reloads at once; after less it is offered instead', (tester) async {
    final update = FakeUpdateSource(live: '0.1.9');
    await start(tester, update);

    await away(tester, const Duration(minutes: 4));
    expect(update.checks, 1);
    expect(update.reloads, 0);
    expect(find.text(UpdateNotice.text), findsOneWidget);

    await away(tester, const Duration(minutes: 5));
    expect(update.checks, 2);
    expect(update.reloads, 1);
  });

  testWidgets('a page hidden for 10 min while the phone slept, which a '
      'stopwatch does not count, reloads a newer version at once when it '
      'is shown again', (tester) async {
    final update = FakeUpdateSource(live: '0.1.9');
    await start(tester, update);

    await setPageVisible(tester, visible: false);
    await moveLifecycle(tester, AppLifecycleState.hidden);
    clock.sleep(const Duration(minutes: 10));
    // The phone's order: focus comes back while the page is still hidden.
    await moveLifecycle(tester, AppLifecycleState.inactive);
    await moveLifecycle(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(update.checks, 0);

    await setPageVisible(tester, visible: true);
    await tester.pumpAndSettle();
    expect(update.checks, 1);
    expect(update.reloads, 1);
    expect(find.text(UpdateNotice.text), findsNothing);
  });

  testWidgets('the same version, an older one or a failed check shows '
      'nothing', (tester) async {
    final update = FakeUpdateSource(live: '0.1.8');
    await start(tester, update);

    await waitForCheck(tester);
    update.live = '0.1.7';
    await away(tester, const Duration(minutes: 6));
    update
      ..live = '0.1.9'
      ..error = Exception('offline');
    await waitForCheck(tester);

    expect(update.checks, 3);
    expect(update.reloads, 0);
    expect(tester.takeException(), isNull);
    expect(find.text(UpdateNotice.text), findsNothing);
  });

  testWidgets('a dev build, with no APP_BUILD, never checks', (tester) async {
    final update = FakeUpdateSource(live: '0.1.9');
    await start(tester, update, appBuild: '');

    await waitForCheck(tester);
    await away(tester, const Duration(minutes: 6));

    expect(update.checks, 0);
    expect(update.reloads, 0);
    expect(find.text(UpdateNotice.text), findsNothing);
  });
}
