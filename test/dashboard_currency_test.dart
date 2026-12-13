// Fix A: dashboard money shows the business currency code ("TSH 3,139"),
// not plain digits. The code comes from the business row — never a
// hardcoded "TSH" — so changing the currency to KSh changes the display.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:biashara_pos/main.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'database_test.dart' show insertTestProduct, openTestDb;
import 'widget_test.dart' show closeTestDb;

Future<(AppDatabase, Business?)> _pumpDashboard(
  WidgetTester tester, {
  String language = 'en',
  String currency = 'TSH',
}) async {
  final db = await openTestDb();
  final productId = await insertTestProduct(db, stock: 10);
  final product = (await ProductRepository(db).getById(productId))!;
  // Sukari 1kg at TSh 2,800, 5% discount, 18% VAT: subtotal 280000,
  // discount 14000, VAT 47900, total 313900 minor = TSh 3,139.
  final totals = Pricing.totals(
    subtotal: Money(product.priceMinor),
    discountEnabled: true,
    discountType: 'percent',
    discountValue: 5,
    taxRatePercent: 18,
    taxInclusive: false,
  );
  await SaleRepository(db).recordSale(
    customerId: null,
    lines: [
      SaleLineInput(
        productId: product.id,
        name: product.name,
        qty: 1,
        unitPriceMinor: product.priceMinor,
      ),
    ],
    totals: totals,
    discountType: 'percent',
    discountValue: 5,
    taxRatePercent: 18,
    paymentMethod: 'cash',
    tendered: totals.total,
  );
  await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
    BusinessesCompanion(
      name: const Value('Biashara Yangu'),
      setupComplete: const Value(true),
      isSample: const Value(false),
      language: Value(language),
      currency: Value(currency),
    ),
  );
  final business = await db.getBusiness();
  await tester.pumpWidget(buildApp(db: db, business: business));
  await tester.pumpAndSettle();
  return (db, business);
}

void main() {
  testWidgets('dashboard stat cards and breakdown show TSH',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final (db, _) = await _pumpDashboard(tester);
    expect(tester.takeException(), isNull);
    // Sales today (stat card) + payment breakdown (cash row) both carry
    // the code. The recent-transactions row keeps plain receipt figures.
    expect(find.text('TSH 3,139'), findsNWidgets(2));
    // Profit today: (2,800 - 0 cost) x 1 = TSh 2,800.
    expect(find.text('TSH 2,800'), findsOneWidget);
    // No bare stat value: the only plain "3,139" is the recent-transactions
    // trailing figure (below the fold — scroll it into view first).
    await tester.scrollUntilVisible(
      find.text('3,139'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('3,139'), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('dashboard shows the same code in Swahili (TSH is neutral)',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final (db, _) = await _pumpDashboard(tester, language: 'sw');
    expect(tester.takeException(), isNull);
    expect(find.text('TSH 3,139'), findsNWidgets(2));
    expect(find.text('TSH 2,800'), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('dashboard follows the business currency, not a hardcoded TSH',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final (db, _) = await _pumpDashboard(tester, currency: 'KSh');
    expect(tester.takeException(), isNull);
    expect(find.text('KSh 3,139'), findsNWidgets(2));
    expect(find.text('TSH 3,139'), findsNothing);
    await closeTestDb(tester, db);
  });
}
