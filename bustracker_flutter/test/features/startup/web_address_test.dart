import 'package:bustracker_flutter/features/map/views/map/map_view.dart';
import 'package:bustracker_flutter/features/search/views/search/search_view.dart';
import 'package:bustracker_flutter/features/attribution/views/attribution/attribution_view.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/lifecycle.dart';
import '../../helpers/pump_app.dart';

void main() {
  for (final (name, address, opened) in [
    ('the search address opens search', '/search', SearchView),
    (
      'the attribution address, query and fragment aside, opens the '
          'attribution',
      '/attribution?a=1#b',
      AttributionView,
    ),
  ]) {
    testWidgets('$name over the map, and back returns to the map', (
      tester,
    ) async {
      await pumpApp(tester, address: address);

      expect(find.byType(opened), findsOneWidget);

      await pressBack(tester);
      expect(find.byType(MapView), findsOneWidget);
      expect(find.byType(opened), findsNothing);
    });
  }

  for (final address in ['/nowhere', '/nowhere/at/all']) {
    testWidgets('the unknown address $address opens the map', (tester) async {
      await pumpApp(tester, address: address);

      expect(find.byType(MapView), findsOneWidget);
      expect(tester.takeException(), isNull);

      await pressBack(tester);
      expect(find.byType(MapView), findsOneWidget);
    });
  }
}
