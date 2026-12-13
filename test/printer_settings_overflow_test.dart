// Fix B repro: Printer settings ("Kichapishi") right overflow (~56px).
// Pumps the real screen at a 360x800 phone surface in EN and SW and
// fails if any overflow is reported.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/main.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show closeTestDb, testAppDb;

Future<void> _openPrinterSettings(
  WidgetTester tester, {
  String language = 'en',
  bool dark = false,
}) async {
  final (db, business) = await testAppDb(setupComplete: true);
  await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
    BusinessesCompanion(
      language: Value(language),
      themeMode: Value(dark ? 'dark' : 'light'),
    ),
  );
  final updated = await db.getBusiness();
  await tester.pumpWidget(buildApp(db: db, business: updated));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  // Bottom-nav labels follow the app language.
  final settingsTab = language == 'sw' ? 'Mipangilio' : 'Settings';
  await tester.tap(find.text(settingsTab));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  // Settings -> Printer settings row (title is the printer-mode label;
  // the row sits below the fold, so scroll it into view first).
  final printerRowText =
      language == 'sw' ? 'Aina ya kichapishi' : 'Printer mode';
  await tester.scrollUntilVisible(
    find.text(printerRowText),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(printerRowText));
  await tester.pumpAndSettle();
  // Hand the db back via the tester binding is awkward; the caller closes
  // it through the stored reference below.
  _lastDb = db;
  // ignore: unused_local_variable
  final _ = business;
}

dynamic _lastDb;

void main() {
  testWidgets('printer settings has no overflow at 360x800 (EN light)',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _openPrinterSettings(tester);
    // AppBar title + the printer section title on the new screen.
    expect(find.text('Printer settings'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await closeTestDb(tester, _lastDb);
  });

  testWidgets('printer settings has no overflow at 360x800 (SW light)',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _openPrinterSettings(tester, language: 'sw');
    // AppBar title + the printer section title on the new screen.
    expect(find.text('Mipangilio ya kichapishi'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await closeTestDb(tester, _lastDb);
  });

  testWidgets('printer settings has no overflow at 360x800 (EN dark)',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _openPrinterSettings(tester, dark: true);
    // AppBar title + the printer section title on the new screen.
    expect(find.text('Printer settings'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await closeTestDb(tester, _lastDb);
  });
}
