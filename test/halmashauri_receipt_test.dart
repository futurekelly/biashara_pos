// Stage 2: Halmashauri receipts (STAKABADHI YA MALIPO).
//
// Covers the 8 confirmed decisions: Kumb. Na. sequence from 0 with the
// fixed 23-char prefix, payment-party names (mandatory, saved,
// type-ahead), DD/MM/YYYY HH:MM:SS dates, the QR payload, template
// resolution + per-sale freeze, VAT/discount off + hidden for
// Halmashauri, and the receipt-number race fix (sequential recordSale
// calls get unique numbers and Kumb. Na.s).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:barcode_widget/barcode_widget.dart';
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/business_types.dart';
import 'package:biashara_pos/core/data/halmashauri.dart';
import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/providers/providers.dart';
import 'package:biashara_pos/core/services/pdf_service.dart';
import 'package:biashara_pos/core/services/receipt_text.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:biashara_pos/core/utils/receipt_format.dart';
import 'package:biashara_pos/features/receipts/receipt_detail_screen.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'database_test.dart' show insertTestProduct, openTestDb, todayPrefix;
import 'pdf_receipt_test.dart' show diskFontLoader;

const _kumbFirst = 'MC1353562023000262024250000000000';
const _kumbSecond = 'MC1353562023000262024250000000001';

Future<void> _setHalmashauriBusiness(AppDatabase db) async {
  await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
    const BusinessesCompanion(
      name: drift.Value('Halmashauri ya Jiji la Mwanza'),
      businessType: drift.Value('halmashauri'),
      taxRatePercent: drift.Value(0),
      discountEnabled: drift.Value(false),
      discountValue: drift.Value(0),
      setupComplete: drift.Value(true),
      isSample: drift.Value(false),
    ),
  );
}

Future<(Sale, Receipt)> _recordHalmashauriSale(
  AppDatabase db, {
  String receivedBy = 'Juma Khamis',
  String paidBy = 'Amina Juma',
  int priceMinor = 5000000, // TSh 50,000 — the sample receipt's total.
  String productName = 'Entertainment (MAMBALI)',
  String? naRefOverride,
  int? kumbSuffixOverride,
}) async {
  final productId = await insertTestProduct(
    db,
    name: productName,
    priceMinor: priceMinor,
    stock: 10,
  );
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
    receivedBy: receivedBy,
    paidBy: paidBy,
    naRefOverride: naRefOverride,
    kumbSuffixOverride: kumbSuffixOverride,
  );
  return (sale, await buildReceipt(db, sale));
}

Future<int> _counterValue(AppDatabase db) async {
  final rows = await db.select(db.counters).get();
  return rows.isEmpty ? -1 : rows.first.nextSuffix;
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = await openTestDb();
  });

  tearDown(() async {
    await db.close();
  });

  // --- Registration + business type ---------------------------------------

  test('halmashauri is first in the business-type suggestions', () {
    expect(BusinessTypes.suggestionKeys.first, 'halmashauri');
    expect(BusinessTypes.suggestionKeys,
        containsAll(['hardware', 'grocery', 'pharmacy', 'service']));
    expect(BusinessTypes.suggestionKeys.length, 9);
  });

  test('completeSetup with halmashauri sets VAT 0 and discount off', () async {
    await BusinessRepository(db).completeSetup(
      name: 'Halmashauri ya Jiji la Mwanza',
      businessType: 'halmashauri',
      currency: 'TSH',
      language: 'sw',
    );
    final business = await db.getBusiness();
    expect(business!.businessType, 'halmashauri');
    expect(business.taxRatePercent, 0);
    expect(business.discountEnabled, isFalse);
    expect(business.discountValue, 0);
    expect(business.setupComplete, isTrue);
    // Thermal paper defaults to 80mm for a new Halmashauri business.
    expect(business.paperWidth, 80);
  });

  test('completeSetup with another type leaves VAT/discount untouched',
      () async {
    await BusinessRepository(db).completeSetup(
      name: 'Duka la Juma',
      businessType: 'grocery',
      currency: 'TSH',
      language: 'en',
    );
    final business = await db.getBusiness();
    expect(business!.businessType, 'grocery');
    expect(business.taxRatePercent, 18);
    expect(business.discountEnabled, isTrue);
    expect(business.discountValue, 5);
    // Other types keep the column default (80mm) — unchanged.
    expect(business.paperWidth, 80);
  });

  test('switching an existing business TO halmashauri flips the flags',
      () async {
    await BusinessRepository(db).completeSetup(
      name: 'Duka la Juma',
      businessType: 'grocery',
      currency: 'TSH',
      language: 'en',
    );
    // The business already chose 58mm paper: the type switch must
    // NOT change that saved preference.
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(paperWidth: drift.Value(58)),
    );
    await BusinessRepository(db).setBusinessType('halmashauri');
    final business = await db.getBusiness();
    expect(business!.businessType, 'halmashauri');
    expect(business.taxRatePercent, 0);
    expect(business.discountEnabled, isFalse);
    expect(business.discountValue, 0);
    expect(business.paperWidth, 58);
  });

  test('switching away from halmashauri leaves the flags alone', () async {
    await BusinessRepository(db).completeSetup(
      name: 'Halmashauri ya Jiji la Mwanza',
      businessType: 'halmashauri',
      currency: 'TSH',
      language: 'sw',
    );
    await BusinessRepository(db).setBusinessType('grocery');
    final business = await db.getBusiness();
    expect(business!.businessType, 'grocery');
    // Flags stay 0/off — the user sets them from Settings if wanted.
    expect(business.taxRatePercent, 0);
    expect(business.discountEnabled, isFalse);
  });

  // --- Template resolution + per-sale freeze -------------------------------

  test('template derives from the business type when nothing is stored',
      () async {
    expect(effectiveBusinessTemplate(await db.getBusiness()),
        ReceiptTemplate.standard);
    await _setHalmashauriBusiness(db);
    expect(effectiveBusinessTemplate(await db.getBusiness()),
        ReceiptTemplate.halmashauri);
  });

  test('an explicit stored template beats the business type', () async {
    await _setHalmashauriBusiness(db);
    // Halmashauri business, standard template chosen in Settings.
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(receiptTemplate: drift.Value('standard')),
    );
    expect(effectiveBusinessTemplate(await db.getBusiness()),
        ReceiptTemplate.standard);
    // General business, halmashauri template chosen.
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        businessType: drift.Value('general'),
        receiptTemplate: drift.Value('halmashauri'),
      ),
    );
    expect(effectiveBusinessTemplate(await db.getBusiness()),
        ReceiptTemplate.halmashauri);
  });

  test('a recorded sale freezes its template; later changes do not rewrite it',
      () async {
    await _setHalmashauriBusiness(db);
    final (sale, receipt) = await _recordHalmashauriSale(db);
    expect(receipt.isHalmashauri, isTrue);
    expect(receipt.kumbNo, _kumbFirst);
    // The business switches to a general shop with a standard template.
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        businessType: drift.Value('general'),
        receiptTemplate: drift.Value('standard'),
      ),
    );
    final reprint = await buildReceipt(db, sale);
    expect(reprint.isHalmashauri, isTrue,
        reason: 'historical receipts keep the template they were issued with');
    expect(reprint.kumbNo, _kumbFirst);
    expect(reprint.receivedBy, 'Juma Khamis');
    expect(reprint.paidBy, 'Amina Juma');
    // But a NEW sale after the switch is standard, frozen as such.
    final (_, second) = await _recordHalmashauriSale(
      db,
      productName: 'Chai 500g',
      priceMinor: 50000,
    );
    expect(second.isHalmashauri, isFalse);
    expect(second.kumbNo, _kumbSecond,
        reason: 'the counter keeps going across the template switch');
  });

  // --- Kumb. Na. sequence ---------------------------------------------------

  test('first sale on a fresh DB gets suffix 0000000000, then 0000000001',
      () async {
    await _setHalmashauriBusiness(db);
    final (first, firstReceipt) = await _recordHalmashauriSale(db);
    expect(first.kumbNo, _kumbFirst);
    expect(first.kumbNo!.length, 33);
    expect(firstReceipt.kumbNo, _kumbFirst);
    expect(firstReceipt.receiptNo, '${todayPrefix()}-0001');
    expect(await _counterValue(db), 1);

    final (second, secondReceipt) = await _recordHalmashauriSale(
      db,
      productName: 'Chai 500g',
      priceMinor: 50000,
    );
    expect(second.kumbNo, _kumbSecond);
    expect(secondReceipt.kumbNo, _kumbSecond);
    expect(second.receiptNo, '${todayPrefix()}-0002');
    expect(await _counterValue(db), 2);
  });

  test('recordSale never leaves kumbNo NULL on a new sale', () async {
    final (sale, receipt) = await _recordHalmashauriSale(db);
    expect(sale.kumbNo, isNotNull);
    expect(receipt.kumbNo, isNotNull);
    final rows = await db.select(db.sales).get();
    expect(rows.every((s) => s.kumbNo != null), isTrue);
  });

  test('recordSale generates a unique UUID naRef, stable on reprint',
      () async {
    await _setHalmashauriBusiness(db);
    final naRefPattern = RegExp(
      r'^[0-9A-F]{8}-[0-9A-F]{4}-4[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}$',
    );
    final (first, firstReceipt) = await _recordHalmashauriSale(db);
    expect(first.naRef, isNotNull);
    expect(first.naRef, matches(naRefPattern));
    expect(firstReceipt.naRef, first.naRef);
    // The Na. reference is a different field from the Kumb. Na.
    expect(first.naRef, isNot(first.kumbNo));
    // Re-reading the sale returns the identical Na. reference.
    final reread = (await db.select(db.sales).get()).first;
    expect(reread.naRef, first.naRef);
    final reprint = await buildReceipt(db, first);
    expect(reprint.naRef, first.naRef);
    expect(reprint.qrPayload, firstReceipt.qrPayload);
    // A second sale gets a different Na. reference.
    final (second, _) = await _recordHalmashauriSale(
      db,
      productName: 'Chai 500g',
      priceMinor: 50000,
    );
    expect(second.naRef, isNotNull);
    expect(second.naRef, matches(naRefPattern));
    expect(second.naRef, isNot(first.naRef));
  });

  test('58mm stays selectable for a halmashauri business', () async {
    await BusinessRepository(db).completeSetup(
      name: 'Halmashauri ya Jiji la Mwanza',
      businessType: 'halmashauri',
      currency: 'TSH',
      language: 'sw',
    );
    // New Halmashauri businesses default to 80mm; the user can still
    // pick 58mm in printer settings and it sticks.
    var business = await db.getBusiness();
    expect(business!.paperWidth, 80);
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(paperWidth: drift.Value(58)),
    );
    business = await db.getBusiness();
    expect(business!.paperWidth, 58);
    final (_, receipt) = await _recordHalmashauriSale(db);
    expect(receipt.isHalmashauri, isTrue);
    expect(receipt.naRef, isNotNull);
  });

  test('reprint keeps the same kumbNo and the same QR payload', () async {
    await _setHalmashauriBusiness(db);
    final (sale, first) = await _recordHalmashauriSale(db);
    final second = await buildReceipt(db, sale);
    expect(second.kumbNo, first.kumbNo);
    expect(second.naRef, first.naRef);
    expect(second.qrPayload, first.qrPayload);
    expect(second.receiptNo, first.receiptNo);
  });

  test('sequential recordSale calls get unique receipt numbers and kumbNos',
      () async {
    await _setHalmashauriBusiness(db);
    final receiptNos = <String>{};
    final kumbNos = <String>{};
    for (var i = 0; i < 5; i++) {
      final (sale, _) = await _recordHalmashauriSale(
        db,
        productName: 'Item $i',
        priceMinor: 100000,
      );
      receiptNos.add(sale.receiptNo);
      kumbNos.add(sale.kumbNo!);
    }
    expect(receiptNos.length, 5);
    expect(kumbNos.length, 5);
    expect(
      kumbNos.toList()..sort(),
      [
        'MC1353562023000262024250000000000',
        'MC1353562023000262024250000000001',
        'MC1353562023000262024250000000002',
        'MC1353562023000262024250000000003',
        'MC1353562023000262024250000000004',
      ],
    );
    expect(await _counterValue(db), 5);
  });

  // --- Preview peeks + Na. override (28 Dec, rule amended openly) ---------

  test('peekNextKumbNo is read-only and predicts the next sale exactly',
      () async {
    await _setHalmashauriBusiness(db);
    final repo = SaleRepository(db);
    // Fresh DB: no counter row yet; the peek previews suffix 0 WITHOUT
    // creating the row, and repeating it changes nothing.
    expect(await repo.peekNextKumbNo(), _kumbFirst);
    expect(await db.select(db.counters).get(), isEmpty);
    expect(await repo.peekNextKumbNo(), _kumbFirst);
    expect(await db.select(db.counters).get(), isEmpty);

    final (first, _) = await _recordHalmashauriSale(db);
    expect(first.kumbNo, _kumbFirst);

    // After one sale the peek advances, still without consuming anything.
    expect(await repo.peekNextKumbNo(), _kumbSecond);
    expect(await _counterValue(db), 1);
    expect(await repo.peekNextKumbNo(), _kumbSecond);
    expect(await _counterValue(db), 1);

    // The next sale gets exactly the peeked value.
    final (second, _) = await _recordHalmashauriSale(
      db,
      productName: 'Chai 500g',
      priceMinor: 50000,
    );
    expect(second.kumbNo, _kumbSecond);
  });

  test('recordSale(naRefOverride:) stores the previewed Na. verbatim',
      () async {
    await _setHalmashauriBusiness(db);
    const previewedNa = '3F2504E0-4F89-41D3-9A0C-0305E82C3301';
    final (sale, receipt) =
        await _recordHalmashauriSale(db, naRefOverride: previewedNa);
    expect(sale.naRef, previewedNa, reason: 'previewed Na. == saved Na.');
    expect(receipt.naRef, previewedNa);
    expect(receipt.qrPayload, contains('|NA:$previewedNa|'));
    // A reprint carries the identical Na.
    final reprint = await buildReceipt(db, sale);
    expect(reprint.naRef, previewedNa);

    // Null/blank keeps the old behaviour: a fresh generated UUID v4.
    final (generated, _) = await _recordHalmashauriSale(
      db,
      productName: 'Chai 500g',
      priceMinor: 50000,
    );
    expect(generated.naRef, isNotNull);
    expect(generated.naRef, isNot(previewedNa));
    expect(
      generated.naRef,
      matches(RegExp(
        r'^[0-9A-F]{8}-[0-9A-F]{4}-4[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}$',
      )),
    );
    final (blank, _) = await _recordHalmashauriSale(
      db,
      productName: 'Maji 1L',
      priceMinor: 10000,
      naRefOverride: '   ',
    );
    expect(blank.naRef, isNot(blank.kumbNo));
    expect(blank.naRef, isNot(previewedNa));
    expect(blank.naRef!.trim(), isNotEmpty);
  });

  // --- Emergency manual Kumb. Na. override (30 Dec, rule amended) ----------

  test('manual Kumb. Na. suffix already issued is blocked', () async {
    await _setHalmashauriBusiness(db);
    final repo = SaleRepository(db);
    final (first, _) = await _recordHalmashauriSale(db);
    expect(first.kumbNo, _kumbFirst);
    expect(await repo.isKumbSuffixUsed(0), isTrue);

    await expectLater(
      _recordHalmashauriSale(
        db,
        productName: 'Chai 500g',
        priceMinor: 50000,
        kumbSuffixOverride: 0,
      ),
      throwsA(isA<KumbNoInUseException>()),
    );
    expect((await db.select(db.sales).get()).length, 1,
        reason: 'blocked override creates no sale');
    expect(await _counterValue(db), 1,
        reason: 'blocked override leaves the counter unchanged');
  });

  test('voided sale Kumb. Na. suffix cannot be reused manually', () async {
    await _setHalmashauriBusiness(db);
    final repo = SaleRepository(db);
    final (first, _) = await _recordHalmashauriSale(db);
    await repo.voidSale(first.id, 'mistake');
    expect(await repo.isKumbSuffixUsed(0), isTrue,
        reason: 'voided sales stay in the uniqueness check');

    await expectLater(
      _recordHalmashauriSale(
        db,
        productName: 'Chai 500g',
        priceMinor: 50000,
        kumbSuffixOverride: 0,
      ),
      throwsA(isA<KumbNoInUseException>()),
    );
    expect(await _counterValue(db), 1);
    final (next, _) = await _recordHalmashauriSale(
      db,
      productName: 'Maji 1L',
      priceMinor: 10000,
    );
    expect(next.kumbNo, _kumbSecond);
  });

  test('manual suffix above the counter jumps the counter past it', () async {
    await _setHalmashauriBusiness(db);
    final (sale, _) = await _recordHalmashauriSale(
      db,
      productName: 'Manual jump',
      priceMinor: 10000,
      kumbSuffixOverride: 5,
    );
    expect(sale.kumbNo, formatKumbNo(5));
    expect(await _counterValue(db), 6);

    final (next, _) = await _recordHalmashauriSale(
      db,
      productName: 'After jump',
      priceMinor: 10000,
    );
    expect(next.kumbNo, formatKumbNo(6),
        reason: 'automatic numbering continues after the manual value');
    expect(await _counterValue(db), 7);
  });

  test('gap-fill suffix below the counter leaves the counter unchanged',
      () async {
    await _setHalmashauriBusiness(db);
    await _recordHalmashauriSale(
      db,
      productName: 'Raise counter',
      priceMinor: 10000,
      kumbSuffixOverride: 4,
    );
    expect(await _counterValue(db), 5);

    final (gap, _) = await _recordHalmashauriSale(
      db,
      productName: 'Fill gap',
      priceMinor: 10000,
      kumbSuffixOverride: 2,
    );
    expect(gap.kumbNo, formatKumbNo(2));
    expect(await _counterValue(db), 5,
        reason: 'gap-fill must not move the counter backwards or forwards');

    final (next, _) = await _recordHalmashauriSale(
      db,
      productName: 'Next automatic',
      priceMinor: 10000,
    );
    expect(next.kumbNo, formatKumbNo(5));
  });

  test('manual Kumb. Na. is stored in the sale and final QR payload',
      () async {
    await _setHalmashauriBusiness(db);
    const manualSuffix = 42;
    final manualKumb = formatKumbNo(manualSuffix);
    final repo = SaleRepository(db);
    final (sale, receipt) = await _recordHalmashauriSale(
      db,
      productName: 'Manual QR',
      priceMinor: 50000,
      kumbSuffixOverride: manualSuffix,
    );
    expect(sale.kumbNo, manualKumb);
    expect(receipt.kumbNo, manualKumb);
    expect(receipt.qrPayload, startsWith('KUMB:$manualKumb|'));
    final reprint = await buildReceipt(db, sale);
    expect(reprint.kumbNo, manualKumb);
    expect(reprint.qrPayload, receipt.qrPayload);
    expect(await repo.isKumbSuffixUsed(manualSuffix), isTrue);
    expect(await repo.peekNextKumbNo(), formatKumbNo(manualSuffix + 1),
        reason: 'counter advanced past the manual suffix');
  });

  test('deleting demo data never reuses a kumbNo', () async {
    expect(await db.loadDemoData(), isTrue);
    await _setHalmashauriBusiness(db);
    // Demo sales were inserted by the seeder (NULL kumbNo); the first
    // real sale still starts at suffix 0 — the counter is separate.
    final (sale, _) = await _recordHalmashauriSale(db);
    expect(sale.kumbNo, _kumbFirst);
    await db.removeDemoData();
    final (next, _) = await _recordHalmashauriSale(
      db,
      productName: 'Chai 500g',
      priceMinor: 50000,
    );
    expect(next.kumbNo, _kumbSecond);
  });

  // --- QR payload -----------------------------------------------------------

  test('QR payload has the exact pipe-delimited structure', () async {
    await _setHalmashauriBusiness(db);
    final (_, receipt) = await _recordHalmashauriSale(db);
    expect(receipt.naRef, isNotNull);
    final d = receipt.date;
    String two(int n) => n.toString().padLeft(2, '0');
    final expected = 'KUMB:$_kumbFirst'
        '|TAREHE:${two(d.day)}/${two(d.month)}/${d.year}'
        '|MUDA:${two(d.hour)}:${two(d.minute)}:${two(d.second)}'
        '|NA:${receipt.naRef}'
        '|JUMLA:50000';
    expect(receipt.qrPayload, expected);
    expect(buildQrPayload(receipt), expected);
    // No verification claims anywhere near the payload.
    expect(receipt.qrPayload.toLowerCase(), isNot(contains('verif')));
    expect(receipt.qrPayload.toLowerCase(), isNot(contains('tra')));
  });

  test('QR payload differs between two sales', () async {
    await _setHalmashauriBusiness(db);
    final (_, first) = await _recordHalmashauriSale(db);
    final (_, second) = await _recordHalmashauriSale(
      db,
      productName: 'Chai 500g',
      priceMinor: 50000,
    );
    expect(first.qrPayload, isNot(second.qrPayload));
    expect(second.qrPayload, contains('JUMLA:500'));
    expect(second.qrPayload, contains(_kumbSecond));
  });

  test('shared date formatter renders DD/MM/YYYY HH:MM:SS', () {
    expect(formatReceiptDateTime(DateTime(2025, 5, 9, 13, 5, 34)),
        '09/05/2025 13:05:34');
    expect(formatReceiptDate(DateTime(2025, 5, 9, 13, 5, 34)),
        '2025-05-09 13:05');
  });

  // --- Payment parties ------------------------------------------------------

  test('payment parties: save-if-new dedupes, suggestions are role-separated',
      () async {
    final repo = PaymentPartyRepository(db);
    expect(await repo.saveIfNew(role: 'receiver', name: 'Juma Khamis'),
        isTrue);
    expect(await repo.saveIfNew(role: 'receiver', name: 'Juma Khamis'),
        isFalse,
        reason: 'already saved for that role');
    // Same name as a payer is a different row (roles are separate).
    expect(await repo.saveIfNew(role: 'payer', name: 'Juma Khamis'),
        isTrue);
    expect(await repo.saveIfNew(role: 'receiver', name: '  '), isFalse);
    await repo.saveIfNew(role: 'receiver', name: 'Juma Mwalimu');

    // Suggestions appear only while typing; empty query suggests nothing.
    expect(await repo.suggest(role: 'receiver', query: ''), isEmpty);
    expect(await repo.suggest(role: 'receiver', query: 'jum'),
        ['Juma Khamis', 'Juma Mwalimu']);
    // Case-insensitive match.
    expect(await repo.suggest(role: 'receiver', query: 'JUMA'),
        ['Juma Khamis', 'Juma Mwalimu']);
    // Receiver names never suggest for the payer field.
    expect(await repo.suggest(role: 'payer', query: 'jum'), ['Juma Khamis']);
    expect(await repo.suggest(role: 'payer', query: 'mwalimu'), isEmpty);
  });

  test('recordSale saves the payer/receiver names for future suggestions',
      () async {
    await _setHalmashauriBusiness(db);
    await _recordHalmashauriSale(db);
    final repo = PaymentPartyRepository(db);
    expect(await repo.suggest(role: 'receiver', query: 'juma'),
        ['Juma Khamis']);
    expect(await repo.suggest(role: 'payer', query: 'amina'), ['Amina Juma']);
  });

  // --- Sale validation (SaleNotifier.completeSale) --------------------------

  test('completeSale refuses a halmashauri sale with blank parties', () async {
    await _setHalmashauriBusiness(db);
    final business = await db.getBusiness();
    final productId = await insertTestProduct(db, stock: 10);
    final product = (await ProductRepository(db).getById(productId))!;
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        currentBusinessProvider.overrideWith((ref) => business),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(saleProvider.notifier);
    notifier.addProduct(product);
    notifier.setTendered(1000000);
    // No names yet: the sale must NOT complete.
    expect(await notifier.completeSale(), isNull);
    expect(container.read(saleProvider).error, 'halmashauriPartiesRequired');
    expect((await SaleRepository(db).todaysSales()).length, 0);
    // One name only is still refused.
    notifier.setReceivedBy('Juma Khamis');
    expect(await notifier.completeSale(), isNull);
    // Both names: completes, and the draft resets blank afterwards.
    notifier.setPaidBy('Amina Juma');
    final sale = await notifier.completeSale();
    expect(sale, isNotNull);
    expect(sale!.kumbNo, _kumbFirst);
    expect(sale.receivedBy, 'Juma Khamis');
    expect(sale.paidBy, 'Amina Juma');
    final draft = container.read(saleProvider);
    // Fast Mode: the receiver may prefill from the last-used name, but
    // the payer always starts blank.
    expect(draft.paidBy, '');
    expect(draft.error, isNull);
  });

  test('completeSale does not require parties for a standard sale', () async {
    final business = await db.getBusiness();
    final productId = await insertTestProduct(db, stock: 10);
    final product = (await ProductRepository(db).getById(productId))!;
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        currentBusinessProvider.overrideWith((ref) => business),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(saleProvider.notifier);
    notifier.addProduct(product);
    notifier.setTendered(1000000);
    final sale = await notifier.completeSale();
    expect(sale, isNotNull);
    expect(sale!.receivedBy, isNull);
    expect(sale.paidBy, isNull);
  });

  // --- VAT/discount absent for Halmashauri ----------------------------------

  test('halmashauri totals have no VAT and no discount', () async {
    await BusinessRepository(db).completeSetup(
      name: 'Halmashauri ya Jiji la Mwanza',
      businessType: 'halmashauri',
      currency: 'TSH',
      language: 'sw',
    );
    final business = await db.getBusiness();
    final totals = Pricing.totals(
      subtotal: const Money(5000000),
      discountEnabled: business!.discountEnabled,
      discountType: business.discountType,
      discountValue: business.discountValue,
      taxRatePercent: business.taxRatePercent,
      taxInclusive: business.taxInclusive,
    );
    expect(totals.discountAmount.minor, 0);
    expect(totals.taxAmount.minor, 0);
    expect(totals.total.minor, 5000000);
  });

  // --- Plain-text mirror ------------------------------------------------------

  test('text receipt mirrors the halmashauri layout', () async {
    await _setHalmashauriBusiness(db);
    final (_, receipt) = await _recordHalmashauriSale(db);
    final text = buildTextReceipt(receipt);
    expect(text, contains('STAKABADHI YA MALIPO'));
    expect(text, contains('Kumb. Na.'));
    expect(text, contains(_kumbFirst));
    // Na. is the sale's own UUID reference — never the date-based
    // receipt number, which appears nowhere on this receipt.
    expect(receipt.naRef, isNotNull);
    expect(text, contains('Na. ${receipt.naRef}'));
    expect(text, isNot(contains(receipt.receiptNo)));
    expect(text, contains('Tarehe:'));
    expect(text, matches(RegExp(r'Tarehe: \d{2}/\d{2}/\d{4} \d{2}:\d{2}:\d{2}')));
    expect(text, contains('Maelezo'));
    expect(text, contains('JUMLA:'));
    expect(text, contains('Mpokea Fedha: Juma Khamis'));
    expect(text, contains('Mlipaji: Amina Juma'));
    expect(text, contains('[ QR: ${receipt.qrPayload} ]'));
    expect(text, contains('*** MWISHO WA STAKABADHI ***'));
    expect(text, isNot(contains('barcode:')));
    expect(text, isNot(contains('ASANTE')));
    expect(text, isNot(contains('VAT')));
  });

  // --- On-screen card + QR widget --------------------------------------------

  testWidgets('halmashauri card renders the QR widget without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _setHalmashauriBusiness(db);
    final (_, receipt) = await _recordHalmashauriSale(db);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HalmashauriReceiptCard(receipt: receipt),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('STAKABADHI YA MALIPO'), findsOneWidget);
    expect(find.textContaining(_kumbFirst), findsOneWidget);
    // Na. shows the sale's UUID reference; the date-based receipt
    // number appears nowhere on the card.
    expect(find.text(receipt.naRef!), findsOneWidget);
    expect(find.text(receipt.receiptNo), findsNothing);
    expect(find.textContaining('Juma Khamis'), findsOneWidget);
    expect(find.textContaining('Amina Juma'), findsOneWidget);
    expect(find.text('*** MWISHO WA STAKABADHI ***'), findsOneWidget);
    expect(find.byType(BarcodeWidget), findsOneWidget);
    final qr = tester.widget<BarcodeWidget>(find.byType(BarcodeWidget));
    // BarcodeWidget stores the payload as bytes.
    final qrData = qr.data is String
        ? qr.data as String
        : String.fromCharCodes(qr.data as List<int>);
    expect(qrData, receipt.qrPayload);
    expect(find.text('ASANTE · THANK YOU'), findsNothing);
  });

  // --- Visual verification artifacts -----------------------------------------
  //
  // Renders the Halmashauri card to a PNG and the 58mm + 80mm thermal
  // PDFs to files, for comparison against the client's sample photo. The PNG is
  // the delivery artifact; the PDF proves the print path renders too.

  testWidgets('visual preview: halmashauri card PNG + thermal PDF',
      (tester) async {
    // physicalSize is in PHYSICAL pixels: 720 at DPR 2.0 = 360 logical
    // px, a real phone width. (360 physical at DPR 2 would be 180
    // logical px and overflow the card — that was a test bug, not a
    // card bug.)
    tester.view.physicalSize = const Size(720, 2000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await _setHalmashauriBusiness(db);
    final (_, receipt) = await _recordHalmashauriSale(db);
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.white,
          body: SingleChildScrollView(
            child: RepaintBoundary(
              key: boundaryKey,
              child: HalmashauriReceiptCard(receipt: receipt),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Engine raster work (toImage / toByteData) AND real file/network IO
    // must run inside runAsync: under the testWidgets fake-async zone
    // those futures never complete on their own — the PNG capture
    // finished, then the test hung in the PDF font load until the
    // 10-minute timeout. (The real app is unaffected: it never runs
    // under FakeAsync.)
    // Paths are relative to the package dir (flutter test runs with cwd
    // = app/), so the previews land next to the project folder on any
    // machine, not just this VM's /home/hatch path.
    final pngPath = '../halmashauri-receipt-preview.png';
    final pdfPath = '../halmashauri-receipt-preview-58mm.pdf';
    final pdf80Path = '../halmashauri-receipt-preview-80mm.pdf';
    late final List<int> pdfBytes;
    late final List<int> pdf80Bytes;
    await tester.runAsync(() async {
      final boundary = boundaryKey.currentContext!.findRenderObject()
          as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = png!.buffer.asUint8List();
      expect(bytes.length, greaterThan(1000));
      await File(pngPath).writeAsBytes(bytes);
      pdfBytes = await PdfReceiptService(fontLoader: diskFontLoader)
          .buildReceiptPdf(receipt, layout: ReceiptPdfLayout.thermal58);
      await File(pdfPath).writeAsBytes(pdfBytes);
      // 80mm too, so the Kumb. Na. on one line can be seen directly.
      pdf80Bytes = await PdfReceiptService(fontLoader: diskFontLoader)
          .buildReceiptPdf(receipt, layout: ReceiptPdfLayout.thermal80);
      await File(pdf80Path).writeAsBytes(pdf80Bytes);
    });
    // Sync file checks: async dart:io (File.exists/length) outside
    // runAsync never completes under the testWidgets fake-async zone
    // — that was the hang: the body had finished in under 2 s and the
    // test then sat in `await File(...).exists()` until the timeout.
    expect(File(pngPath).existsSync(), isTrue);
    expect(File(pngPath).lengthSync(), greaterThan(1000));
    expect(pdfBytes.length, greaterThan(500));
    expect(pdfBytes[0], 0x25); // %PDF-
    expect(File(pdfPath).existsSync(), isTrue);
    expect(pdf80Bytes.length, greaterThan(500));
    expect(pdf80Bytes[0], 0x25); // %PDF-
    expect(File(pdf80Path).existsSync(), isTrue);
  });
}
