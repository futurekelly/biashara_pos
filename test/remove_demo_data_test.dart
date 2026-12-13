// Issue 4 — Settings → Data "Remove demo data" action, end to end.
//
// The tile appears only when demo-flagged rows exist; the confirmation
// dialog states exactly what will be deleted and tells the user to back
// up first; confirming deletes ONLY the demo rows (proved at the data
// layer in database_test.dart / migration_test.dart) and the tile then
// disappears. On a fresh database (no demo rows) the tile is hidden.
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show closeTestDb, testAppDb;

void main() {
  testWidgets('remove demo data tile deletes the demo set and disappears',
      (tester) async {
    final (db, business) = await testAppDb(setupComplete: true, demoData: true);
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    // The Data section is below the fold on the (lazy) Settings ListView.
    // Scroll to the target itself: stopping at "Load demo data" leaves
    // "Remove demo data" underneath the bottom navigation bar, where a tap
    // hits the nav instead.
    await tester.scrollUntilVisible(
      find.text('Remove demo data'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    // scrollUntilVisible stops as soon as the tile's edge is visible; its
    // centre can still sit under the bottom navigation bar. Drag once more
    // so the tap lands on the tile, not the nav.
    await tester.drag(
      find.byType(ListView).first,
      const Offset(0, -160),
    );
    await tester.pumpAndSettle();
    expect(find.text('Remove demo data'), findsOneWidget);

    await tester.tap(find.text('Remove demo data'));
    await tester.pumpAndSettle();
    expect(find.textContaining('4 sample products'), findsOneWidget);
    expect(find.textContaining('2 sample customers'), findsOneWidget);
    expect(find.textContaining('3 sample sales'), findsOneWidget);
    expect(find.textContaining('Back up first'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Demo data removed: 4 products'),
      findsOneWidget,
    );
    // The tile is gone: nothing demo is left to remove.
    expect(find.text('Remove demo data'), findsNothing);
    // The demo rows are gone from the database; the business row survives.
    expect((await ProductRepository(db).getProducts()).length, 0);
    expect((await CustomerRepository(db).getCustomers()).length, 0);
    expect((await SaleRepository(db).todaysSales()).length, 0);
    expect((await db.getBusiness())?.name, 'Biashara Yangu');

    await closeTestDb(tester, db);
  });

  testWidgets('remove demo data tile is hidden when no demo rows exist',
      (tester) async {
    final (db, business) = await testAppDb(setupComplete: true);
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    // The Data section is below the fold on the (lazy) Settings ListView.
    await tester.scrollUntilVisible(
      find.text('Load demo data'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Remove demo data'), findsNothing);
    // "Load demo data" is still offered (it is the way to get a demo set).
    expect(find.text('Load demo data'), findsOneWidget);

    await closeTestDb(tester, db);
  });
}
