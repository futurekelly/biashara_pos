// Regression tests for the discount/VAT zero crash (1 Dec 2026).
//
// Root cause: the settings dialogs created their TextEditingController in
// the calling method and disposed it right after `showDialog` returned.
// The dialog subtree stays mounted through its exit animation, and saving
// the business row rebuilds it — the next frame the TextField subscribed
// to the disposed controller ("used after being disposed"), the build
// aborted mid-frame, and the `_dependents.isEmpty` assertion fired.
// The crash was value-independent (a nonzero discount crashed too); the
// user happened to try 0 first. Fix: dialogs own their controllers in
// their State (lib/core/widgets/dialog_forms.dart) + value equality on
// ThemeSettings so a business write does not rebuild the whole app.
// Run: flutter test test/settings_discount_test.dart
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:biashara_pos/main.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show closeTestDb, testAppDb;

Future<void> _goSettings(WidgetTester tester) async {
  // Language-independent anchor: the shell's nav bar is present on every
  // /home variant (dashboard for standard, bidhaa grid for Halmashauri).
  final context = tester.element(find.byType(NavigationBar));
  GoRouter.of(context).go('/settings');
  await tester.pumpAndSettle();
}

Future<void> _setDiscount(WidgetTester tester, String value) async {
  // The Discount row sits below the fold on the 800x600 test surface, and
  // the settings ListView lazily disposes off-screen rows — so scroll until
  // the row is built instead of assuming it is already in the tree.
  await tester.scrollUntilVisible(find.text('Discount type'), 200);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Discount type').first);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, value);
  await tester.pump();
  await tester.tap(find.text('Save').last);
  await tester.pumpAndSettle();
}

Future<void> _setVat(WidgetTester tester, String value) async {
  // The VAT row is in the Business section at the top of the list. Rows
  // above the viewport are disposed by the lazy ListView, so drag the list
  // back to the top first (scrollUntilVisible cannot find a disposed row
  // above the current offset).
  await tester.drag(find.byType(ListView).first, const Offset(0, 2000));
  await tester.pumpAndSettle();
  final tile = find.text('VAT rate (%)');
  await tester.tap(tile.first);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, value);
  await tester.pump();
  await tester.tap(find.text('Save').last);
  await tester.pumpAndSettle();
}

Future<Business?> _business(AppDatabase db) =>
    BusinessRepository(db).getBusiness();

/// Totals for a TSh 10,000 subtotal under the business's saved config.
SaleTotals _totalsFor(Business b) => Pricing.totals(
      subtotal: const Money(1000000),
      discountEnabled: b.discountEnabled,
      discountType: b.discountType,
      discountValue: b.discountValue,
      taxRatePercent: b.taxRatePercent,
      taxInclusive: b.taxInclusive,
    );

void main() {
  testWidgets('discount 0 alone does not crash and saves 0', (tester) async {
    final (db, business) = await testAppDb(setupComplete: true);
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    await _goSettings(tester);
    await _setDiscount(tester, '0');
    expect(tester.takeException(), isNull);
    final saved = await _business(db);
    expect(saved!.discountValue, 0);
    // Totals stay correct: no discount, 18% VAT on the full subtotal.
    final totals = _totalsFor(saved);
    expect(totals.discountAmount.minor, 0);
    expect(totals.taxAmount.minor, 180000);
    expect(totals.total.minor, 1180000);
    await closeTestDb(tester, db);
  });

  testWidgets('VAT 0 alone does not crash and saves 0', (tester) async {
    final (db, business) = await testAppDb(setupComplete: true);
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    await _goSettings(tester);
    await _setVat(tester, '0');
    expect(tester.takeException(), isNull);
    final saved = await _business(db);
    expect(saved!.taxRatePercent, 0);
    // 5% discount still applies; VAT is zero.
    final totals = _totalsFor(saved);
    expect(totals.discountAmount.minor, 50000);
    expect(totals.taxAmount.minor, 0);
    expect(totals.total.minor, 950000);
    await closeTestDb(tester, db);
  });

  testWidgets('discount 0 AND VAT 0 together do not crash', (tester) async {
    final (db, business) = await testAppDb(setupComplete: true);
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    await _goSettings(tester);
    await _setDiscount(tester, '0');
    expect(tester.takeException(), isNull);
    await _setVat(tester, '0');
    expect(tester.takeException(), isNull);
    final saved = await _business(db);
    expect(saved!.discountValue, 0);
    expect(saved.taxRatePercent, 0);
    final totals = _totalsFor(saved);
    expect(totals.discountAmount.minor, 0);
    expect(totals.taxAmount.minor, 0);
    expect(totals.total.minor, 1000000);
    await closeTestDb(tester, db);
  });

  testWidgets('values back to nonzero save and compute correctly',
      (tester) async {
    final (db, business) = await testAppDb(setupComplete: true);
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    await _goSettings(tester);
    await _setDiscount(tester, '0');
    await _setVat(tester, '0');
    expect(tester.takeException(), isNull);
    await _setDiscount(tester, '5');
    await _setVat(tester, '18');
    expect(tester.takeException(), isNull);
    final saved = await _business(db);
    expect(saved!.discountValue, 5);
    expect(saved.taxRatePercent, 18);
    // 5% of 1,000,000 = 50,000; 18% of 950,000 = 171,000; total 1,121,000.
    final totals = _totalsFor(saved);
    expect(totals.discountAmount.minor, 50000);
    expect(totals.taxAmount.minor, 171000);
    expect(totals.total.minor, 1121000);
    await closeTestDb(tester, db);
  });

  testWidgets('halmashauri business hides VAT and discount in Settings',
      (tester) async {
    final (db, _) = await testAppDb(setupComplete: true);
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        businessType: Value('halmashauri'),
        taxRatePercent: Value(0),
        discountEnabled: Value(false),
        discountValue: Value(0),
      ),
    );
    // buildApp overrides currentBusinessProvider with the object passed
    // in — it does NOT stream the DB — so re-fetch after the update,
    // or Settings would still see the stale standard-type business.
    final business = await db.getBusiness();
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    await _goSettings(tester);
    // Scroll through the whole list first: ListView lazily disposes
    // off-screen rows, so "findsNothing" only means something after
    // every section has had a chance to build.
    final list = find.byType(ListView).first;
    for (var i = 0; i < 6; i++) {
      await tester.drag(list, const Offset(0, -800));
      await tester.pumpAndSettle();
    }
    for (var i = 0; i < 6; i++) {
      await tester.drag(list, const Offset(0, 800));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    expect(find.text('VAT rate (%)'), findsNothing);
    expect(find.text('Prices include VAT'), findsNothing);
    expect(find.text('Discount enabled'), findsNothing);
    expect(find.text('Discount type'), findsNothing);
    // The receipt template row IS there instead.
    expect(find.text('Receipt template'), findsWidgets);
    await closeTestDb(tester, db);
  });

  testWidgets('standard business still shows VAT and discount in Settings',
      (tester) async {
    final (db, business) = await testAppDb(setupComplete: true);
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    await _goSettings(tester);
    expect(find.text('VAT rate (%)'), findsOneWidget);
    // The Discount section is below the fold: scroll to it.
    await tester.scrollUntilVisible(find.text('Discount type'), 200);
    await tester.pumpAndSettle();
    expect(find.text('Discount enabled'), findsOneWidget);
    // The template row is in the Business section above the Discount
    // section: drag the list back to the top first — scrollUntilVisible
    // cannot find a row the lazy ListView has disposed above the
    // viewport (same pattern as _setVat above).
    await tester.drag(find.byType(ListView).first, const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(find.text('Receipt template'), findsWidgets);
    await closeTestDb(tester, db);
  });
}
