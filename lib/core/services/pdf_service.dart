import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/receipt.dart';
import '../data/receipt_style.dart';
import '../utils/receipt_format.dart';

/// Loads a bundled font file by asset path. Defaults to the app asset
/// bundle; tests inject a loader that reads the files from disk, because
/// `rootBundle.load` needs the widget binding, which plain `test()` does
/// not initialise.
typedef PdfFontLoader = Future<ByteData> Function(String assetPath);

/// Which page the PDF is laid out for. A4 may use brand colours (navy +
/// emerald header); thermal pages are narrow and strictly monochrome.
enum ReceiptPdfLayout { a4, thermal58, thermal80 }

/// PDF-point geometry for the forward slash through JetBrains Mono's zero.
///
/// The endpoints come from the `zero` alternate's slash centreline in em,
/// relative to the digit cell origin and baseline. PDF user space is y-up,
/// so the lower-left to upper-right direction is a true `/`, not `\`.
class PdfSlashedZeroStroke {
  const PdfSlashedZeroStroke({
    required this.start,
    required this.end,
    required this.strokeWidth,
  });

  factory PdfSlashedZeroStroke.atDigit({
    required double fontSize,
    int digitIndex = 0,
  }) {
    return PdfSlashedZeroStroke(
      start: PdfPoint(
        (digitIndex * advanceEm + _startXEm) * fontSize,
        (baselineEm + _startYEm) * fontSize,
      ),
      end: PdfPoint(
        (digitIndex * advanceEm + _endXEm) * fontSize,
        (baselineEm + _endYEm) * fontSize,
      ),
      strokeWidth: _strokeWidthEm * fontSize,
    );
  }

  static const double advanceEm = 0.6;
  static const double lineHeightEm = 1.32;

  static const double baselineEm = 0.30;
  static const double _startXEm = 0.0949346;
  static const double _startYEm = 0.1167185;
  static const double _endXEm = 0.5050654;
  static const double _endYEm = 0.6132815;
  static const double _strokeWidthEm = 0.057337;

  final PdfPoint start;
  final PdfPoint end;
  final double strokeWidth;
}

/// Draws a forward slash for each zero in [zeroIndices] at [fontSize].
void paintSlashedZeroStrokes(
  PdfGraphics canvas, {
  required double fontSize,
  required Iterable<int> zeroIndices,
}) {
  for (final index in zeroIndices) {
    final stroke = PdfSlashedZeroStroke.atDigit(
      fontSize: fontSize,
      digitIndex: index,
    );
    canvas
      ..setStrokeColor(PdfColors.black)
      ..setLineWidth(stroke.strokeWidth)
      ..moveTo(stroke.start.x, stroke.start.y)
      ..lineTo(stroke.end.x, stroke.end.y)
      ..strokePath();
  }
}

/// Genuine PDF receipts, built from the recorded sale (Money minor units).
/// Never fabricates TRA/EFD data — the PDF ends with the neutral
/// "ASANTE · THANK YOU" footer and carries no fiscal wording at all.
abstract class PdfService {
  /// Builds genuine PDF bytes for [receipt] in the requested [layout].
  Future<List<int>> buildReceiptPdf(
    Receipt receipt, {
    ReceiptPdfLayout layout = ReceiptPdfLayout.a4,
  });
}

class PdfReceiptService implements PdfService {
  /// [fontLoader] overrides how the bundled font files are read (the
  /// default is the app asset bundle via `rootBundle.load`).
  PdfReceiptService({PdfFontLoader? fontLoader})
      : _fontLoader = fontLoader ?? rootBundle.load;

  final PdfFontLoader _fontLoader;

  pw.Font? _regular;
  pw.Font? _bold;
  pw.Font? _mono;
  pw.Font? _monoBold;
  bool _fontsLoaded = false;

  /// Loads Inter + JetBrains Mono from the bundled assets, once, and
  /// reuses the instances for every page. There is deliberately NO
  /// fallback to the pdf package's built-in Helvetica/Courier: they have
  /// no Unicode coverage, so any non-ASCII character (em dash, curly
  /// quotes, ·) warns and renders as a missing glyph. If a bundled font
  /// cannot be loaded, PDF generation fails loudly instead of silently
  /// producing a broken receipt.
  Future<void> _loadFonts() async {
    if (_fontsLoaded) return;
    try {
      _regular = pw.Font.ttf(
        await _fontLoader('assets/fonts/Inter-Regular.ttf'),
      );
      _bold = pw.Font.ttf(
        await _fontLoader('assets/fonts/Inter-Bold.ttf'),
      );
      _mono = pw.Font.ttf(
        await _fontLoader('assets/fonts/JetBrainsMono-Regular.ttf'),
      );
      _monoBold = pw.Font.ttf(
        await _fontLoader('assets/fonts/JetBrainsMono-Bold.ttf'),
      );
    } catch (e) {
      throw StateError('Biashara POS could not load its bundled PDF fonts: $e');
    }
    _fontsLoaded = true;
  }

  @override
  Future<List<int>> buildReceiptPdf(
    Receipt receipt, {
    ReceiptPdfLayout layout = ReceiptPdfLayout.a4,
  }) async {
    await _loadFonts();
    final doc = pw.Document();
    switch (layout) {
      case ReceiptPdfLayout.a4:
        doc.addPage(
          receipt.isHalmashauri ? _halmashauriA4Page(receipt) : _a4Page(receipt),
        );
      case ReceiptPdfLayout.thermal58:
        doc.addPage(_thermalPage(receipt, 58));
      case ReceiptPdfLayout.thermal80:
        doc.addPage(_thermalPage(receipt, 80));
    }
    return doc.save();
  }

  // -- A4 ------------------------------------------------------------------

  pw.Page _a4Page(Receipt receipt) {
    const navy = PdfColor.fromInt(0xFF172B4D);
    const emerald = PdfColor.fromInt(0xFF10B981);
    final regular = _regular!;
    final bold = _bold!;
    final mono = _mono!;
    final monoBold = _monoBold!;

    pw.Widget row(String left, String right, {bool boldRow = false}) =>
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(left, style: pw.TextStyle(font: boldRow ? bold : regular, fontSize: 11)),
            pw.Text(right, style: pw.TextStyle(font: boldRow ? monoBold : mono, fontSize: 11)),
          ],
        );

    return pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            color: navy,
            padding: const pw.EdgeInsets.all(16),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  receipt.businessName.toUpperCase(),
                  style: pw.TextStyle(font: bold, fontSize: 20, color: PdfColors.white),
                ),
                if (receipt.businessAddress != null)
                  pw.Text(receipt.businessAddress!,
                      style: pw.TextStyle(font: regular, fontSize: 10, color: PdfColors.white)),
                if (receipt.businessPhone != null)
                  pw.Text(receipt.businessPhone!,
                      style: pw.TextStyle(font: regular, fontSize: 10, color: PdfColors.white)),
                pw.Text('TIN: ${receipt.tin ?? '—'}',
                    style: pw.TextStyle(font: mono, fontSize: 10, color: PdfColors.white)),
                if (receipt.sellerLine != null)
                  pw.Text('Served by ${receipt.sellerLine}',
                      style: pw.TextStyle(font: regular, fontSize: 10, color: PdfColors.white)),
              ],
            ),
          ),
          pw.Container(height: 4, color: emerald),
          pw.SizedBox(height: 16),
          row('Receipt No.', receipt.receiptNo, boldRow: true),
          row('Date', formatReceiptDate(receipt.date)),
          row('Customer', receipt.customerName),
          if (receipt.status == 'voided')
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 8),
              child: pw.Text('VOIDED',
                  style: pw.TextStyle(font: bold, fontSize: 12, color: PdfColors.red)),
            ),
          pw.SizedBox(height: 12),
          pw.Divider(),
          pw.SizedBox(height: 4),
          for (final line in receipt.lines)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      '${line.name}\n${line.qty} x ${line.unitPrice.formatPlain()}',
                      style: pw.TextStyle(font: regular, fontSize: 11),
                    ),
                  ),
                  pw.Text(line.lineTotal.formatPlain(),
                      style: pw.TextStyle(font: mono, fontSize: 11)),
                ],
              ),
            ),
          pw.Divider(),
          pw.SizedBox(height: 4),
          row('Subtotal', receipt.subtotal.formatPlain()),
          if (receipt.discountAmount.minor > 0)
            row(receipt.discountLabel ?? 'Discount',
                '-${receipt.discountAmount.formatPlain()}'),
          row('VAT ${receipt.taxRatePercent}%', receipt.taxAmount.formatPlain()),
          pw.SizedBox(height: 4),
          row('TOTAL', receipt.total.format(), boldRow: true),
          pw.Divider(),
          pw.SizedBox(height: 4),
          row('Payment', _paymentLabel(receipt.paymentMethod)),
          if (receipt.paymentReference != null)
            row('Reference', receipt.paymentReference!),
          row('Tendered', receipt.tendered.formatPlain()),
          row('Change', receipt.changeDue.formatPlain()),
          pw.SizedBox(height: 24),
          pw.Center(
            child: pw.BarcodeWidget(
              barcode: pw.Barcode.code128(),
              data: receipt.receiptNo,
              width: 160,
              height: 48,
              // The widget defaults the data text to Courier, which has no
              // Unicode coverage; give it the bundled mono font instead.
              textStyle: pw.TextStyle(font: mono, fontSize: 9.6),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Center(
            child: pw.Text(receipt.receiptNo,
                style: pw.TextStyle(font: mono, fontSize: 10)),
          ),
          pw.SizedBox(height: 16),
          pw.Center(
            child: pw.Text('ASANTE · THANK YOU',
                style: pw.TextStyle(font: bold, fontSize: 11)),
          ),
          pw.Spacer(),
          pw.Text('Generated by Biashara POS',
              style: pw.TextStyle(font: regular, fontSize: 9, color: PdfColors.grey700)),
        ],
      ),
    );
  }

  // -- Halmashauri (STAKABADHI YA MALIPO) --------------------------------
  //
  // Follows the client's sample receipt: business name, title, Na.,
  // Kumb. Na. (wrapped — the 33-char reference never truncates), Tarehe
  // in DD/MM/YYYY HH:MM:SS, Maelezo / Kiasi (TZS), the Number | Kiwango |
  // Kiasi table (line totals reused from the recorded sale), JUMLA,
  // Mpokea Fedha, Mlipaji, the genuine QR code of the receipt reference
  // payload, and the MWISHO footer. NO Code 128 barcode, NO VAT/discount
  // rows, NO payment rows, NO verification claims near the QR.
  // Monochrome on every layout, including A4.

  /// Hard-wraps [s] into chunks of at most [maxChars] characters
  /// (splitting long words, so a 33-char reference can never overflow
  /// a narrow thermal page).
  List<String> _wrapChars(String s, int maxChars) {
    if (s.length <= maxChars) return [s];
    final lines = <String>[];
    var rest = s;
    while (rest.length > maxChars) {
      lines.add(rest.substring(0, maxChars));
      rest = rest.substring(maxChars);
    }
    if (rest.isNotEmpty) lines.add(rest);
    return lines;
  }

  /// The Halmashauri receipt body, shared by the thermal and A4 pages.
  /// [fontSize] is the mono size; [wrapChars] is how many characters fit
  /// one line at that size on the page (drives the Kumb. Na. wrap).
  List<pw.Widget> _halmashauriContent(
    Receipt receipt, {
    required double fontSize,
    required int wrapChars,
  }) {
    final receiptStyle = receipt.style;
    final mono = _mono!;
    final monoBold = _monoBold!;
    final sans = _regular!;
    final sansBold = _bold!;

    // Thermal has one physical size; the style's "size" steps scale the
    // nominal size (double height/width ≈ 1.6×).
    double sizeScale(ReceiptSize s) => switch (s) {
          ReceiptSize.normal => 1.0,
          ReceiptSize.doubleHeight => 1.6,
          ReceiptSize.doubleWidth => 1.0,
          ReceiptSize.doubleBoth => 1.6,
        };

    pw.TextStyle styleOf(SectionStyle s) => pw.TextStyle(
          font: s.font == ReceiptFont.sans
              ? (s.bold ? sansBold : sans)
              : (s.bold ? monoBold : mono),
          fontSize: fontSize * sizeScale(s.size),
        );

    pw.TextAlign alignOf(ReceiptAlign a) => switch (a) {
          ReceiptAlign.left => pw.TextAlign.left,
          ReceiptAlign.center => pw.TextAlign.center,
          ReceiptAlign.right => pw.TextAlign.right,
        };

    /// One styled section: text at the section's size/bold/align, with
    /// the slashed zero applied to numeric sections when the style asks.
    /// Uses Align so an exact-width slashed number keeps its own width.
    pw.Widget section(
      String text,
      SectionStyle s, {
      bool numeric = false,
    }) {
      final content = numeric &&
              receiptStyle.slashedZero &&
              s.font == ReceiptFont.mono &&
              text.contains('0')
          ? slashed(text, styleOf(s))
          : pw.Text(
              text,
              style: styleOf(s),
              textAlign: alignOf(s.align),
            );
      return pw.Align(
        alignment: switch (s.align) {
          ReceiptAlign.left => pw.Alignment.centerLeft,
          ReceiptAlign.center => pw.Alignment.center,
          ReceiptAlign.right => pw.Alignment.centerRight,
        },
        child: content,
      );
    }

    /// A label + long value: one line when it fits, otherwise the label on
    /// its own line and the value wrapped below it, at the section's style.
    List<pw.Widget> labelWrapped(
      String label,
      String value,
      SectionStyle s,
    ) {
      // Double-width text fits half the characters per line.
      final width = (s.size == ReceiptSize.doubleWidth ||
              s.size == ReceiptSize.doubleBoth)
          ? (wrapChars ~/ 2)
          : wrapChars;
      final full = '$label $value';
      if (full.length <= width) return [section(full, s)];
      return [
        section(label, s),
        for (final chunk in _wrapChars(value, width)) section(chunk, s),
      ];
    }

    pw.Widget tableRow(String qty, String unit, String total,
        {bool header = false}) {
      final s = receiptStyle.numbers.copyWith(
        bold: header || receiptStyle.numbers.bold,
      );
      final st = styleOf(s);
      final useSlashed =
          receiptStyle.slashedZero && receiptStyle.numbers.font == ReceiptFont.mono;

      pw.Widget cell(String text, pw.TextAlign align, {bool bold = false}) {
        final style = bold ? styleOf(s.copyWith(bold: true)) : st;
        if (!useSlashed || !text.contains('0')) {
          return pw.Text(text, style: style, textAlign: align);
        }
        return pw.Align(
          alignment: switch (align) {
            pw.TextAlign.right => pw.Alignment.centerRight,
            pw.TextAlign.center => pw.Alignment.center,
            _ => pw.Alignment.centerLeft,
          },
          // Exact-width widget keeps the glyph cells stable; the slash is
          // overlaid without inserting characters or moving the text.
          child: slashed(text, style),
        );
      }

      return pw.Row(
        children: [
          pw.Expanded(flex: 2, child: cell(qty, pw.TextAlign.left)),
          pw.Expanded(
            flex: 3,
            child: cell(unit, pw.TextAlign.right),
          ),
          pw.Expanded(
            flex: 3,
            child: cell(total, pw.TextAlign.right),
          ),
        ],
      );
    }

    String separatorText() {
      final count = receiptStyle.separator.count == 0
          ? (wrapChars > 48 ? 48 : wrapChars)
          : receiptStyle.separator.count;
      return receiptStyle.separator.char.char *
          (count > wrapChars ? wrapChars : count);
    }

    pw.Widget separator() => pw.Align(
          alignment: switch (receiptStyle.separator.align) {
            ReceiptAlign.left => pw.Alignment.centerLeft,
            ReceiptAlign.center => pw.Alignment.center,
            ReceiptAlign.right => pw.Alignment.centerRight,
          },
          child: pw.Text(
            separatorText(),
            style: styleOf(
              const SectionStyle(
                font: ReceiptFont.mono,
              ).copyWith(bold: receiptStyle.separator.bold),
            ),
          ),
        );

    pw.Widget maelezoDivider() {
      final cfg = receiptStyle.maelezoDivider;
      if (cfg.style == DividerStyle.none) return pw.SizedBox(height: 0);
      final count = cfg.count == 0
          ? (wrapChars > 48 ? 48 : wrapChars)
          : (cfg.count > wrapChars ? wrapChars : cfg.count);
      final ch = cfg.style == DividerStyle.dotted ? '.' : cfg.char.char;
      // dashed leaves every other cell blank; solid is unbroken.
      final text = cfg.style == DividerStyle.dashed
          ? List.generate(count, (i) => i.isEven ? ch : ' ').join()
          : ch * count;
      return pw.Text(
        text,
        style: pw.TextStyle(
          font: cfg.bold ? monoBold : mono,
          fontSize: fontSize,
        ),
      );
    }

    return [
      // Optional company block, OFF by default; only real fields print.
      if (receiptStyle.headerEnabled) ...[
        if ((receipt.businessAddress ?? '').trim().isNotEmpty)
          section(receipt.businessAddress!.trim(), receiptStyle.header),
        if ((receipt.businessPhone ?? '').trim().isNotEmpty)
          section(receipt.businessPhone!.trim(), receiptStyle.header),
        if ((receipt.tin ?? '').trim().isNotEmpty)
          section('TIN: ${receipt.tin!.trim()}', receiptStyle.header),
      ],
      // The business name is wrapped: a long name must never be cut off or
      // overflow the thermal page (the client's printed sample showed the
      // name clipped at the paper edge).
      for (final chunk in _wrapChars(
        receipt.businessName.toUpperCase(),
        receiptStyle.businessName.size == ReceiptSize.doubleWidth ||
                receiptStyle.businessName.size == ReceiptSize.doubleBoth
            ? (wrapChars ~/ 2)
            : wrapChars,
      ))
        section(chunk, receiptStyle.businessName),
      separator(),
      section(receiptStyle.resolvedTitle, receiptStyle.title),
      if (receiptStyle.reference.align == ReceiptAlign.center) ...[
        section('Na.', receiptStyle.reference),
        for (final chunk in _wrapChars(
          receipt.naRef ?? '',
          receiptStyle.reference.size == ReceiptSize.doubleWidth ||
                  receiptStyle.reference.size == ReceiptSize.doubleBoth
              ? (wrapChars ~/ 2)
              : wrapChars,
        ))
          section(chunk, receiptStyle.reference),
        section('Kumb. Na.', receiptStyle.reference),
        for (final chunk in _wrapChars(
          receipt.kumbNo ?? '',
          receiptStyle.reference.size == ReceiptSize.doubleWidth ||
                  receiptStyle.reference.size == ReceiptSize.doubleBoth
              ? (wrapChars ~/ 2)
              : wrapChars,
        ))
          section(chunk, receiptStyle.reference),
      ] else ...[
        ...labelWrapped('Na.', receipt.naRef ?? '', receiptStyle.reference),
        ...labelWrapped(
            'Kumb. Na.', receipt.kumbNo ?? '', receiptStyle.reference),
      ],
      section('Tarehe: ${formatReceiptDateTime(receipt.date)}',
          receiptStyle.date),
      if (receipt.status == 'voided')
        section('VOIDED', receiptStyle.voided),
      separator(),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('Maelezo', style: styleOf(receiptStyle.itemsHeader)),
          pw.Text('Kiasi (TZS)', style: styleOf(receiptStyle.itemsHeader)),
        ],
      ),
      maelezoDivider(),
      for (final item in receipt.lines) ...[
        section(item.name, receiptStyle.itemRows),
        tableRow('Number', 'Kiwango', 'Kiasi', header: true),
        tableRow('${item.qty}', item.unitPrice.formatPlain(),
            item.lineTotal.formatPlain()),
      ],
      separator(),
      if (receiptStyle.amountInWords)
        section(
          () {
            final generated = amountInWordsFor(
              receipt.total.roundToTsh().minor ~/ 100,
              receiptStyle.wordsLanguage,
            );
            final words = (receiptStyle.wordsOverride ?? '').trim().isEmpty
                ? generated
                : receiptStyle.wordsOverride!.trim();
            return receiptStyle.wordsInBrackets
                ? 'JUMLA:${receipt.total.formatPlain()} ($words)'
                : 'JUMLA:${receipt.total.formatPlain()} $words';
          }(),
          receiptStyle.total,
          numeric: true,
        )
      else
        section('JUMLA:${receipt.total.formatPlain()}', receiptStyle.total,
            numeric: true),
      separator(),
      ...labelWrapped(
          'Mpokea Fedha:', receipt.receivedBy ?? '', receiptStyle.parties),
      ...labelWrapped('Mlipaji:', receipt.paidBy ?? '', receiptStyle.parties),
      pw.SizedBox(height: 8),
      pw.Center(
        child: pw.BarcodeWidget(
          barcode: pw.Barcode.qrCode(),
          data: receipt.qrPayload,
          // 96pt ≈ 34mm. It fits 58mm paper with margins and stays well
          // above the scannable minimum. The ESC/POS printed QR uses the
          // plugin's fixed module size 4 and is unchanged until a real
          // printer/scanner test proves a smaller module is safe.
          width: 96,
          height: 96,
          // No text under the QR: the photo shows a bare QR, the payload is
          // machine-readable only, and the Kumb. Na. is already printed
          // above as text. (Without this, the widget draws the ~100-char
          // payload under the QR in default Courier.)
          drawText: false,
        ),
      ),
      pw.SizedBox(height: 8),
      section('*** MWISHO WA STAKABADHI ***', receiptStyle.footer),
    ];
  }

  /// Renders [text] with a vector slash drawn through every `0`.
  ///
  /// The `pdf` package's TextStyle has no font-feature support, so the
  /// slash is a drawn line, never an extra character: the text keeps its
  /// exact width, spacing and alignment, and only the stroke is overlaid.
  ///
  /// Geometry is computed from the *text start*, not from the container.
  /// The widget is exactly `text.length * digitWidth` wide and the caller
  /// aligns that box (left/centre/right). That is what fixes the old bug
  /// where right-aligned numbers got slashes at the cell's left edge.
  /// Mono only: a proportional font has no fixed cell width, so slashed
  /// zero is not offered for sans sections.
  pw.Widget slashed(String text, pw.TextStyle style) {
    final fontSize = style.fontSize ?? 8;
    final zeros = <int>[];
    for (var i = 0; i < text.length; i++) {
      if (text[i] == '0') zeros.add(i);
    }
    if (zeros.isEmpty) return pw.Text(text, style: style);

    final width = text.length * PdfSlashedZeroStroke.advanceEm * fontSize;
    final height = PdfSlashedZeroStroke.lineHeightEm * fontSize;
    return pw.SizedBox(
      width: width,
      height: height,
      child: pw.Stack(
        children: [
          // Text starts at the box's left edge, so index * digitWidth is
          // the true glyph origin — no alignment offset involved.
          pw.Positioned(
            left: 0,
            top: 0,
            child: pw.Text(text, style: style),
          ),
          pw.CustomPaint(
            size: PdfPoint(width, height),
            painter: (canvas, _) => paintSlashedZeroStrokes(
              canvas,
              fontSize: fontSize,
              zeroIndices: zeros,
            ),
          ),
        ],
      ),
    );
  }

  /// Halmashauri on A4: the same monochrome receipt, centred in a
  /// narrow column so it still reads like a receipt, not a document.
  pw.Page _halmashauriA4Page(Receipt receipt) {
    return pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (context) => pw.Center(
        child: pw.Container(
          width: 320,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: _halmashauriContent(
              receipt,
              fontSize: 11,
              wrapChars: 48,
            ),
          ),
        ),
      ),
    );
  }

  // -- Thermal ---------------------------------------------------------------

  /// The Halmashauri thermal font size. 8pt (not the standard 9pt):
  /// at 9pt only 39 mono characters fit an 80mm line, so the 43-char
  /// `Kumb. Na. ...` line would wrap; at 8pt exactly 43 fit, so the
  /// full reference stays on one line at 80mm. 58mm still wraps the
  /// reference over two lines, like the photo.
  static const double halmashauriThermalFontSize = 8.0;

  /// Characters per line on a thermal page at [fontSize]: JetBrains
  /// Mono advances ~0.6em per character, 1mm ≈ 2.83465pt, minus a
  /// small margin. Static so tests can pin the wrapping math (the PDF
  /// bytes cannot be text-searched — subset fonts).
  static int thermalWrapChars(int widthMm, double fontSize) =>
      ((widthMm * 2.83465 - 16) / (fontSize * 0.6)).floor();

  pw.Page _thermalPage(Receipt receipt, int widthMm) {
    if (receipt.isHalmashauri) {
      // 1mm ≈ 2.83465pt; subtract a small margin.
      final pageWidth = widthMm * 2.83465 - 16;
      const fontSize = halmashauriThermalFontSize;
      final wrapChars = thermalWrapChars(widthMm, fontSize);
      return pw.Page(
        pageFormat: PdfPageFormat(pageWidth, double.infinity),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: _halmashauriContent(
            receipt,
            fontSize: fontSize,
            wrapChars: wrapChars,
          ),
        ),
      );
    }
    final mono = _mono!;
    final monoBold = _monoBold!;
    // 1mm ≈ 2.83465pt; subtract a small margin.
    final pageWidth = widthMm * 2.83465 - 16;
    const fontSize = 9.0;

    pw.Widget line(String left, String right, {bool boldLine = false}) =>
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(left,
                style: pw.TextStyle(font: boldLine ? monoBold : mono, fontSize: fontSize)),
            pw.Text(right,
                style: pw.TextStyle(font: boldLine ? monoBold : mono, fontSize: fontSize)),
          ],
        );
    pw.Widget centered(String text, {bool boldText = false}) => pw.Center(
          child: pw.Text(text,
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                  font: boldText ? monoBold : mono, fontSize: fontSize)),
        );

    return pw.Page(
      pageFormat: PdfPageFormat(pageWidth, double.infinity),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          centered(receipt.businessName.toUpperCase(), boldText: true),
          if (receipt.businessAddress != null) centered(receipt.businessAddress!),
          if (receipt.businessPhone != null) centered(receipt.businessPhone!),
          centered('TIN: ${receipt.tin ?? '—'}'),
          if (receipt.sellerLine != null) centered('Served by ${receipt.sellerLine}'),
          centered('-' * 32),
          line('Receipt No.', receipt.receiptNo),
          line('Date', formatReceiptDate(receipt.date)),
          line('Customer', receipt.customerName),
          if (receipt.status == 'voided')
            centered('VOIDED', boldText: true),
          centered('-' * 32),
          for (final lineItem in receipt.lines) ...[
            pw.Text(lineItem.name,
                style: pw.TextStyle(font: mono, fontSize: fontSize)),
            line('${lineItem.qty} x ${lineItem.unitPrice.formatPlain()}',
                lineItem.lineTotal.formatPlain()),
          ],
          centered('-' * 32),
          line('Subtotal', receipt.subtotal.formatPlain()),
          if (receipt.discountAmount.minor > 0)
            line(receipt.discountLabel ?? 'Discount',
                '-${receipt.discountAmount.formatPlain()}'),
          line('VAT ${receipt.taxRatePercent}%', receipt.taxAmount.formatPlain()),
          line('TOTAL', receipt.total.format(), boldLine: true),
          centered('-' * 32),
          line('Payment', _paymentLabel(receipt.paymentMethod)),
          if (receipt.paymentReference != null)
            line('Reference', receipt.paymentReference!),
          line('Tendered', receipt.tendered.formatPlain()),
          line('Change', receipt.changeDue.formatPlain()),
          centered('-' * 32),
          pw.SizedBox(height: 8),
          pw.Center(
            child: pw.BarcodeWidget(
              barcode: pw.Barcode.code128(),
              data: receipt.receiptNo,
              width: pageWidth - 24,
              height: 40,
              // The widget defaults the data text to Courier, which has no
              // Unicode coverage; give it the bundled mono font instead.
              textStyle: pw.TextStyle(font: mono, fontSize: 8),
            ),
          ),
          centered(receipt.receiptNo),
          pw.SizedBox(height: 8),
          centered('ASANTE · THANK YOU', boldText: true),
        ],
      ),
    );
  }

  String _paymentLabel(String method) {
    return switch (method) {
      'cash' => 'Cash',
      'mpesa' => 'M-Pesa',
      'tigopesa' => 'Tigo Pesa',
      'card' => 'Card',
      'credit' => 'Credit',
      _ => method,
    };
  }
}
