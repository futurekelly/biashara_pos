import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/main.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<(AppDatabase, Business?)> testAppDb({
  bool setupComplete = false,
  bool demoData = false,
}) async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.ensureSeeded();
  if (demoData) await db.loadDemoData();
  if (setupComplete) {
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        name: Value('Biashara Yangu'),
        setupComplete: Value(true),
        isSample: Value(false),
      ),
    );
  }
  final business = await db.getBusiness();
  return (db, business);
}

/// Unmounts the app, lets Drift's stream-cleanup timers fire, then closes
/// the in-memory database. Drift keeps a zero-duration timer after the last
/// stream subscription ends; closing the db in a tearDown (after the test
/// zone stops advancing fake time) hangs the test for the full 10-minute
/// test timeout, so the close happens here, inside the test body.
Future<void> closeTestDb(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  // Advance fake time (not a zero pump): Drift's stream-cleanup timer is a
  // zero-duration Timer.run that only fires when the clock moves.
  await tester.pump(const Duration(seconds: 1));
  await db.close();
}

void main() {
  testWidgets('boots to the welcome guide when setup is incomplete',
      (tester) async {
    final (db, business) = await testAppDb();
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to BPOS'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('welcome guide pages through five screens to setup',
      (tester) async {
    final (db, business) = await testAppDb();
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();

    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Your data stays yours'), findsOneWidget);
    expect(find.text('Start using BPOS'), findsOneWidget);

    await tester.tap(find.text('Start using BPOS'));
    await tester.pumpAndSettle();
    expect(find.text('Set up your shop'), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('welcome guide Skip opens business setup', (tester) async {
    final (db, business) = await testAppDb();
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Set up your shop'), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('welcome guide follows the selected language', (tester) async {
    final (db, business) = await testAppDb();
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kiswahili'));
    await tester.pumpAndSettle();
    expect(find.text('Karibu kwenye BPOS'), findsOneWidget);
    expect(find.text('Endelea'), findsOneWidget);
    expect(find.text('Ruka'), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('boots to the dashboard when setup is complete',
      (tester) async {
    final (db, business) = await testAppDb(setupComplete: true);
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    expect(find.textContaining('Good'), findsWidgets);
    expect(find.text('New sale'), findsOneWidget);
    expect(find.text('Isinya Feeds 90kg'), findsNothing);
    await closeTestDb(tester, db);
  });

  testWidgets('bottom nav renders on the dashboard and the sale tab',
      (tester) async {
    final (db, business) =
        await testAppDb(setupComplete: true, demoData: true);
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    // The dashboard lives inside the shell now (Day 2 corrections §3):
    // all six tabs are visible immediately, without tapping "New sale".
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Sell'), findsOneWidget);
    expect(find.text('Products'), findsOneWidget);
    expect(find.text('Receipts'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    await tester.tap(find.text('New sale'));
    await tester.pumpAndSettle();
    expect(find.text('Sell'), findsOneWidget);
    expect(find.text('Products'), findsOneWidget);
    // Demo products are listed on the sale screen (name-ordered grid:
    // Mchele is in row 2, so scroll the grid to bring it into view).
    expect(find.text('Isinya Feeds 90kg'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Mchele 5kg'),
      300,
      scrollable: find.descendant(
        of: find.byType(GridView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Mchele 5kg'), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('bottom nav is localized in Swahili and fits at 360x800',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final (db, _) = await testAppDb(setupComplete: true);
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(language: Value('sw')),
    );
    final business = await db.getBusiness();
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final nav = find.byType(NavigationBar);
    for (final label in [
      'Nyumbani',
      'Uza',
      'Bidhaa',
      'Risiti',
      'Ripoti',
      'Mipangilio',
    ]) {
      expect(
        find.descendant(of: nav, matching: find.text(label)),
        findsOneWidget,
      );
    }
    await closeTestDb(tester, db);
  });
}
