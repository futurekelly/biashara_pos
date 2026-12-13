// Receipt numbers are date + daily serial (YYYYMMDD-NNNN).
//
// Covers the numbering rules: first receipt of a fresh day, incrementing
// within a day, never reusing a voided number, the same serial on two
// different days giving different numbers, old-format rows ("0005")
// still counting towards the serial, and the serial growing past 9999
// instead of truncating.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';

import 'database_test.dart' show insertTestProduct, openTestDb;

/// Inserts a sale row directly (bypassing recordSale, so the date and the
/// receipt number are exactly the ones the test wants).
Future<void> _insertSale(
  AppDatabase db,
  String receiptNo,
  DateTime date, {
  String status = 'paid',
}) async {
  await db.into(db.sales).insert(
        SalesCompanion.insert(
          receiptNo: receiptNo,
          date: date,
          subtotalMinor: 100000,
          taxRatePercent: 18,
          taxAmountMinor: 18000,
          totalMinor: 118000,
          paymentMethod: 'cash',
          amountTenderedMinor: 118000,
          status: drift.Value(status),
        ),
      );
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = await openTestDb();
  });

  tearDown(() async {
    await db.close();
  });

  test('first receipt of a fresh day is YYYYMMDD-0001', () async {
    expect(
      await SaleRepository(db).nextReceiptNo(on: DateTime(2026, 12, 1)),
      '20261201-0001',
    );
  });

  test('serial increments within a day and ignores other days', () async {
    await _insertSale(db, '20261201-0001', DateTime(2026, 12, 1, 9, 0));
    await _insertSale(db, '20261201-0002', DateTime(2026, 12, 1, 10, 0));
    await _insertSale(db, '20261202-0001', DateTime(2026, 12, 2, 9, 0));
    expect(
      await SaleRepository(db).nextReceiptNo(on: DateTime(2026, 12, 1)),
      '20261201-0003',
    );
    expect(
      await SaleRepository(db).nextReceiptNo(on: DateTime(2026, 12, 2)),
      '20261202-0002',
    );
  });

  test('never reuses a voided sale number', () async {
    await _insertSale(db, '20261201-0001', DateTime(2026, 12, 1, 9, 0));
    await _insertSale(
      db,
      '20261201-0002',
      DateTime(2026, 12, 1, 10, 0),
      status: 'voided',
    );
    await _insertSale(db, '20261201-0003', DateTime(2026, 12, 1, 11, 0));
    expect(
      await SaleRepository(db).nextReceiptNo(on: DateTime(2026, 12, 1)),
      '20261201-0004',
    );
  });

  test('same serial on two different days gives different numbers',
      () async {
    await _insertSale(db, '20261201-0001', DateTime(2026, 12, 1, 9, 0));
    await _insertSale(db, '20261202-0001', DateTime(2026, 12, 2, 9, 0));
    final first =
        await SaleRepository(db).nextReceiptNo(on: DateTime(2026, 12, 1));
    final second =
        await SaleRepository(db).nextReceiptNo(on: DateTime(2026, 12, 2));
    expect(first, '20261201-0002');
    expect(second, '20261202-0002');
    expect(first, isNot(second));
  });

  test('old-format rows today still count towards the serial', () async {
    await _insertSale(db, '0005', DateTime(2026, 12, 1, 8, 58));
    await _insertSale(db, '0007', DateTime(2026, 12, 1, 9, 42));
    expect(
      await SaleRepository(db).nextReceiptNo(on: DateTime(2026, 12, 1)),
      '20261201-0008',
    );
  });

  test('old- and new-format rows mix: max serial wins', () async {
    await _insertSale(db, '0005', DateTime(2026, 12, 1, 8, 58));
    await _insertSale(db, '20261201-0007', DateTime(2026, 12, 1, 9, 42));
    expect(
      await SaleRepository(db).nextReceiptNo(on: DateTime(2026, 12, 1)),
      '20261201-0008',
    );
  });

  test('serial past 9999 grows to 5 digits, never truncates', () async {
    await _insertSale(db, '20261201-9999', DateTime(2026, 12, 1, 9, 0));
    expect(
      await SaleRepository(db).nextReceiptNo(on: DateTime(2026, 12, 1)),
      '20261201-10000',
    );
  });

  test('sequential recordSale calls get unique receipt numbers (race fix)',
      () async {
    // The receipt number is computed INSIDE the recordSale transaction
    // now: two sales recorded back-to-back must never collide on the
    // UNIQUE constraint, even though each read the same "today" set.
    final repo = SaleRepository(db);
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
    final first = await repo.recordSale(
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
    final second = await repo.recordSale(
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
    expect(first.receiptNo, isNot(second.receiptNo));
    expect(first.kumbNo, isNotNull);
    expect(second.kumbNo, isNotNull);
    expect(first.kumbNo, isNot(second.kumbNo));
  });
}
