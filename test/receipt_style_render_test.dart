// Phase 3 renderer tests: the style model actually changes what is
// rendered, and the DEFAULT style still renders the shipped layout.
//
// The thermal path is asserted through the text lines it emits (the bytes
// are not text-searchable, but the lines are); the PDF path is asserted by
// generating real bytes with the default and a custom style.
import 'package:biashara_pos/core/data/halmashauri.dart';
import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/data/receipt_style.dart';
import 'package:biashara_pos/core/services/escpos_receipt.dart';
import 'package:biashara_pos/core/services/pdf_service.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Receipt _receipt({ReceiptStyle? style, String status = 'paid'}) => Receipt(
      saleId: 1,
      receiptNo: '20261205-0007',
      status: status,
      date: DateTime(2026, 12, 6, 22, 35, 14),
      businessName: 'Halmashauri ya Juma',
      businessAddress: null,
      businessPhone: null,
      businessEmail: null,
      tin: null,
      customerName: 'Walk-in',
      lines: const [
        ReceiptLine(
          name: 'Mahindi',
          qty: 1,
          unitPrice: Money(200000),
          lineTotal: Money(200000),
        ),
      ],
      subtotal: const Money(200000),
      discountAmount: const Money(0),
      discountLabel: null,
      taxRatePercent: 0,
      taxAmount: const Money(0),
      total: const Money(200000),
      paymentMethod: 'cash',
      paymentReference: null,
      tendered: const Money(200000),
      changeDue: const Money(0),
      currency: 'TSH',
      kumbNo: 'MC1353562023000262024250000000001',
      naRef: '72C87034-2F1F-40E5-A9B8-6E0FCF4816D3',
      receivedBy: 'Juma Khamis',
      paidBy: 'Amina Juma',
      template: ReceiptTemplate.halmashauri,
      style: style ?? ReceiptStyle.halmashauriDefault(),
    );

/// The printable ASCII lines of a built thermal receipt, in order.
///
/// Command bytes are skipped: `ESC @`, `ESC a n`, `ESC E n`, `ESC d n`,
/// `GS ! n`, `GS h n` and `GS V ...`. Without this the alignment/size
/// parameters leak into the line as '@', 'a', 'E' prefixes.
List<String> _thermalLines(Receipt receipt, {int width = 80}) {
  final bytes = buildEscPosReceipt(receipt, paperWidthMm: width).build();
  final lines = <String>[];
  final buf = <int>[];
  var i = 0;
  while (i < bytes.length) {
    final b = bytes[i];
    if (b == 0x1B && i + 1 < bytes.length) {
      final c = bytes[i + 1];
      if (c == 0x40) {
        i += 2;
        continue;
      }
      if (c == 0x61 || c == 0x45 || c == 0x64) {
        i += 3;
        continue;
      }
    }
    if (b == 0x1D && i + 1 < bytes.length) {
      final c = bytes[i + 1];
      if (c == 0x21 || c == 0x68) {
        i += 3;
        continue;
      }
      if (c == 0x56) {
        i += 5;
        continue;
      }
    }
    if (b == 0x0A) {
      lines.add(String.fromCharCodes(buf));
      buf.clear();
      i++;
      continue;
    }
    if (b >= 32 && b < 127) buf.add(b);
    i++;
  }
  if (buf.isNotEmpty) lines.add(String.fromCharCodes(buf));
  return lines;
}

void main() {
  group('thermal', () {
    test('default style keeps the shipped separator width', () {
      final lines = _thermalLines(_receipt());
      // 48 characters on 80mm paper.
      expect(lines.any((l) => l == '*' * 48), isTrue);
      expect(lines.first, 'HALMASHAURI YA JUMA');
      expect(lines, contains('STAKABADHI YA MALIPO'));
      expect(
        lines.any((l) => l.contains('*** MWISHO WA STAKABADHI ***')),
        isTrue,
      );
    });

    test('58mm uses 32-character separators', () {
      final lines = _thermalLines(_receipt(), width: 58);
      expect(lines.any((l) => l == '*' * 32), isTrue);
      expect(lines.any((l) => l == '*' * 48), isFalse);
    });

    test('a custom star count and character are honoured', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        separator: const SeparatorStyle(count: 38),
      );
      final lines = _thermalLines(_receipt(style: style));
      expect(lines.any((l) => l == '*' * 38), isTrue);
      expect(lines.any((l) => l == '*' * 48), isFalse);

      final dashes = ReceiptStyle.halmashauriDefault().copyWith(
        separator: const SeparatorStyle(
          count: 41,
          char: SeparatorChar.equals,
        ),
      );
      final dashLines = _thermalLines(_receipt(style: dashes));
      expect(dashLines.any((l) => l == '=' * 41), isTrue);
    });

    test('the centered reference block puts the label on its own line', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        reference: const SectionStyle(align: ReceiptAlign.center),
      );
      final lines = _thermalLines(_receipt(style: style));
      final naIndex = lines.indexOf('Na.');
      expect(naIndex, isNot(-1));
      // The label is alone on its line; the UUID follows.
      expect(lines[naIndex + 1], startsWith('72C87034'));
      final kumbIndex = lines.indexOf('Kumb. Na.');
      expect(kumbIndex, isNot(-1));
      expect(lines[kumbIndex + 1], startsWith('MC1353562'));
    });

    test('the left-aligned reference keeps label and value on one line',
        () {
      final lines = _thermalLines(_receipt());
      expect(
        lines.any((l) => l.startsWith('Na. 72C87034')),
        isTrue,
      );
    });

    test('the Maelezo divider can be turned on', () {
      final plain = _thermalLines(_receipt());
      expect(plain.any((l) => l.startsWith('----------------')), isFalse);

      final solid = ReceiptStyle.halmashauriDefault().copyWith(
        maelezoDivider: const DividerStyleConfig(
          style: DividerStyle.solid,
          count: 40,
        ),
      );
      final solidLines = _thermalLines(_receipt(style: solid));
      expect(solidLines.any((l) => l == '-' * 40), isTrue);

      // Dashed must look different from solid: alternating glyph/space.
      final dashed = ReceiptStyle.halmashauriDefault().copyWith(
        maelezoDivider: const DividerStyleConfig(
          style: DividerStyle.dashed,
          count: 40,
        ),
      );
      final dashedLines = _thermalLines(_receipt(style: dashed));
      expect(dashedLines.any((l) => l.contains('- - - -')), isTrue);
      expect(dashedLines.any((l) => l == '-' * 40), isFalse);
    });

    test('amount in words appears on the JUMLA line', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        amountInWords: true,
      );
      final lines = _thermalLines(_receipt(style: style));
      expect(
        lines.any(
          (l) => l.contains('JUMLA:2,000 (TWO THOUSAND)'),
        ),
        isTrue,
      );
    });

    test('default style emits no GS ! size bytes', () {
      final bytes =
          buildEscPosReceipt(_receipt(), paperWidthMm: 80).build();
      // GS ! = 0x1D 0x21. A default receipt must not carry it, so its
      // byte stream is identical to the pre-style build.
      for (var i = 0; i < bytes.length - 2; i++) {
        final isGsBang = bytes[i] == 0x1D &&
            bytes[i + 1] == 0x21 &&
            (bytes[i + 2] == 0x00 ||
                bytes[i + 2] == 0x01 ||
                bytes[i + 2] == 0x10 ||
                bytes[i + 2] == 0x11);
        expect(isGsBang, isFalse,
            reason: 'unexpected GS ! at byte $i');
      }
    });

    test('a sized title emits GS ! double-height and resets after', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        title: const SectionStyle(
          size: ReceiptSize.doubleHeight,
          bold: true,
          align: ReceiptAlign.center,
        ),
      );
      final bytes =
          buildEscPosReceipt(_receipt(style: style), paperWidthMm: 80)
              .build();
      final seq = <String>[];
      for (var i = 0; i < bytes.length - 2; i++) {
        if (bytes[i] == 0x1D && bytes[i + 1] == 0x21) {
          seq.add(bytes[i + 2].toRadixString(16));
        }
      }
      // Double-height on, then normal off, exactly once around the title.
      expect(seq, containsAllInOrder(['1', '0']));
    });

    test('a double-width section wraps at half the line', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        itemRows: const SectionStyle(size: ReceiptSize.doubleWidth),
        businessName: const SectionStyle(
          size: ReceiptSize.doubleWidth,
          bold: true,
          align: ReceiptAlign.center,
        ),
      );
      final lines = _thermalLines(_receipt(style: style));
      // The long Kumb. Na. still appears in full across the lines.
      final joined = lines.join();
      expect(
        joined.replaceAll(' ', ''),
        contains('MC1353562023000262024250000000001'),
      );
    });

    test('a voided receipt prints VOIDED under its style', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        voided: const SectionStyle(
          bold: false,
          align: ReceiptAlign.left,
        ),
      );
      final lines = _thermalLines(_receipt(style: style, status: 'voided'));
      expect(lines, contains('VOIDED'));
    });
  });

  group('PDF', () {
    late PdfReceiptService service;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      // The PDF service loads the bundled fonts through rootBundle; the
      // test binding provides them.
      service = PdfReceiptService(
        fontLoader: (path) async {
          final data = await rootBundle.load(path);
          return data;
        },
      );
    });

    test('default style still produces a genuine PDF in every layout',
        () async {
      for (final layout in ReceiptPdfLayout.values) {
        final bytes = await service.buildReceiptPdf(
          _receipt(),
          layout: layout,
        );
        expect(bytes.length, greaterThan(1000));
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      }
    });

    test('a fully custom style also produces a valid PDF', () async {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        businessName: const SectionStyle(
          font: ReceiptFont.sans,
          size: ReceiptSize.doubleBoth,
          bold: true,
          align: ReceiptAlign.center,
        ),
        title: const SectionStyle(
          size: ReceiptSize.doubleHeight,
          bold: true,
          align: ReceiptAlign.center,
        ),
        reference: const SectionStyle(align: ReceiptAlign.center),
        separator: const SeparatorStyle(
          char: SeparatorChar.equals,
          count: 38,
          bold: true,
        ),
        maelezoDivider: const DividerStyleConfig(
          style: DividerStyle.dashed,
          count: 41,
        ),
        numbers: const SectionStyle(bold: true),
        total: const SectionStyle(
          size: ReceiptSize.doubleHeight,
          bold: true,
          align: ReceiptAlign.left,
        ),
        slashedZero: true,
        amountInWords: true,
      );
      for (final layout in ReceiptPdfLayout.values) {
        final bytes = await service.buildReceiptPdf(
          _receipt(style: style),
          layout: layout,
        );
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      }
    });

    test('slashed zero changes the rendered PDF bytes', () async {
      final plain = await service.buildReceiptPdf(
        _receipt(style: ReceiptStyle.halmashauriDefault()),
        layout: ReceiptPdfLayout.thermal80,
      );
      final slashed = await service.buildReceiptPdf(
        _receipt(
          style: ReceiptStyle.halmashauriDefault()
              .copyWith(slashedZero: true),
        ),
        layout: ReceiptPdfLayout.thermal80,
      );
      expect(slashed, isNot(equals(plain)));
    });
  });
}
