// Small-screen check for the first-run guide: pumps the real welcome
// screen at a 360x800 phone surface in EN and SW and fails if any overflow
// is reported on any of the five pages.
import 'package:biashara_pos/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show closeTestDb, testAppDb;

void main() {
  for (final language in ['en', 'sw']) {
    testWidgets('welcome guide has no overflow at 360x800 ($language)',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final (db, business) = await testAppDb();
      await tester.pumpWidget(buildApp(db: db, business: business));
      await tester.pumpAndSettle();

      if (language == 'sw') {
        await tester.tap(find.text('Kiswahili'));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);

      final next = language == 'sw' ? 'Endelea' : 'Next';
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text(next));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await closeTestDb(tester, db);
    });
  }
}
