import 'package:bustracker_flutter/features/attribution/views/attribution/attribution_view.dart';
import 'package:bustracker_flutter/services/map_style_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/url_launches.dart';

/// Taps the map's attribution line, which sits above the sheet.
Future<void> _tapMapAttribution(WidgetTester tester) async {
  await tester.tap(find.text(MapStyleService.attribution));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the map\'s attribution line opens the attribution screen with '
      'every credit the licences ask for', (tester) async {
    await pumpApp(tester);

    await _tapMapAttribution(tester);

    expect(find.byType(AttributionView), findsOneWidget);
    for (final line in [
      'Contains public sector information licensed under the Open Government '
          'Licence v3.0.',
      'Powered by TfL Open Data',
      'Traffic camera images: TfL JamCams',
      'Contains OS data © Crown copyright and database rights',
      'Geomni UK Map data © and database rights',
      '© OpenStreetMap contributors (ODbL)',
      'OpenMapTiles',
      'Not affiliated with Transport for London. Times are estimates.',
    ]) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
    expect(
      find.textContaining(
        'nationalarchives.gov.uk/doc/open-government-licence',
      ),
      findsOneWidget,
    );
  });

  testWidgets('tapping a link opens it outside the app', (tester) async {
    final launched = recordLaunches(tester);
    await pumpApp(tester);
    await _tapMapAttribution(tester);

    final link = find.text('https://www.openstreetmap.org/copyright');
    expect(
      tester.getSemantics(link),
      isSemantics(isLink: true, hasTapAction: true),
    );
    await tester.tap(link);
    await tester.pumpAndSettle();

    expect(launched, hasLength(1));
    expect(launched.single.method, 'launch');
    final arguments = launched.single.arguments as Map<Object?, Object?>;
    expect(arguments['url'], 'https://www.openstreetmap.org/copyright');
    // Neither in-app browser: the phone's own browser.
    expect(arguments['useSafariVC'], isFalse);
    expect(arguments['useWebView'], isFalse);
  });

  testWidgets('Open-source licences opens the licence page', (tester) async {
    await pumpApp(tester);
    await _tapMapAttribution(tester);

    await tester.tap(find.text('Open-source licences'));
    await tester.pumpAndSettle();

    expect(find.byType(LicensePage), findsOneWidget);
  });
}
