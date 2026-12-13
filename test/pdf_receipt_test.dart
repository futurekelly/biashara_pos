// Day 2 corrections §6: receipt download must be a GENUINE PDF, and §4:
// the seller line appears on receipts only when the setting is on.
import 'dart:io';
import 'dart:typed_data';

import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/services/pdf_service.dart';
import 'package:biashara_pos/core/services/receipt_text.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';

import 'database_test.dart' show insertTestProduct, openTestDb;

Future<(AppDatabase, Receipt)> _recordedReceipt(AppDatabase db) async {
  final productId = await insertTestProduct(db, stock: 10);
  final product = (await ProductRepository(db).getById(productId))!;
  final totals = Pricing.totals(
    subtotal: Money(product.priceMinor),
    discountEnabled: true,
    discountType: 'percent',
    discountValue: 5,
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
    discountValue: 5,
    taxRatePercent: 18,
    paymentMethod: 'cash',
    tendered: totals.total,
  );
  return (db, await buildReceipt(db, sale));
}

bool _isPdf(List<int> bytes) =>
    bytes.length > 4 &&
    bytes[0] == 0x25 && // %
    bytes[1] == 0x50 && // P
    bytes[2] == 0x44 && // D
    bytes[3] == 0x46 && // F
    bytes[4] == 0x2D; // -

/// Loads the bundled font files from disk. Plain `test()` does not
/// initialise the widget binding, so `rootBundle.load` throws there; the
/// project directory is the working directory when `flutter test` runs,
/// so the asset files are readable directly. Shared with
/// pdf_fonts_test.dart.
Future<ByteData> diskFontLoader(String assetPath) async {
  final bytes = await File(assetPath).readAsBytes();
  return ByteData.sublistView(bytes);
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = await openTestDb();
  });

  tearDown(() async {
    await db.close();
  });

  test('A4 PDF is a genuine PDF (not a renamed text file)', () async {
    final (_, receipt) = await _recordedReceipt(db);
    final bytes = await PdfReceiptService(fontLoader: diskFontLoader).buildReceiptPdf(receipt);
    expect(_isPdf(bytes), isTrue, reason: 'missing %PDF- header');
    expect(bytes.length, greaterThan(1000));
    // The old .txt format started with the business name as plain text.
    final head = String.fromCharCodes(bytes.take(20));
    expect(head.startsWith('BIASHARA'), isFalse);
  });

  test('thermal PDFs (58mm and 80mm) are genuine PDFs too', () async {
    final (_, receipt) = await _recordedReceipt(db);
    for (final layout in [
      ReceiptPdfLayout.thermal58,
      ReceiptPdfLayout.thermal80,
    ]) {
      final bytes = await PdfReceiptService(fontLoader: diskFontLoader)
          .buildReceiptPdf(receipt, layout: layout);
      expect(_isPdf(bytes), isTrue, reason: '$layout missing %PDF- header');
      expect(bytes.length, greaterThan(500));
    }
  });

  test('PDF totals come from the recorded sale', () async {
    final (_, receipt) = await _recordedReceipt(db);
    // Sukari 1kg at TSh 2,800, 5% discount, 18% VAT:
    // subtotal 280000, discount 14000, taxable 266000,
    // VAT 47880 minor = TSh 478.80, rounded to the nearest whole TSh
    // (Money.roundToTsh) → 47900; total 313900 minor units.
    expect(receipt.subtotal.minor, 280000);
    expect(receipt.discountAmount.minor, 14000);
    expect(receipt.taxAmount.minor, 47900);
    expect(receipt.total.minor, 313900);
    final bytes = await PdfReceiptService(fontLoader: diskFontLoader).buildReceiptPdf(receipt);
    expect(_isPdf(bytes), isTrue);
  });

  test('seller line is hidden by default', () async {
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        sellerName: drift.Value('Kelvin'),
        showSellerOnReceipt: drift.Value(false),
      ),
    );
    final (_, receipt) = await _recordedReceipt(db);
    expect(receipt.sellerLine, isNull);
    expect(buildTextReceipt(receipt).contains('Served by'), isFalse);
  });

  test('seller line shows when the setting is on', () async {
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        sellerName: drift.Value('Kelvin'),
        showSellerOnReceipt: drift.Value(true),
      ),
    );
    final (_, receipt) = await _recordedReceipt(db);
    expect(receipt.sellerLine, 'Kelvin');
    expect(buildTextReceipt(receipt).contains('Served by Kelvin'), isTrue);
    final bytes = await PdfReceiptService(fontLoader: diskFontLoader).buildReceiptPdf(receipt);
    expect(_isPdf(bytes), isTrue);
  });

  test('seller line stays hidden when no seller name is set', () async {
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        showSellerOnReceipt: drift.Value(true),
      ),
    );
    final (_, receipt) = await _recordedReceipt(db);
    expect(receipt.sellerLine, isNull);
  });

  // --- Halmashauri (STAKABADHI YA MALIPO) --------------------------------
  //
  // Thermal 58/80mm and A4 all render the council layout from the
  // recorded sale: genuine PDFs (not text), with a QR code instead of
  // the Code 128 barcode. The PDF bytes cannot be text-searched reliably
  // (subset fonts), so these tests pin the format + that the Halmashauri
  // build path runs for every layout without throwing.

  test('halmashauri thermal PDFs (58mm and 80mm) are genuine PDFs', () async {
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        name: drift.Value('Halmashauri ya Jiji la Mwanza'),
        businessType: drift.Value('halmashauri'),
        taxRatePercent: drift.Value(0),
        discountEnabled: drift.Value(false),
        discountValue: drift.Value(0),
      ),
    );
    final (_, receipt) = await _recordedHalmashauriReceipt(db);
    expect(receipt.isHalmashauri, isTrue);
    expect(receipt.kumbNo, isNotNull);
    for (final layout in [
      ReceiptPdfLayout.thermal58,
      ReceiptPdfLayout.thermal80,
    ]) {
      final bytes = await PdfReceiptService(fontLoader: diskFontLoader)
          .buildReceiptPdf(receipt, layout: layout);
      expect(_isPdf(bytes), isTrue, reason: '$layout missing %PDF- header');
      expect(bytes.length, greaterThan(500));
    }
  });

  test('halmashauri thermal wrap: Kumb. Na. fits one line at 80mm', () {
    const fontSize = PdfReceiptService.halmashauriThermalFontSize;
    const kumbNo = 'MC1353562023000262024250000000000';
    expect(kumbNo.length, 33);
    // 80mm: exactly 43 chars per line — the full 'Kumb. Na. <ref>'
    // line (43 chars) fits on one line, as does 'Na. <uuid>' (40).
    expect(PdfReceiptService.thermalWrapChars(80, fontSize), 43);
    expect('Kumb. Na. $kumbNo'.length, 43);
    // 58mm: only 30 chars per line, so the reference wraps over two
    // lines like the photo — fully visible, never clipped or truncated.
    expect(PdfReceiptService.thermalWrapChars(58, fontSize), 30);
    expect('Kumb. Na. $kumbNo'.length, greaterThan(30));
  });

  test('halmashauri A4 PDF is a genuine PDF too', () async {
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        name: drift.Value('Halmashauri ya Jiji la Mwanza'),
        businessType: drift.Value('halmashauri'),
        taxRatePercent: drift.Value(0),
        discountEnabled: drift.Value(false),
        discountValue: drift.Value(0),
      ),
    );
    final (_, receipt) = await _recordedHalmashauriReceipt(db);
    final bytes = await PdfReceiptService(fontLoader: diskFontLoader)
        .buildReceiptPdf(receipt, layout: ReceiptPdfLayout.a4);
    expect(_isPdf(bytes), isTrue);
    expect(bytes.length, greaterThan(1000));
  });
}

Future<(AppDatabase, Receipt)> _recordedHalmashauriReceipt(
  AppDatabase db,
) async {
  final productId = await insertTestProduct(
    db,
    name: 'Entertainment (MAMBALI)',
    priceMinor: 5000000,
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
    receivedBy: 'Juma Khamis',
    paidBy: 'Amina Juma',
  );
  return (db, await buildReceipt(db, sale));
}
