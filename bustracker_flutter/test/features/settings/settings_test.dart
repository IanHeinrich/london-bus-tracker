import 'package:bustracker_flutter/features/map/widgets/app_menu/app_menu.dart';
import 'package:bustracker_flutter/features/map/widgets/app_menu/app_menu_model.dart';
import 'package:bustracker_flutter/features/map/views/map/map_view.dart';
import 'package:bustracker_flutter/features/attribution/views/attribution/attribution_view.dart';
import 'package:bustracker_flutter/services/appearance_service.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/lifecycle.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/url_launches.dart';

/// Opens the one menu from the map's top bar.
Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Menu'));
  await tester.pumpAndSettle();
  expect(find.byType(AppMenu), findsOneWidget);
}

/// The style of the tiles the map screen is drawing, in every tile layer:
/// `light` or `dark`.
String _styleId(WidgetTester tester) => {
  for (final layer in tester.widgetList<TileLayer>(find.byType(TileLayer)))
    RegExp(r'/tiles/v1/(\w+)/').firstMatch(layer.urlTemplate!)!.group(1)!,
}.single;

Brightness _themeBrightness(WidgetTester tester) => Theme.of(
  tester.element(find.byType(Scaffold).first),
).extension<AppPalette>()!.brightness;

void main() {
  testWidgets('the top bar has one menu button, and its menu holds '
      'Appearance, Attribution and Privacy', (tester) async {
    await pumpApp(tester);
    await _openSettings(tester);

    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Privacy'), findsOneWidget);

    await tester.tap(find.text('Attribution'));
    await tester.pumpAndSettle();
    expect(find.byType(AttributionView), findsOneWidget);
    expect(find.byType(AppMenu), findsNothing);

    await pressBack(tester);
    expect(find.byType(MapView), findsOneWidget);
  });

  testWidgets('on a wide window the menu opens as a menu, not a sheet, '
      'Privacy opens the privacy page in the browser, and Escape closes it', (
    tester,
  ) async {
    final launched = recordLaunches(tester);
    await pumpApp(tester, size: const Size(1400, 900));
    await _openSettings(tester);
    expect(
      find.ancestor(
        of: find.byType(AppMenu),
        matching: find.byType(BottomSheet),
      ),
      findsNothing,
    );

    await tester.tap(find.text('Privacy'));
    await tester.pumpAndSettle();
    expect(find.byType(AppMenu), findsNothing);
    final arguments = launched.single.arguments as Map<Object?, Object?>;
    expect(arguments['url'], AppMenuActions.privacyLink.toString());

    await _openSettings(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AppMenu), findsNothing);
    expect(find.byType(MapView), findsOneWidget);
  });

  testWidgets('Appearance follows the phone until Dark is chosen, which '
      'switches the theme and the map to Night', (tester) async {
    await pumpApp(tester);
    expect(_styleId(tester), 'light');

    await _openSettings(tester);
    expect(_themeBrightness(tester), Brightness.light);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(_themeBrightness(tester), Brightness.dark);

    await pressBack(tester);
    await settle(tester);
    expect(_styleId(tester), 'dark');

    await _openSettings(tester);
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(_themeBrightness(tester), Brightness.light);
    await pressBack(tester);
    await settle(tester);
    expect(_styleId(tester), 'light');
  });

  testWidgets('a chosen appearance is there again on the next start, over '
      'the phone\'s own setting', (tester) async {
    await pumpApp(tester);
    await _openSettings(tester);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    final stored = await storedPreferences();
    expect(stored[AppearanceService.themeModeKey], 'dark');

    await pumpApp(tester, preferences: stored);
    await settle(tester);
    expect(_themeBrightness(tester), Brightness.dark);
    expect(_styleId(tester), 'dark');

    await _openSettings(tester);
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    expect(_themeBrightness(tester), Brightness.light);
    await pressBack(tester);
    await settle(tester);
    expect(_styleId(tester), 'light');
  });

  testWidgets('an unknown stored appearance means the phone\'s', (
    tester,
  ) async {
    await pumpApp(
      tester,
      brightness: Brightness.dark,
      preferences: {AppearanceService.themeModeKey: 'sepia'},
    );
    await settle(tester);
    expect(_themeBrightness(tester), Brightness.dark);
  });
}
