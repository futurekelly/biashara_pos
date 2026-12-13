// Day 3: the receipt detail screen has a Reprint button for a past
// receipt, and (Fix C) no receipt surface carries the old
// "This is not a fiscal receipt" wording any more — the footer is the
// neutral "ASANTE · THANK YOU" in both languages.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/services/receipt_text.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:biashara_pos/main.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'database_test.dart' show insertTestProduct, openTestDb;
import 'widget_test.dart' show closeTestDb;

Future<AppDatabase> _pumpWithSale(
  WidgetTester tester, {
  String language = 'en',
  String businessType = 'general',
}) async {
  final db = await openTestDb();
  // The business row is set BEFORE the sale is recorded: recordSale
  // freezes the receipt template from the business's effective template.
  await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
    BusinessesCompanion(
      name: const Value('Biashara Yangu'),
      businessType: Value(businessType),
      setupComplete: const Value(true),
      isSample: const Value(false),
      language: Value(language),
      taxRatePercent:
          Value(businessType == 'halmashauri' ? 0 : 18),
      discountEnabled: Value(businessType != 'halmashauri'),
      discountValue: Value(businessType == 'halmashauri' ? 0 : 5),
    ),
  );
  final productId = await insertTestProduct(db, stock: 10);
  final product = (await ProductRepository(db).getById(productId))!;
  final totals = Pricing.totals(
    subtotal: Money(product.priceMinor),
    discountEnabled: businessType != 'halmashauri',
    discountType: 'percent',
    discountValue: businessType == 'halmashauri' ? 0 : 5,
    taxRatePercent: businessType == 'halmashauri' ? 0 : 18,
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
    discountValue: businessType == 'halmashauri' ? 0 : 5,
    taxRatePercent: businessType == 'halmashauri' ? 0 : 18,
    paymentMethod: 'cash',
    tendered: totals.total,
    receivedBy: businessType == 'halmashauri' ? 'Juma Khamis' : null,
    paidBy: businessType == 'halmashauri' ? 'Amina Juma' : null,
  );
  final business = await db.getBusiness();
  await tester.pumpWidget(buildApp(db: db, business: business));
  await tester.pumpAndSettle();
  // Dashboard -> Receipts tab -> the recorded receipt row. The bottom-nav
  // label follows the app language.
  final receiptsTab = language == 'sw' ? 'Risiti' : 'Receipts';
  await tester.tap(find.text(receiptsTab));
  await tester.pumpAndSettle();
  await tester.tap(find.text(sale.receiptNo).first);
  await tester.pumpAndSettle();
  return db;
}

void main() {
  testWidgets('receipt detail shows a Reprint button (EN)', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _pumpWithSale(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Reprint'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('receipt detail shows a Reprint button (SW)', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _pumpWithSale(tester, language: 'sw');
    expect(tester.takeException(), isNull);
    expect(find.text('Chapisha tena'), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('receipt detail footer is the thank-you, not the old phrase',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _pumpWithSale(tester);
    expect(find.text('ASANTE · THANK YOU'), findsOneWidget);
    expect(find.text('This is not a fiscal receipt'), findsNothing);
    await closeTestDb(tester, db);
  });

  testWidgets('halmashauri receipt detail shows the council card, not ASANTE',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _pumpWithSale(tester, businessType: 'halmashauri');
    expect(tester.takeException(), isNull);
    expect(find.text('STAKABADHI YA MALIPO'), findsOneWidget);
    expect(find.text('*** MWISHO WA STAKABADHI ***'), findsOneWidget);
    expect(find.textContaining('MC1353562023000262024250000000000'),
        findsOneWidget);
    expect(find.textContaining('Juma Khamis'), findsOneWidget);
    expect(find.textContaining('Amina Juma'), findsOneWidget);
    // The standard card (barcode + thank-you footer) is not shown.
    expect(find.text('ASANTE · THANK YOU'), findsNothing);
    // Reprint is still offered.
    expect(find.text('Reprint'), findsOneWidget);
    await closeTestDb(tester, db);
  });

  test('text receipt footer is the thank-you, not the old phrase', () async {
    final db = await openTestDb();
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
    final receipt =
        await buildReceipt(db, sale);
    final text = buildTextReceipt(receipt);
    expect(text, contains('ASANTE · THANK YOU'));
    expect(text.toLowerCase(), isNot(contains('fiscal')));
    await db.close();
  });
}
