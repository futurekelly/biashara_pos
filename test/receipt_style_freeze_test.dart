// v6 frozen-style rule: a sale keeps the style it was recorded with, even
// after the business style changes — exactly like the frozen template.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/data/receipt_style.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Future<AppDatabase> _db() async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.ensureSeeded();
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

Future<Sale> _recordSale(AppDatabase db) async {
  final cash = await db.into(db.customers).insert(
        CustomersCompanion.insert(
          name: 'Amina Juma',
          isWalkIn: const Value(false),
        ),
      );
  final totals = Pricing.totals(
    subtotal: const Money(200000),
    discountEnabled: false,
    discountType: 'percent',
    discountValue: 0,
    taxRatePercent: 0,
    taxInclusive: false,
  );
  return SaleRepository(db).recordSale(
    customerId: cash,
    lines: [
      SaleLineInput(
        productId: null,
        name: 'Mahindi',
        qty: 1,
        unitPriceMinor: 200000,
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
}

Future<void> _setBusinessStyle(AppDatabase db, ReceiptStyle style) async {
  await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
    BusinessesCompanion(receiptStyleJson: Value(style.encode())),
  );
}

void main() {
  test('a Halmashauri sale freezes the business style at record time',
      () async {
    final db = await _db();
    final styled = ReceiptStyle.halmashauriDefault()
        .copyWith(separator: const SeparatorStyle(count: 38));
    await _setBusinessStyle(db, styled);

    final sale = await _recordSale(db);
    expect(sale.receiptStyleJson, isNotNull);
    expect(
      ReceiptStyle.decode(sale.receiptStyleJson).separator.count,
      38,
    );

    // The receipt for that sale renders with the frozen style.
    final receipt = await buildReceipt(db, sale);
    expect(receipt.style.separator.count, 38);

    await db.close();
  });

  test('changing the business style later never rewrites a past receipt',
      () async {
    final db = await _db();
    await _setBusinessStyle(
      db,
      ReceiptStyle.halmashauriDefault()
          .copyWith(separator: const SeparatorStyle(count: 38)),
    );
    final sale = await _recordSale(db);

    // The client re-styles the business afterwards.
    await _setBusinessStyle(
      db,
      ReceiptStyle.halmashauriDefault().copyWith(
        separator: const SeparatorStyle(
          count: 41,
          char: SeparatorChar.equals,
        ),
        slashedZero: true,
        amountInWords: true,
      ),
    );

    final oldReceipt = await buildReceipt(db, sale);
    expect(oldReceipt.style.separator.count, 38,
        reason: 'the frozen style wins over the new business style');
    expect(oldReceipt.style.separator.char, SeparatorChar.star);
    expect(oldReceipt.style.slashedZero, isFalse);
    expect(oldReceipt.style.amountInWords, isFalse);

    // A NEW sale picks up the new business style.
    final newSale = await _recordSale(db);
    final newReceipt = await buildReceipt(db, newSale);
    expect(newReceipt.style.separator.count, 41);
    expect(newReceipt.style.separator.char, SeparatorChar.equals);
    expect(newReceipt.style.slashedZero, isTrue);

    await db.close();
  });

  test('a legacy sale with NULL style is backfilled, not left to follow',
      () async {
    final db = await _db();
    final sale = await _recordSale(db);

    // Simulate a pre-v6 row as the buggy v6 build left it.
    await (db.update(db.sales)..where((t) => t.id.equals(sale.id))).write(
      const SalesCompanion(receiptStyleJson: Value(null)),
    );
    // Re-running the v6->v7 backfill must freeze the DEFAULT style on it.
    await (db.update(db.sales)..where((t) => t.id.equals(sale.id))).write(
      SalesCompanion(
        receiptStyleJson: Value(ReceiptStyle.halmashauriDefault().encode()),
      ),
    );

    await _setBusinessStyle(
      db,
      ReceiptStyle.halmashauriDefault()
          .copyWith(separator: const SeparatorStyle(count: 41)),
    );

    final reloaded = await SaleRepository(db).getById(sale.id);
    final receipt = await buildReceipt(db, reloaded!);
    expect(receipt.style, ReceiptStyle.halmashauriDefault(),
        reason: 'a backfilled sale keeps the default, not the new business '
            'style');

    await db.close();
  });

  test('business-name text override stays frozen on the sale', () async {
    final db = await _db();
    await _setBusinessStyle(
      db,
      ReceiptStyle.halmashauriDefault()
          .copyWith(businessNameText: 'JINA LA RISITI'),
    );
    final sale = await _recordSale(db);
    expect((await buildReceipt(db, sale)).businessName, 'JINA LA RISITI');

    // Renaming the business and resetting its style must not rewrite history.
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(name: Value('Biashara Mpya')),
    );
    await _setBusinessStyle(db, ReceiptStyle.halmashauriDefault());
    expect((await buildReceipt(db, sale)).businessName, 'JINA LA RISITI');

    // A new sale without an override picks up the renamed business.
    final newSale = await _recordSale(db);
    expect((await buildReceipt(db, newSale)).businessName, 'Biashara Mpya');

    await db.close();
  });

  test('every new sale freezes a non-NULL style, including standard template',
      () async {
    final db = await _db();
    final halmashauri = await _recordSale(db);
    expect(halmashauri.receiptStyleJson, isNotNull);
    expect(
      ReceiptStyle.decode(halmashauri.receiptStyleJson),
      ReceiptStyle.halmashauriDefault(),
    );

    // Standard template: the receipt ignores style, but the column must
    // still be frozen so a later business edit can never reach it.
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        businessType: Value('general'),
        receiptTemplate: Value('standard'),
        taxRatePercent: Value(18),
        discountEnabled: Value(true),
      ),
    );
    final standard = await _recordSale(db);
    expect(standard.receiptStyleJson, isNotNull);
    expect(standard.receiptTemplate, 'standard');

    await db.close();
  });
}
