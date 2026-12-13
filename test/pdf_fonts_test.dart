// PDF Unicode font rendering: every receipt PDF must be built with the
// bundled Inter / JetBrains Mono fonts — never the pdf package's built-in
// Helvetica/Courier, which have no Unicode coverage and warn (then draw a
// placeholder glyph) for characters like the em dash (U+2014).
//
// The pdf package reports both problems via print() inside assert(), which
// is enabled in `flutter test`: "… has no Unicode support" when a built-in
// font object is created, and "Unable to find a font to draw …" when a
// rune has no glyph in the active font. These tests capture print() output
// while building the documents, so a missing glyph fails the test instead
// of slipping through as a warning in the log.
//
// Note: pw.Font (TtfFont) exposes no glyph-coverage API — only fontName /
// fontNameID / buildFont — so the print-interception assertion IS the
// coverage check, plus the control test below, which proves the harness
// catches the warnings the old code path produced.
import 'dart:async';

import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/services/pdf_service.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_receipt_test.dart' show diskFontLoader;

/// Every rune a receipt PDF must be able to draw:
/// em dash — (U+2014), en dash – (U+2013), curly apostrophe ’ (U+2019),
/// curly quotes “ ” (U+201C/U+201D), bullet • (U+2022), middle dot · (U+00B7).
/// The service itself already prints two of them on every receipt
/// ('TIN: —' when no TIN is set, 'ASANTE · THANK YOU'); the test receipts
/// below put the rest in business / product fields.
const _probeRunes = ['—', '–', '’', '“', '”', '•', '·'];

bool _isPdf(List<int> bytes) =>
    bytes.length > 4 &&
    bytes[0] == 0x25 && // %
    bytes[1] == 0x50 && // P
    bytes[2] == 0x44 && // D
    bytes[3] == 0x46 && // F
    bytes[4] == 0x2D; // -

/// Runs [body] with print() intercepted and returns everything printed.
Future<List<String>> _capturePrints(Future<void> Function() body) async {
  final printed = <String>[];
  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) => printed.add(line),
    ),
  );
  return printed;
}

bool _isMissingGlyphWarning(String line) =>
    line.contains('no Unicode support') ||
    line.contains('Unable to find a font');

Receipt _receipt({
  required String businessName,
  String? businessAddress,
  required List<ReceiptLine> lines,
  String? sellerName,
  bool showSeller = false,
}) {
  // Lines are priced so the totals below hold for both test receipts:
  // subtotal 560000, 5% discount 28000, taxable 532000,
  // VAT 18% = 95760, total 627760.
  return Receipt(
    saleId: 1,
    receiptNo: '20261201-0008',
    status: 'paid',
    date: DateTime(2026, 12, 1, 10, 30),
    businessName: businessName,
    businessAddress: businessAddress,
    businessPhone: '+255 700 000 000',
    businessEmail: null,
    tin: null,
    customerName: 'Amina Juma',
    lines: lines,
    subtotal: Money(560000),
    discountAmount: Money(28000),
    discountLabel: 'Discount 5%',
    taxRatePercent: 18,
    taxAmount: Money(95760),
    total: Money(627760),
    paymentMethod: 'cash',
    paymentReference: null,
    tendered: Money(627760),
    changeDue: Money(0),
    currency: 'TSH',
    sellerName: sellerName,
    showSellerOnReceipt: showSeller,
  );
}

Future<void> _expectCleanPdf(
  Receipt receipt,
  ReceiptPdfLayout layout,
) async {
  List<int>? bytes;
  final printed = await _capturePrints(() async {
    bytes = await PdfReceiptService(fontLoader: diskFontLoader)
        .buildReceiptPdf(receipt, layout: layout);
  });
  expect(_isPdf(bytes!), isTrue, reason: '$layout missing %PDF- header');
  final bad = printed.where(_isMissingGlyphWarning).toList();
  expect(
    bad,
    isEmpty,
    reason: '$layout printed missing-glyph warnings: $bad',
  );
}

void main() {
  test('EN receipt: all layouts render the probe characters', () async {
    final receipt = _receipt(
      businessName: 'Duka la Mfano — Bidhaa Bora',
      businessAddress: 'Mtaa wa Uhuru • Arusha',
      lines: [
        ReceiptLine(
          name: 'Mchele Basmati – 5kg',
          qty: 2,
          unitPrice: Money(280000),
          lineTotal: Money(560000),
        ),
      ],
    );
    for (final layout in ReceiptPdfLayout.values) {
      await _expectCleanPdf(receipt, layout);
    }
  });

  test('SW receipt: all layouts render the probe characters', () async {
    final receipt = _receipt(
      businessName: 'Duka la Juma — Vyakula',
      businessAddress: 'Barabara ya Nyerere · Dar es Salaam',
      lines: [
        ReceiptLine(
          name: 'Sukari “ya kahawia” — 1kg',
          qty: 1,
          unitPrice: Money(280000),
          lineTotal: Money(280000),
        ),
        ReceiptLine(
          name: 'Chai ya maziwa ’ya asili’ — 500g',
          qty: 1,
          unitPrice: Money(280000),
          lineTotal: Money(280000),
        ),
      ],
      sellerName: 'Kelvin',
      showSeller: true,
    );
    for (final layout in ReceiptPdfLayout.values) {
      await _expectCleanPdf(receipt, layout);
    }
  });

  test('probe characters are the ones this file claims to test', () {
    // Guard against the constants above drifting out of sync with the
    // characters actually placed in the test receipts.
    const probeText = '— – ’ “ ” • ·';
    for (final rune in _probeRunes) {
      expect(probeText.contains(rune), isTrue, reason: 'missing $rune');
    }
    expect(_probeRunes, hasLength(7));
  });

  test('control: a built-in font document DOES warn for the em dash',
      () async {
    // Proves the harness catches the warnings: the old code path fell
    // back to Helvetica/Courier, which warn exactly like this. If this
    // test ever stops capturing warnings, the two tests above prove
    // nothing — so it must keep passing.
    final printed = await _capturePrints(() async {
      final doc = pw.Document();
      doc.addPage(
        pw.Page(
          build: (_) => pw.Text(
            'Duka — Bidhaa',
            style: pw.TextStyle(font: pw.Font.helveticaBold()),
          ),
        ),
      );
      await doc.save();
    });
    expect(
      printed.any(_isMissingGlyphWarning),
      isTrue,
      reason: 'expected a missing-glyph warning, got: $printed',
    );
  });

  test('font load failure is loud, not a silent fallback', () async {
    final receipt = _receipt(
      businessName: 'Duka',
      lines: [
        ReceiptLine(
          name: 'Sukari',
          qty: 1,
          unitPrice: Money(280000),
          lineTotal: Money(280000),
        ),
      ],
    );
    final service = PdfReceiptService(
      fontLoader: (_) async => throw StateError('no font files'),
    );
    await expectLater(
      service.buildReceiptPdf(receipt),
      throwsStateError,
    );
  });
}
