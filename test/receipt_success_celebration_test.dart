// Feature C: the receipt success screen celebrates only when it is opened
// straight after a saved sale (`celebrate=1`), and never when the app or the
// Android system has animations reduced.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:biashara_pos/features/sale/sale_celebration.dart';
import 'package:biashara_pos/main.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'database_test.dart' show insertTestProduct, openTestDb;
import 'widget_test.dart' show closeTestDb;

Future<AppDatabase> _pumpSuccess(
  WidgetTester tester, {
  required bool celebrate,
  bool reduceAnimations = false,
  String language = 'en',
}) async {
  final db = await openTestDb();
  await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
    BusinessesCompanion(
      name: const Value('Biashara Yangu'),
      setupComplete: const Value(true),
      isSample: const Value(false),
      reduceAnimations: Value(reduceAnimations),
      language: Value(language),
    ),
  );
  final productId = await insertTestProduct(db, stock: 10);
  final product = (await ProductRepository(db).getById(productId))!;
  final totals = Pricing.totals(
    subtotal: Money(product.priceMinor),
    discountEnabled: false,
    discountType: 'percent',
    discountValue: 0,
    taxRatePercent: 18,
    taxInclusive: false,
  );
  final sale = await SaleRepository(db).recordSale(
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
    discountValue: 0,
    taxRatePercent: 18,
    paymentMethod: 'cash',
    tendered: totals.total,
  );
  final business = await db.getBusiness();
  await tester.pumpWidget(buildApp(db: db, business: business));
  await tester.pumpAndSettle();

  // Language-independent anchor: the shell's nav bar is present on the
  // dashboard in both EN and SW ("New sale" is localized).
  final context = tester.element(find.byType(NavigationBar));
  final flag = celebrate ? '&celebrate=1' : '';
  GoRouter.of(context).go('/receipt-success?sale=${sale.id}$flag');
  await tester.pumpAndSettle();
  return db;
}

void main() {
  testWidgets('celebrates a sale completed in this visit', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _pumpSuccess(tester, celebrate: true);
    expect(tester.takeException(), isNull);
    expect(find.byType(SaleCelebration), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('does not celebrate when the sale flag is absent',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _pumpSuccess(tester, celebrate: false);
    expect(tester.takeException(), isNull);
    expect(find.byType(SaleCelebration), findsNothing);
    // "Sale complete" is both the AppBar title and the body heading.
    expect(find.text('Sale complete'), findsWidgets);
    await closeTestDb(tester, db);
  });

  testWidgets('Reduce animations suppresses the celebration', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _pumpSuccess(
      tester,
      celebrate: true,
      reduceAnimations: true,
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(SaleCelebration), findsNothing);
    // "Sale complete" is both the AppBar title and the body heading.
    expect(find.text('Sale complete'), findsWidgets);
    await closeTestDb(tester, db);
  });

  testWidgets('success actions fit at 360x800 in Swahili', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _pumpSuccess(
      tester,
      celebrate: false,
      language: 'sw',
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Shiriki'), findsOneWidget);
    expect(find.text('Pakua'), findsOneWidget);
    expect(find.text('Chapisha'), findsOneWidget);
    await closeTestDb(tester, db);
  });
}
