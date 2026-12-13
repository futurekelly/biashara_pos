// Receipt style editor: saving, canceling, per-sale freezing and the
// "use as default" toggle. These exercise the real screen through GoRouter.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/receipt_style.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:biashara_pos/features/receipts/receipt_detail_screen.dart'
    show HalmashauriReceiptCard;
import 'package:biashara_pos/main.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'database_test.dart' show insertTestProduct, openTestDb;
import 'widget_test.dart' show closeTestDb;

Future<AppDatabase> _business(AppDatabase db) async {
  await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
    const BusinessesCompanion(
      name: Value('Halmashauri ya Juma'),
      businessType: Value('halmashauri'),
      setupComplete: Value(true),
      isSample: Value(false),
      taxRatePercent: Value(0),
      discountEnabled: Value(false),
    ),
  );
  return db;
}

Future<int> _recordSale(AppDatabase db) async {
  final productId = await insertTestProduct(db, stock: 10);
  final product = (await ProductRepository(db).getById(productId))!;
  final totals = Pricing.totals(
    subtotal: Money(product.priceMinor),
    discountEnabled: false,
    discountType: 'percent',
    discountValue: 0,
    taxRatePercent: 0,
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
    taxRatePercent: 0,
    paymentMethod: 'cash',
    tendered: totals.total,
    receivedBy: 'Juma Khamis',
    paidBy: 'Amina Juma',
  );
  return sale.id;
}

Future<void> _openEditor(
  WidgetTester tester,
  AppDatabase db, {
  int? saleId,
}) async {
  final business = await db.getBusiness();
  await tester.pumpWidget(buildApp(db: db, business: business));
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(NavigationBar));
  final path = saleId == null
      ? '/settings/receipt-style'
      : '/receipts/$saleId/style';
  // push, not go: the editor must sit on top of the shell so Save can pop
  // back and an unsaved edit can be discarded with the back button.
  GoRouter.of(context).push(path);
  await tester.pumpAndSettle();
}

/// Scrolls the editor's lazy ListView until [finder] is built and visible.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

/// Expands the separator section and increments its character count once.
Future<void> _bumpSeparator(WidgetTester tester) async {
  await _scrollTo(tester, find.text('Separator lines'));
  await tester.tap(find.text('Separator lines'));
  await tester.pumpAndSettle();
  final add = find.byIcon(Icons.add_circle_outline).first;
  await _scrollTo(tester, add);
  await tester.tap(add);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('saving from Settings persists the business default',
      (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);
    expect(tester.takeException(), isNull);
    // The live preview is at the top, before any scrolling disposes it.
    expect(find.byType(HalmashauriReceiptCard), findsOneWidget);

    await _bumpSeparator(tester);
    await _save(tester);

    final saved = await db.getBusiness();
    expect(
      ReceiptStyle.decode(saved!.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count + 1,
    );
    await closeTestDb(tester, db);
  });

  testWidgets('Cancel/back discards an unsaved edit', (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);
    await _bumpSeparator(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();

    final business = await db.getBusiness();
    expect(
      ReceiptStyle.decode(business!.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count,
    );
    await closeTestDb(tester, db);
  });

  testWidgets('per-sale save freezes the sale and leaves the business alone',
      (tester) async {
    final db = await _business(await openTestDb());
    final saleId = await _recordSale(db);
    await _openEditor(tester, db, saleId: saleId);
    expect(tester.takeException(), isNull);

    await _bumpSeparator(tester);
    await _save(tester);

    final sale = await SaleRepository(db).getById(saleId);
    expect(sale!.receiptStyleJson, isNotNull);
    expect(
      ReceiptStyle.decode(sale.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count + 1,
    );

    final business = await db.getBusiness();
    expect(
      ReceiptStyle.decode(business!.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count,
      reason: 'the business default stays untouched',
    );

    await closeTestDb(tester, db);
  });

  testWidgets('"Use as default" also updates the business on a sale save',
      (tester) async {
    final db = await _business(await openTestDb());
    final saleId = await _recordSale(db);
    await _openEditor(tester, db, saleId: saleId);

    await _scrollTo(tester, find.text('This and future receipts'));
    await tester.tap(find.text('This and future receipts'));
    await tester.pumpAndSettle();
    await _bumpSeparator(tester);
    await _save(tester);

    final sale = await SaleRepository(db).getById(saleId);
    expect(
      ReceiptStyle.decode(sale!.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count + 1,
    );
    final business = await db.getBusiness();
    expect(
      ReceiptStyle.decode(business!.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count + 1,
      reason: 'use-as-default writes the business style too',
    );

    await closeTestDb(tester, db);
  });

  testWidgets('Reset to default restores the shipped style', (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);
    await _bumpSeparator(tester);
    await _scrollTo(tester, find.text('Reset to default'));
    await tester.tap(find.text('Reset to default'));
    await tester.pumpAndSettle();
    // Reset now asks for confirmation before wiping customizations.
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    await _save(tester);

    final business = await db.getBusiness();
    expect(ReceiptStyle.decode(business!.receiptStyleJson),
        ReceiptStyle.halmashauriDefault());
    await closeTestDb(tester, db);
  });
}
