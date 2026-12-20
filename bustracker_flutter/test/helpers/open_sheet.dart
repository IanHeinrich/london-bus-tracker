import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/sheet/map_sheet.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'map_probes.dart';

/// Opens [focus] in the running app, its sheet dragged up by the title to
/// show all of it.
Future<void> openSheet(WidgetTester tester, MapFocus focus) async {
  focusService().push(focus);
  await tester.pump();
  await tester.pump();
  final title = find.descendant(
    of: find.byType(MapSheetHeader),
    matching: find.byType(Text),
  );
  await tester.drag(title.first, const Offset(0, -300));
  await tester.pumpAndSettle();
}
