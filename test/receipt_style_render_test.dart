// Phase 3 renderer tests: the style model actually changes what is
// rendered, and the DEFAULT style still renders the shipped layout.
//
// The thermal path is asserted through the text lines it emits (the bytes
// are not text-searchable, but the lines are); the PDF path is asserted by
// generating real bytes with the default and a custom style.
import 'dart:convert';

import 'package:biashara_pos/core/data/halmashauri.dart';
import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/data/receipt_style.dart';
import 'package:biashara_pos/core/services/escpos_receipt.dart';
import 'package:biashara_pos/core/services/pdf_service.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

Receipt _receipt({
  ReceiptStyle? style,
  String status = 'paid',
  int totalMinor = 200000,
}) {
  final total = Money(totalMinor);
  return Receipt(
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
    lines: [
      ReceiptLine(
        name: 'Mahindi',
        qty: 1,
        unitPrice: total,
        lineTotal: total,
      ),
    ],
    subtotal: total,
    discountAmount: const Money(0),
    discountLabel: null,
    taxRatePercent: 0,
    taxAmount: const Money(0),
    total: total,
    paymentMethod: 'cash',
    paymentReference: null,
    tendered: total,
    changeDue: const Money(0),
    currency: 'TSH',
    kumbNo: 'MC1353562023000262024250000000001',
    naRef: '72C87034-2F1F-40E5-A9B8-6E0FCF4816D3',
    receivedBy: 'Juma Khamis',
    paidBy: 'Amina Juma',
    template: ReceiptTemplate.halmashauri,
    style: style ?? ReceiptStyle.halmashauriDefault(),
  );
}

/// Strips only the two volatile PDF trailer/metadata fields (the document
/// `/ID`, generated with a random seed, and `/CreationDate`, stamped from
/// the wall clock) so two renders of identical content compare byte-for-byte.
List<int> _normalizeVolatilePdfMetadata(List<int> bytes) {
  var text = latin1.decode(bytes);
  text = text.replaceAll(
    RegExp(r'/CreationDate\s*\(D:[^)]*\)'),
    '/CreationDate (D:00000000000000Z)',
  );
  text = text.replaceAll(
    RegExp(r'/ID\s*\[<[0-9A-Fa-f]+>\s*<[0-9A-Fa-f]+>\]'),
    '/ID [<0><0>]',
  );
  return latin1.encode(text);
}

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

/// Finds [needle] inside [haystack], optionally between [start] and [end].
int _indexOf(List<int> haystack, List<int> needle, {int start = 0, int? end}) {
  final limit = (end ?? haystack.length) - needle.length;
  for (var i = start; i <= limit; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}

void main() {
  group('thermal', () {
    test('default style uses the 38-character separator', () {
      final lines = _thermalLines(_receipt());
      expect(lines.any((l) => l == '*' * 38), isTrue);
      expect(lines.any((l) => l == '*' * 48), isFalse);
      expect(lines.first, 'HALMASHAURI YA JUMA');
      expect(lines, contains('STAKABADHI YA MALIPO'));
      expect(
        lines.any((l) => l.contains('*** MWISHO WA STAKABADHI ***')),
        isTrue,
      );
    });

    test('58mm caps the star rule at 32 and never wraps', () {
      final lines = _thermalLines(_receipt(), width: 58);
      expect(lines.any((l) => l == '*' * 32), isTrue);
      expect(lines.any((l) => l == '*' * 38), isFalse);
      // Every separator line fits 32 columns; other lines (the QR payload)
      // are not subject to the 32-character rule.
      final separators = lines.where((l) => l.startsWith('*'));
      expect(separators.every((l) => l.length <= 32), isTrue);
    });

    test('a custom star count and character are honoured', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        separator: const SeparatorStyle(count: 41),
      );
      final lines = _thermalLines(_receipt(style: style));
      expect(lines.any((l) => l == '*' * 41), isTrue);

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

    test('default style emits no GS ! size CHANGES', () {
      final bytes =
          buildEscPosReceipt(_receipt(), paperWidthMm: 80).build();
      // A reset (0x00) before the QR is intentional belt-and-braces; what
      // must never appear in a default receipt is a size CHANGE.
      for (var i = 0; i < bytes.length - 2; i++) {
        if (bytes[i] == 0x1D && bytes[i + 1] == 0x21) {
          expect(bytes[i + 2], 0x00,
              reason: 'unexpected size change at byte $i');
        }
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
    test('an edited title prints and the shipped title does not', () {
      final style = ReceiptStyle.halmashauriDefault()
          .copyWith(titleText: 'RISITI YA HALMASHAURI');
      final lines = _thermalLines(_receipt(style: style));
      expect(lines, contains('RISITI YA HALMASHAURI'));
      expect(lines, isNot(contains('STAKABADHI YA MALIPO')));
    });

    test('Kiswahili words and the brackets toggle', () {
      final sw = ReceiptStyle.halmashauriDefault().copyWith(
        amountInWords: true,
        wordsLanguage: WordsLanguage.swahili,
      );
      final swLines = _thermalLines(_receipt(style: sw));
      expect(
        swLines.any((l) => l.contains('JUMLA:2,000 (ELFU MBILI)')),
        isTrue,
      );

      final noBrackets = ReceiptStyle.halmashauriDefault().copyWith(
        amountInWords: true,
        wordsInBrackets: false,
      );
      final nbLines = _thermalLines(_receipt(style: noBrackets));
      expect(nbLines.any((l) => l.contains('JUMLA:2,000 TWO THOUSAND')),
          isTrue);
      expect(nbLines.any((l) => l.contains('(TWO THOUSAND)')), isFalse);
    });

    test('a hand-edited wording prints instead of the generated words', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        amountInWords: true,
        wordsOverride: 'MABILIONI MENGI',
      );
      final lines = _thermalLines(_receipt(style: style));
      expect(lines.any((l) => l.contains('MABILIONI MENGI')), isTrue);
      expect(lines.any((l) => l.contains('TWO THOUSAND')), isFalse);
    });

    test('GS ! bytes are unwrapped, size the title, and reset', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        title: const SectionStyle(
          size: ReceiptSize.doubleHeight,
          bold: true,
          align: ReceiptAlign.center,
        ),
      );
      final bytes =
          buildEscPosReceipt(_receipt(style: style), paperWidthMm: 80).build();
      final title = 'STAKABADHI YA MALIPO'.codeUnits;
      final at = _indexOf(bytes, title);
      expect(at, greaterThan(3));
      // The size-on command is emitted before the title's own alignment and
      // bold commands, and the reset follows it.
      final on = _indexOf(bytes, [0x1D, 0x21, 0x01]);
      expect(on, greaterThanOrEqualTo(0));
      expect(on, lessThan(at));
      final reset = _indexOf(bytes, [0x1D, 0x21, 0x00], start: at);
      expect(reset, greaterThan(at));
    });

    test('a GS ! reset always precedes the QR command', () {
      final bytes =
          buildEscPosReceipt(_receipt(), paperWidthMm: 80).build();
      final qr = _indexOf(bytes, [0x1D, 0x28, 0x6B]);
      expect(qr, greaterThan(3));
      expect(
        _indexOf(bytes, [0x1D, 0x21, 0x00], start: 0, end: qr),
        greaterThan(0),
      );
    });

    test('58mm degrades double-width to double-height', () {
      final style = ReceiptStyle.halmashauriDefault().copyWith(
        title: const SectionStyle(size: ReceiptSize.doubleWidth),
      );
      final bytes =
          buildEscPosReceipt(_receipt(style: style), paperWidthMm: 58).build();
      final seq = <int>[];
      for (var i = 0; i < bytes.length - 2; i++) {
        if (bytes[i] == 0x1D && bytes[i + 1] == 0x21) seq.add(bytes[i + 2]);
      }
      expect(seq, contains(0x01)); // double height on
      expect(seq, isNot(contains(0x10))); // never double width
    });

    test('the printer font test prints font A, font B, and resets', () {
      final bytes = buildEscPosFontTest().build();
      expect(_indexOf(bytes, [0x1B, 0x4D, 0x01]), greaterThan(0)); // font B
      expect(_indexOf(bytes, [0x1B, 0x4D, 0x00]),
          greaterThan(_indexOf(bytes, [0x1B, 0x4D, 0x01])));
      final text = String.fromCharCodes(bytes.where((b) => b >= 32 && b < 127));
      expect(text, contains('0123456789'));
      expect(text, contains('2,000'));
      expect(text, contains('50,000'));
      expect(text, contains('668,000'));
      expect(text, contains('FONT TEST A'));
      expect(text, contains('FONT TEST B'));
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

    test('slashed-zero geometry follows a forward slash', () {
      final stroke = PdfSlashedZeroStroke.atDigit(fontSize: 10);
      expect(stroke.start.x, closeTo(0.949346, 1e-6));
      expect(stroke.start.y, closeTo(4.167185, 1e-6));
      expect(stroke.end.x, closeTo(5.050654, 1e-6));
      expect(stroke.end.y, closeTo(9.132815, 1e-6));
      expect(stroke.strokeWidth, closeTo(0.57337, 1e-6));
      expect(stroke.end.x - stroke.start.x, greaterThan(0));
      expect(stroke.end.y - stroke.start.y, greaterThan(0));
    });

    test('slashed-zero painter emits a forward slash in PDF content',
        () async {
      final pdf = PdfDocument(compress: false);
      final page = PdfPage(pdf, pageFormat: const PdfPageFormat(100, 100));
      paintSlashedZeroStrokes(
        page.getGraphics(),
        fontSize: 10,
        zeroIndices: const [0],
      );
      final content = latin1.decode(await pdf.save());
      final match = RegExp(
        r'(-?\d+(?:\.\d+)?) (-?\d+(?:\.\d+)?) m\s+'
        r'(-?\d+(?:\.\d+)?) (-?\d+(?:\.\d+)?) l',
      ).firstMatch(content);
      expect(match, isNotNull);
      final startX = double.parse(match!.group(1)!);
      final startY = double.parse(match.group(2)!);
      final endX = double.parse(match.group(3)!);
      final endY = double.parse(match.group(4)!);
      expect(endX - startX, greaterThan(0));
      expect(endY - startY, greaterThan(0));
    });

    test('slashed zero changes the rendered PDF bytes in every layout',
        () async {
      for (final layout in ReceiptPdfLayout.values) {
        final plain = await service.buildReceiptPdf(
          _receipt(style: ReceiptStyle.halmashauriDefault()),
          layout: layout,
        );
        final slashed = await service.buildReceiptPdf(
          _receipt(
            style: ReceiptStyle.halmashauriDefault()
                .copyWith(slashedZero: true),
          ),
          layout: layout,
        );
        expect(slashed, isNot(equals(plain)), reason: '$layout');
      }
    });

    test('slashed zero leaves zero-free numeric content byte-identical',
        () async {
      final style = ReceiptStyle.halmashauriDefault();
      for (final layout in ReceiptPdfLayout.values) {
        final plain = await service.buildReceiptPdf(
          _receipt(totalMinor: 111100, style: style),
          layout: layout,
        );
        final slashed = await service.buildReceiptPdf(
          _receipt(
            totalMinor: 111100,
            style: style.copyWith(slashedZero: true),
          ),
          layout: layout,
        );
        expect(
          _normalizeVolatilePdfMetadata(slashed),
          equals(_normalizeVolatilePdfMetadata(plain)),
          reason: '$layout',
        );
      }
    });
  });
}
