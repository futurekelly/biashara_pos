// Day 3: ESC/POS receipt layout (pure builder over a recorded sale).
//
// The builder emits raw ESC/POS bytes, so the tests decode them back to
// printable text lines (control bytes stripped) and assert layout,
// amounts and paper-width fit — the same figures the PDF thermal layout
// prints, from the same recorded sale.
import 'dart:convert';

import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/services/escpos_receipt.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';

import 'database_test.dart' show insertTestProduct, openTestDb;

/// Printable text lines of an ESC/POS byte stream.
///
/// The stream is parsed, not just filtered: ESC/GS command bytes are
/// skipped with their parameters (ESC @, ESC a n, ESC E n, ESC d n,
/// GS h n, GS k 73 len data, GS V B 0, and the GS ( k QR commands —
/// store data / model / module size / error correction / print, each
/// `GS ( k pL pH ...` with a 2-byte length), so the alignment/bold bytes
/// (0x61 'a', 0x45 'E') and the QR payload never leak into the text.
/// The barcode command is skipped whole — only the receipt number
/// printed as text survives.
List<String> printableLines(List<int> bytes) {
  final out = StringBuffer();
  var i = 0;
  while (i < bytes.length) {
    final b = bytes[i];
    if (b == 0x1B) {
      // ESC @ (2 bytes) or ESC <cmd> <param> (3 bytes).
      i += bytes.length > i + 1 && bytes[i + 1] == 0x40 ? 2 : 3;
    } else if (b == 0x1D) {
      if (bytes.length > i + 2 && bytes[i + 1] == 0x28 && bytes[i + 2] == 0x6B) {
        // GS ( k pL pH <pL + pH*256 bytes>: QR command, skip whole.
        final len = (bytes.length > i + 4)
            ? bytes[i + 3] + bytes[i + 4] * 256
            : 0;
        i += 5 + len;
      } else if (bytes.length > i + 1 && bytes[i + 1] == 0x6B) {
        // GS k 73 <len> <data...>: barcode, skip the data too.
        final len = bytes.length > i + 3 ? bytes[i + 3] : 0;
        i += 4 + len;
      } else if (bytes.length > i + 1 && bytes[i + 1] == 0x68) {
        // GS h <n>: barcode height, 3 bytes.
        i += 3;
      } else {
        // GS V B 0 (cut) — 4 bytes.
        i += 4;
      }
    } else if (b == 0x0A) {
      out.write('\n');
      i++;
    } else if (b >= 32 && b < 127) {
      out.writeCharCode(b);
      i++;
    } else {
      i++;
    }
  }
  return out.toString().split('\n');
}

bool _hasSequence(List<int> bytes, List<int> seq) {
  outer:
  for (var i = 0; i + seq.length <= bytes.length; i++) {
    for (var j = 0; j < seq.length; j++) {
      if (bytes[i + j] != seq[j]) continue outer;
    }
    return true;
  }
  return false;
}

Future<Receipt> _recordedReceipt(AppDatabase db) async {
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
  return buildReceipt(db, sale);
}

void main() {
  late AppDatabase db;
  late Receipt receipt;

  setUp(() async {
    db = await openTestDb();
    // The seeded business row has an empty name; give it the sample name
    // so the header assertions mean something.
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(name: drift.Value('Biashara Yangu')),
    );
    receipt = await _recordedReceipt(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('80mm receipt carries the recorded sale, in order', () async {
    final bytes = buildEscPosReceipt(receipt, paperWidthMm: 80).build();
    final lines = printableLines(bytes);
    final text = lines.join('\n');
    // Header.
    expect(text, contains('BIASHARA YANGU'));
    expect(text, contains('Receipt No.'));
    expect(text, contains(receipt.receiptNo));
    // Items + totals from the recorded sale (2,800 - 5% + 18% VAT).
    expect(text, contains('Sukari 1kg'));
    expect(text, contains('Subtotal'));
    expect(text, contains('2,800'));
    expect(text, contains('Discount 5%'));
    expect(text, contains('-140'));
    expect(text, contains('VAT 18%'));
    expect(text, contains('479'));
    expect(text, contains('TOTAL'));
    expect(text, contains('TSH 3,139'));
    expect(text, contains('Cash'));
    // Order: header before items before totals before footer.
    expect(text.indexOf('Sukari 1kg'), lessThan(text.indexOf('Subtotal')));
    expect(text.indexOf('TOTAL'), lessThan(text.indexOf('ASANTE')));
    // Footer + cut.
    expect(text, contains('ASANTE - THANK YOU'));
    expect(_hasSequence(bytes, [0x1D, 0x56, 0x42, 0x00]), isTrue,
        reason: 'missing full-cut command');
  });

  test('80mm receipt never carries fiscal wording or non-ASCII', () async {
    final bytes = buildEscPosReceipt(receipt, paperWidthMm: 80).build();
    final text = utf8.decode(bytes, allowMalformed: true);
    expect(text.toLowerCase(), isNot(contains('fiscal')));
    expect(text, isNot(contains('·')));
    expect(text, isNot(contains('—')));
  });

  test('80mm receipt includes the real Code 128 barcode command', () async {
    final bytes = buildEscPosReceipt(receipt, paperWidthMm: 80).build();
    // GS k 73 (Code 128) + length + receipt number bytes.
    expect(_hasSequence(bytes, [0x1D, 0x6B, 0x49]), isTrue);
    expect(_hasSequence(bytes, receipt.receiptNo.codeUnits), isTrue);
    // The receipt number also prints as text under the barcode.
    final lines = printableLines(bytes);
    expect(lines.where((l) => l.trim() == receipt.receiptNo).length,
        greaterThanOrEqualTo(1));
  });

  test('barcode payload is the full date-prefixed receipt number', () async {
    // The recorded fixture already carries a date-prefixed number
    // (YYYYMMDD-NNNN); pin the shape, then prove the GS k payload is
    // the whole number, not a truncated serial.
    expect(receipt.receiptNo, matches(RegExp(r'^\d{8}-\d{4,}$')));
    final bytes = buildEscPosReceipt(receipt, paperWidthMm: 58).build();
    // GS k 73 (Code 128) + length byte + exactly the receipt number.
    expect(
      _hasSequence(bytes, [
        0x1D,
        0x6B,
        0x49,
        receipt.receiptNo.length,
        ...receipt.receiptNo.codeUnits,
      ]),
      isTrue,
      reason: 'GS k payload must be the full receipt number',
    );
    // The number also prints as text under the barcode.
    final lines = printableLines(bytes);
    expect(lines.where((l) => l.trim() == receipt.receiptNo).length,
        greaterThanOrEqualTo(1));
  });

  test('every 80mm line fits the 48-char paper width', () async {
    final bytes = buildEscPosReceipt(receipt, paperWidthMm: 80).build();
    for (final line in printableLines(bytes)) {
      expect(line.length, lessThanOrEqualTo(48), reason: 'line: $line');
    }
  });

  test('every 58mm line fits the 32-char paper width', () async {
    final bytes = buildEscPosReceipt(receipt, paperWidthMm: 58).build();
    for (final line in printableLines(bytes)) {
      expect(line.length, lessThanOrEqualTo(32), reason: 'line: $line');
    }
    final text = printableLines(bytes).join('\n');
    expect(text, contains('TOTAL'));
    expect(text, contains('TSH 3,139'));
    expect(text, contains('ASANTE - THANK YOU'));
  });

  test('long product names wrap instead of overflowing the paper', () async {
    final productId = await insertTestProduct(
      db,
      name: 'Mchele wa Basmati wa Kilo Tano wa Shamba la Mto wa Mbu',
      priceMinor: 100000,
      stock: 5,
    );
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
      paymentMethod: 'mpesa',
      tendered: totals.total,
    );
    final longReceipt = await buildReceipt(db, sale);
    for (final width in [58, 80]) {
      final bytes =
          buildEscPosReceipt(longReceipt, paperWidthMm: width).build();
      for (final line in printableLines(bytes)) {
        expect(line.length,
            lessThanOrEqualTo(width == 58 ? 32 : 48), reason: 'line: $line');
      }
    }
    final text =
        printableLines(buildEscPosReceipt(longReceipt, paperWidthMm: 80).build())
            .join('\n');
    expect(text, contains('M-Pesa'));
  });

  test('test print page has no sale data and ends with a cut', () async {
    final bytes = buildEscPosTestPrint().build();
    final text = printableLines(bytes).join('\n');
    expect(text, contains('BIASHARA POS'));
    expect(text, contains('Test print'));
    expect(text, isNot(contains(receipt.receiptNo)));
    expect(_hasSequence(bytes, [0x1D, 0x56, 0x42, 0x00]), isTrue);
  });

  // --- Halmashauri (STAKABADHI YA MALIPO) --------------------------------

  test('halmashauri 58mm carries the council layout, in order', () async {
    final halReceipt = await _recordedHalmashauriReceipt(db);
    final bytes =
        buildEscPosReceipt(halReceipt, paperWidthMm: 58).build();
    final lines = printableLines(bytes);
    final text = lines.join('\n');
    // The business name comes from registration — this helper records
    // the sale under 'Halmashauri ya Jiji la Mwanza' (the council in
    // the reference photo), not the generic demo name.
    expect(text, contains('HALMASHAURI YA JIJI LA MWANZA'));
    expect(text, contains('STAKABADHI YA MALIPO'));
    // Na. is the sale's own UUID reference — never the date-based
    // receipt number, which appears nowhere on this receipt. The
    // 36-char reference wraps across lines on 58mm, like the Kumb. Na.
    expect(text, contains('Na.'));
    expect(halReceipt.naRef, isNotNull);
    expect(
      text.replaceAll('\n', ''),
      contains(halReceipt.naRef!),
    );
    expect(text, isNot(contains(halReceipt.receiptNo)));
    // The 33-char Kumb. Na. wraps across lines on 58mm — the full
    // reference is present, split, never truncated. Use the receipt's
    // own kumbNo: the file-level setUp records a standard sale first,
    // so this is the second sale in the DB (suffix ...0000000001, not
    // ...0000000000) — hardcoding the suffix would bake in that
    // ordering instead of asserting the wrap.
    expect(
      text.replaceAll('\n', ''),
      contains(halReceipt.kumbNo!),
    );
    expect(text, contains('Tarehe:'));
    // Full timestamp, DD/MM/YYYY HH:MM:SS, from the saved sale date.
    expect(
      text,
      matches(RegExp(r'Tarehe: \d{2}/\d{2}/\d{4} \d{2}:\d{2}:\d{2}')),
    );
    expect(text, contains('Maelezo'));
    expect(text, contains('Kiasi (TZS)'));
    expect(text, contains('Number'));
    expect(text, contains('Kiwango'));
    expect(text, contains('Kiasi'));
    expect(text, contains('Entertainment (MAMBALI)'));
    expect(text, contains('JUMLA:'));
    expect(text, contains('50,000'));
    expect(text, contains('Mpokea Fedha:'));
    expect(text, contains('Juma Khamis'));
    expect(text, contains('Mlipaji:'));
    expect(text, contains('Amina Juma'));
    expect(text, contains('*** MWISHO WA STAKABADHI ***'));
    // Order: title before Kumb. Na. before items before JUMLA before
    // parties before footer.
    expect(text.indexOf('STAKABADHI'), lessThan(text.indexOf('Kumb. Na.')));
    expect(text.indexOf('Kumb. Na.'), lessThan(text.indexOf('JUMLA:')));
    expect(text.indexOf('JUMLA:'), lessThan(text.indexOf('Mpokea Fedha:')));
    expect(text.indexOf('Mlipaji:'),
        lessThan(text.indexOf('MWISHO WA STAKABADHI')));
    // No VAT/discount/payment rows, no standard footer.
    expect(text, isNot(contains('VAT')));
    expect(text, isNot(contains('Discount')));
    expect(text, isNot(contains('ASANTE')));
    expect(text, isNot(contains('Payment')));
  });

  test('halmashauri 80mm keeps Na. and Kumb. Na. each on one line',
      () async {
    final halReceipt = await _recordedHalmashauriReceipt(db);
    final bytes =
        buildEscPosReceipt(halReceipt, paperWidthMm: 80).build();
    final lines = printableLines(bytes);
    // 80mm is 48 columns: 'Kumb. Na. ' (10) + 33-char reference = 43
    // fits on one line; 'Na. ' (4) + 36-char UUID = 40 fits too.
    expect(lines, contains('Kumb. Na. ${halReceipt.kumbNo}'));
    expect(lines, contains('Na. ${halReceipt.naRef}'));
    // And the date-based receipt number appears nowhere.
    final text = lines.join('\n');
    expect(text, isNot(contains(halReceipt.receiptNo)));
  });

  test('halmashauri receipt has the QR command, never the barcode',
      () async {
    final halReceipt = await _recordedHalmashauriReceipt(db);
    for (final width in [58, 80]) {
      final bytes =
          buildEscPosReceipt(halReceipt, paperWidthMm: width).build();
      // GS ( k (QR) present, with the payload bytes in the stream.
      expect(_hasSequence(bytes, [0x1D, 0x28, 0x6B]), isTrue);
      expect(_hasSequence(bytes, halReceipt.qrPayload.codeUnits), isTrue);
      // GS k 73 (Code 128 barcode) absent — the QR is the only
      // machine-readable element on this template.
      expect(_hasSequence(bytes, [0x1D, 0x6B, 0x49]), isFalse);
      // The QR payload never leaks into the printable text.
      final text = printableLines(bytes).join('\n');
      expect(text, isNot(contains('KUMB:')));
    }
  });

  test('every halmashauri line fits the paper width (58mm and 80mm)',
      () async {
    final halReceipt = await _recordedHalmashauriReceipt(db);
    for (final width in [58, 80]) {
      final bytes =
          buildEscPosReceipt(halReceipt, paperWidthMm: width).build();
      final max = width == 58 ? 32 : 48;
      for (final line in printableLines(bytes)) {
        expect(line.length, lessThanOrEqualTo(max), reason: 'line: $line');
      }
    }
  });

  test('halmashauri long payer/receiver names wrap instead of overflowing',
      () async {
    final halReceipt = await _recordedHalmashauriReceipt(
      db,
      receivedBy: 'Mwanakweli Juma Khamis Mpenda wa Halmashauri ya Jiji',
      paidBy: 'Amina Juma Mwalimu wa Shule ya Msingi Mlimani',
    );
    for (final width in [58, 80]) {
      final bytes =
          buildEscPosReceipt(halReceipt, paperWidthMm: width).build();
      final max = width == 58 ? 32 : 48;
      for (final line in printableLines(bytes)) {
        expect(line.length, lessThanOrEqualTo(max), reason: 'line: $line');
      }
      final text = printableLines(bytes).join('\n');
      expect(text, contains('Mwanakweli'));
      expect(text, contains('Mlimani'));
    }
  });
}

Future<Receipt> _recordedHalmashauriReceipt(
  AppDatabase db, {
  String receivedBy = 'Juma Khamis',
  String paidBy = 'Amina Juma',
}) async {
  // The business is Halmashauri BEFORE the sale is recorded, so the
  // template freezes to Halmashauri on the sale row.
  await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
    const BusinessesCompanion(
      name: drift.Value('Halmashauri ya Jiji la Mwanza'),
      businessType: drift.Value('halmashauri'),
      taxRatePercent: drift.Value(0),
      discountEnabled: drift.Value(false),
      discountValue: drift.Value(0),
    ),
  );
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
    receivedBy: receivedBy,
    paidBy: paidBy,
  );
  return buildReceipt(db, sale);
}
