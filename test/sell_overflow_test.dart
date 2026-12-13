// Issue 3 — Sell menu overflow + menu opacity.
//
// Regressions covered:
// (a) The customer bottom sheet overflowed by ~48px (and ~109px on device
//     with the keyboard open): showModalBottomSheet without
//     isScrollControlled caps the sheet at ~50% of the screen, and the
//     sheet was not keyboard-aware and not scrollable. Fixed with
//     isScrollControlled + SingleChildScrollView + viewInsets padding.
// (b) The product grid tiles overflowed by 13px at childAspectRatio 0.85:
//     a 2-line name + price + stock/chip needs ~175px but the inner Column
//     was ~162px. Fixed with childAspectRatio 0.75 (taller tiles).
// (c) Dark-mode card/sheet/dialog surfaces were semi-transparent
//     (cardOnDark 0x99172B4D, 60% alpha) so content showed through.
//     Fixed by pre-compositing to opaque 0xFF12223D.
// (d) The dashboard "Recent transactions" header Row overflowed by 101px
//     on the first frame (fallback font, ~1em per glyph, before Inter
//     loads). Fixed with Expanded + ellipsis on the title.
//
// The keyboard is simulated with FakeViewInsets (bottom: 300). If the
// harness cannot simulate a keyboard on a future Flutter version, the
// test still asserts scrollability + no overflow at the small size.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/theme/app_colors.dart';
import 'package:biashara_pos/main.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show closeTestDb, testAppDb;

Future<AppDatabase> _pumpApp(
  WidgetTester tester, {
  bool demoData = true,
  bool dark = false,
}) async {
  final (db, business) = await testAppDb(setupComplete: true, demoData: demoData);
  if (dark) {
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(themeMode: Value('dark')),
    );
  }
  final themedBusiness = await db.getBusiness();
  await tester.pumpWidget(buildApp(db: db, business: themedBusiness));
  await tester.pumpAndSettle();
  return db;
}

void main() {
  testWidgets('sale screen product grid has no overflow on a 360px phone',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _pumpApp(tester);
    // The dashboard header Row must not overflow on the first frame
    // (fallback-font flash) — the Expanded + ellipsis fix.
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Sell'));
    await tester.pumpAndSettle();
    // The 13px tile overflow regression: every product tile used to
    // overflow its fixed height.
    expect(tester.takeException(), isNull);
    expect(find.text('Isinya Feeds 90kg'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Mchele 5kg'),
      300,
      scrollable: find.descendant(
        of: find.byType(GridView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Mchele 5kg'), findsOneWidget);

    await closeTestDb(tester, db);
  });

  testWidgets('customer sheet stays usable with the keyboard open',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _pumpApp(tester);
    await tester.tap(find.text('Sell'));
    await tester.pumpAndSettle();

    // The customer row lives in the cart sheet, which appears once an
    // item is in the cart — add a product first (the real user flow).
    await tester.tap(find.text('Isinya Feeds 90kg'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Open the customer sheet (the row shows "Customer" + Walk-in).
    await tester.tap(find.text('Walk-in').first);
    await tester.pumpAndSettle();
    expect(find.text('Select customer'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Open the keyboard (300px) inside the add-customer form: the sheet
    // must scroll and pad for the keyboard instead of overflowing.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // The name field is still reachable: tap it and type.
    await tester.tap(find.widgetWithText(TextField, 'Customer name'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Customer name'),
      'Test Customer',
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Test Customer'), findsOneWidget);

    await closeTestDb(tester, db);
  });

  testWidgets('dark-mode surfaces are opaque; screens render in both themes',
      (tester) async {
    // Unit-level pin: a surface colour must be fully opaque. The old
    // 0x99172B4D (60% alpha) made every dark card/sheet/dialog/field
    // semi-transparent.
    expect((AppColors.cardOnDark.a * 255.0).round(), 0xFF);
    expect(AppColors.cardOnDark, const Color(0xFF12223D));

    // Widget-level: the affected screens pump cleanly in dark mode.
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _pumpApp(tester, dark: true);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Sell'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Settings'), findsWidgets);

    // Light mode still renders the same screens cleanly.
    await closeTestDb(tester, db);
    final db2 = await _pumpApp(tester, dark: false);
    await tester.tap(find.text('Sell'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await closeTestDb(tester, db2);
  });
}
