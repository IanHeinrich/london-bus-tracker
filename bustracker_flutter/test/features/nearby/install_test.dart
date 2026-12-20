import 'package:bustracker_flutter/features/map/widgets/app_menu/app_menu.dart';
import 'package:bustracker_flutter/services/install_service.dart';
import 'package:bustracker_flutter/services/location_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/fake_install_source.dart';
import '../../helpers/fake_location.dart';
import '../../helpers/pump_app.dart';

const _title = 'Install London Bus Tracker';

void main() {
  testWidgets('where the browser gives a prompt, Install shows it and the '
      'card goes once accepted, and stays gone on later launches', (
    tester,
  ) async {
    // Chrome may still say the app can be installed while it finishes.
    final install = FakeInstallSource(
      state: InstallState.promptable,
      afterPrompt: InstallState.androidMenu,
    );
    await pumpApp(tester, install: install);

    expect(find.text(_title), findsOneWidget);
    expect(find.text('Show me how'), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, 'Install'));
    await tester.pumpAndSettle();

    expect(install.prompts, 1);
    expect(find.text(_title), findsNothing);
    expect(find.text('Show me how'), findsNothing);

    await pumpApp(
      tester,
      preferences: await storedPreferences(),
      install: FakeInstallSource(state: InstallState.promptable),
    );
    expect(find.text(_title), findsNothing);
  });

  testWidgets('an app installed from the browser menu is not offered '
      'again', (tester) async {
    final install = FakeInstallSource(state: InstallState.androidMenu);
    await pumpApp(tester, install: install);
    expect(find.text(_title), findsOneWidget);

    install.install();
    await tester.pumpAndSettle();
    expect(find.text(_title), findsNothing);

    await pumpApp(
      tester,
      preferences: await storedPreferences(),
      install: FakeInstallSource(state: InstallState.androidMenu),
    );
    expect(find.text(_title), findsNothing);
  });

  testWidgets('a prompt arriving after the app started offers installing', (
    tester,
  ) async {
    final install = FakeInstallSource();
    await pumpApp(tester, install: install);
    expect(find.text(_title), findsNothing);

    install.offer(InstallState.promptable);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, 'Install'), findsOneWidget);
  });

  for (final (name, state, steps) in [
    (
      'on an iPhone in Safari, Show me how walks through adding it to the '
          'home screen',
      InstallState.iosSafari,
      ['Tap Share', 'Tap “Add to Home Screen”', 'Tap Add'],
    ),
    (
      'on an iPhone in another browser, the guide also walks through Share',
      InstallState.iosOther,
      ['Tap Share', 'Tap “Add to Home Screen”', 'Tap Add'],
    ),
    (
      'on Android without a prompt, Show me how points to the browser\'s menu',
      InstallState.androidMenu,
      ['Open the browser’s menu', 'Tap “Add to Home screen”', 'Confirm'],
    ),
  ]) {
    testWidgets(name, (tester) async {
      await pumpApp(tester, install: FakeInstallSource(state: state));
      expect(find.text(_title), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Install'), findsNothing);

      await tester.tap(find.text('Show me how'));
      await tester.pumpAndSettle();
      for (final step in steps) {
        expect(find.text(step), findsOneWidget, reason: step);
      }

      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.text(steps.first), findsNothing);
      expect(find.text(_title), findsOneWidget);
    });
  }

  testWidgets('Not now hides the card for 30 days, across launches', (
    tester,
  ) async {
    final clock = FakeClock();
    await pumpApp(
      tester,
      clock: clock,
      install: FakeInstallSource(state: InstallState.iosSafari),
    );

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text(_title), findsNothing);

    clock.advance(const Duration(days: 29));
    await pumpApp(
      tester,
      clock: clock,
      preferences: await storedPreferences(),
      install: FakeInstallSource(state: InstallState.iosSafari),
    );
    expect(find.text(_title), findsNothing);

    clock.advance(const Duration(days: 2));
    await pumpApp(
      tester,
      clock: clock,
      preferences: await storedPreferences(),
      install: FakeInstallSource(state: InstallState.iosSafari),
    );
    expect(find.text(_title), findsOneWidget);
  });

  testWidgets('after Not now, the menu still offers installing, and opens '
      'the guide', (tester) async {
    await pumpApp(
      tester,
      install: FakeInstallSource(state: InstallState.iosSafari),
    );
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text(_title), findsNothing);

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppMenu.installText));
    await tester.pumpAndSettle();

    expect(find.text(AppMenu.installText), findsNothing);
    expect(find.text('Tap Share'), findsOneWidget);
  });

  testWidgets('where the browser gives a prompt, the menu\'s Install the app '
      'shows it', (tester) async {
    final install = FakeInstallSource(state: InstallState.promptable);
    await pumpApp(tester, install: install);

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppMenu.installText));
    await tester.pumpAndSettle();

    expect(install.prompts, 1);
  });

  testWidgets('with nothing to install, the menu does not offer it', (
    tester,
  ) async {
    await pumpApp(tester, install: FakeInstallSource());

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();

    expect(find.text('Attribution'), findsOneWidget);
    expect(find.text(AppMenu.installText), findsNothing);
  });

  testWidgets('declining the browser\'s prompt counts as Not now', (
    tester,
  ) async {
    final install = FakeInstallSource(
      state: InstallState.promptable,
      accept: false,
      afterPrompt: InstallState.androidMenu,
    );
    await pumpApp(tester, install: install);

    await tester.tap(find.widgetWithText(FilledButton, 'Install'));
    await tester.pumpAndSettle();

    expect(install.prompts, 1);
    expect(find.text(_title), findsNothing);
  });

  testWidgets('the location question comes first', (tester) async {
    await pumpApp(
      tester,
      location: FakeLocation(access: LocationAccess.denied),
      install: FakeInstallSource(state: InstallState.promptable),
    );

    expect(find.text('See the stops near you'), findsOneWidget);
    expect(find.text(_title), findsNothing);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(find.text('See the stops near you'), findsNothing);
    expect(find.text(_title), findsOneWidget);
  });
}
