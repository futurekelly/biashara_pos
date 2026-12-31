import 'package:pos_universal_printer/pos_universal_printer.dart';

import '../data/receipt.dart';
import '../data/receipt_style.dart';
import '../utils/receipt_format.dart';

/// ESC/POS receipt layout for the Bluetooth thermal printer (Day 3).
///
/// Pure layout over [Receipt] — the same recorded sale the PDF thermal
/// layout prints (business name, receipt number, items, subtotal,
/// discount, VAT, total, payment method, thank-you footer), plus the real
/// Code 128 barcode of the receipt number, which the package draws
/// natively (`EscPosBuilder.barcode`, GS k 73, Code Set B).
///
/// The printer renders its own font, so layout (not font) is what matters
/// here. Thermal printers speak ASCII, not UTF-8: the PDF's "·" and "—"
/// would print as garbage, so every line is sanitised to printable ASCII
/// before it reaches the builder ([_ascii]).
///
/// Column widths are the standard thermal ones: 32 chars on 58mm paper,
/// 48 chars on 80mm paper.
///
/// Never adds fiscal data: no verification code, no fiscal QR, no claim
/// of fiscal validity. The footer is the neutral "ASANTE - THANK YOU".
int thermalLineWidth(int paperWidthMm) => paperWidthMm <= 58 ? 32 : 48;

/// Field-level tap target carried by a [ThermalLine] in the live preview.
/// Lines without a target keep the section-level tap behaviour.
enum ThermalTapTarget {
  kumb,
  receiver,
  payer,
  itemName,
  itemValues,
  itemQty,
  itemRate,
  itemAmount,
}

/// Builds the ESC/POS command sequence for [receipt].
/// The returned builder is ready to print (`build()` gives the bytes).
///
/// The standard template prints the recorded sale (business name, receipt
/// number, items, subtotal, discount, VAT, total, payment, thank-you
/// footer) plus the real Code 128 barcode of the receipt number.
///
/// The Halmashauri template prints the STAKABADHI YA MALIPO layout from
/// the client's sample receipt: business name, title, Na., Kumb. Na.
/// (wrapped — the 33-char reference never truncates), Tarehe in
/// `DD/MM/YYYY HH:MM:SS`, Maelezo / Kiasi (TZS), the Number | Kiwango |
/// Kiasi table, JUMLA, Mpokea Fedha, Mlipaji, the genuine QR code of
/// [Receipt.qrPayload] (model 2 / ECC M / module 4 dots, fixed by the
/// builder), and the `*** MWISHO WA STAKABADHI ***` footer. It has NO
/// Code 128 barcode, NO VAT/discount rows and NO payment rows.
EscPosBuilder buildEscPosReceipt(
  Receipt receipt, {
  int paperWidthMm = 80,
}) {
  if (receipt.isHalmashauri) {
    return _buildHalmashauriEscPosReceipt(receipt, paperWidthMm: paperWidthMm);
  }
  final width = thermalLineWidth(paperWidthMm);
  final b = EscPosBuilder()..init();

  String center(String s) => _ascii(s);
  String rule() => '-' * width;

  String pair(String left, String right) {
    final l = _ascii(left);
    final r = _ascii(right);
    final space = width - l.length - r.length;
    if (space < 1) return '$l $r';
    return '$l${' ' * space}$r';
  }

  // Header — centred, business name bold.
  b.text(center(receipt.businessName.toUpperCase()),
      align: PosAlign.center, bold: true);
  if (receipt.businessAddress != null) {
    b.text(center(receipt.businessAddress!), align: PosAlign.center);
  }
  if (receipt.businessPhone != null) {
    b.text(center(receipt.businessPhone!), align: PosAlign.center);
  }
  if (receipt.businessEmail != null) {
    b.text(center(receipt.businessEmail!), align: PosAlign.center);
  }
  b.text(center('TIN: ${receipt.tin ?? '-'}'), align: PosAlign.center);
  if (receipt.sellerLine != null) {
    b.text(center('Served by ${receipt.sellerLine}'),
        align: PosAlign.center);
  }
  b.text(rule(), align: PosAlign.center);
  b.text(pair('Receipt No.', receipt.receiptNo));
  b.text(pair('Date', formatReceiptDate(receipt.date)));
  b.text(pair('Customer', receipt.customerName));
  if (receipt.status == 'voided') {
    b.text(center('VOIDED'), align: PosAlign.center, bold: true);
  }
  b.text(rule(), align: PosAlign.center);

  // Items: name on its own line (wrapped), then "qty x price" / total.
  for (final line in receipt.lines) {
    for (final chunk in _wrap(line.name, width)) {
      b.text(chunk);
    }
    b.text(pair('${line.qty} x ${line.unitPrice.formatPlain()}',
        line.lineTotal.formatPlain()));
  }
  b.text(rule(), align: PosAlign.center);

  // Totals — discount first (before VAT, same as the PDF), TOTAL bold.
  b.text(pair('Subtotal', receipt.subtotal.formatPlain()));
  if (receipt.discountAmount.minor > 0) {
    b.text(pair(receipt.discountLabel ?? 'Discount',
        '-${receipt.discountAmount.formatPlain()}'));
  }
  b.text(pair('VAT ${receipt.taxRatePercent}%',
      receipt.taxAmount.formatPlain()));
  b.text(pair('TOTAL', receipt.total.format()), bold: true);
  b.text(rule(), align: PosAlign.center);
  b.text(pair('Payment', _paymentLabel(receipt.paymentMethod)));
  if (receipt.paymentReference != null) {
    b.text(pair('Reference', receipt.paymentReference!));
  }
  b.text(pair('Tendered', receipt.tendered.formatPlain()));
  b.text(pair('Change', receipt.changeDue.formatPlain()));
  b.text(rule(), align: PosAlign.center);

  // Real Code 128 barcode of the receipt number (same value as the
  // on-screen and PDF barcodes — it identifies this transaction).
  // The builder's barcode() emits raw GS k commands, so set the
  // alignment first; the receipt number prints underneath as text.
  b.setAlign(PosAlign.center);
  b.barcode(receipt.receiptNo);
  b.text(center(receipt.receiptNo), align: PosAlign.center);

  b.text(center('ASANTE - THANK YOU'), align: PosAlign.center, bold: true);
  b.feed(2);
  b.cut();
  return b;
}

/// One printed line of the Halmashauri thermal layout, tagged with the
/// editor section it belongs to.
///
/// [buildHalmashauriThermalLines] is the single source of truth for the
/// thermal text layout: the ESC/POS bytes ([buildEscPosReceipt]) and the
/// on-screen thermal-grid preview both consume this list, so the preview
/// shows exactly the lines the printer receives.
class ThermalLine {
  /// Printable ASCII text of one printed line. Empty when [isQr].
  final String text;

  /// The style section this line belongs to (tap-to-edit tag).
  final ReceiptStyleSection section;

  /// Printer alignment for this line.
  final ReceiptAlign align;

  /// Bold text command (ESC E) for this line.
  final bool bold;

  /// Requested character size. `normal` emits no `GS !` bytes; 58 mm
  /// degrades double-width to double-height in the writer.
  final ReceiptSize size;

  /// True for the QR code pseudo-line (the writer emits the QR command;
  /// the preview draws a greyed QR placeholder).
  final bool isQr;

  /// Optional field-level tap target (verify-sheet preview). Null keeps
  /// the existing section-only behaviour for the style editor.
  final ThermalTapTarget? tapTarget;

  /// Index into [Receipt.lines] for per-item targets.
  final int? itemIndex;

  const ThermalLine({
    required this.text,
    required this.section,
    required this.align,
    required this.bold,
    required this.size,
    this.isQr = false,
    this.tapTarget,
    this.itemIndex,
  });
}

/// Double-width halves the printable columns, so it is only allowed at
/// 80 mm; on 58 mm it is degraded to double-height instead of wrapping a
/// 33-character Kumb. Na. over four lines.
ReceiptSize _effectiveThermalSize(ReceiptSize s, int paperWidthMm) {
  if (paperWidthMm <= 58 &&
      (s == ReceiptSize.doubleWidth || s == ReceiptSize.doubleBoth)) {
    return ReceiptSize.doubleHeight;
  }
  return s;
}

/// Builds the Halmashauri thermal layout as printable ASCII lines tagged
/// with their [ReceiptStyleSection], at the paper's character width
/// (48 columns on 80 mm, 32 on 58 mm).
///
/// Follows the client's sample receipt (STAKABADHI YA MALIPO) line for
/// line. Long values (the 33-char Kumb. Na., long payer/receiver/business
/// names) WRAP with [_wrap] — never truncate, and never rely on `pair`
/// which returns untruncated when it overflows. This is a PURE function:
/// no I/O, no printer state. `buildEscPosReceipt` writes these lines as
/// ESC/POS commands and `ThermalReceiptPreview` renders the same list.
List<ThermalLine> buildHalmashauriThermalLines(
  Receipt receipt, {
  int paperWidthMm = 80,
}) {
  final style = receipt.style;
  final width = thermalLineWidth(paperWidthMm);
  final lines = <ThermalLine>[];

  /// Characters that fit one line for a section (double-width halves it).
  int lineWidthFor(ReceiptSize s) {
    final size = _effectiveThermalSize(s, paperWidthMm);
    return (size == ReceiptSize.doubleWidth || size == ReceiptSize.doubleBoth)
        ? (width ~/ 2)
        : width;
  }

  // Adds one styled text line. `_ascii` is applied here so the line list
  // is exactly what reaches the printer (and what the preview shows).
  void add(
    String text,
    ReceiptStyleSection section,
    SectionStyle s, {
    ThermalTapTarget? tapTarget,
    int? itemIndex,
  }) {
    lines.add(ThermalLine(
      text: _ascii(text),
      section: section,
      align: s.align,
      bold: s.bold,
      size: _effectiveThermalSize(s.size, paperWidthMm),
      tapTarget: tapTarget,
      itemIndex: itemIndex,
    ));
  }

  /// A label + value pair: one line when it fits, otherwise the label on
  /// its own line and the value wrapped below it.
  List<String> pairWrapped(String label, String value, SectionStyle s) {
    final w = lineWidthFor(s.size);
    final l = _ascii(label);
    final r = _ascii(value);
    if (l.length + 1 + r.length <= w) return ['$l $r'];
    final out = <String>[l];
    for (final chunk in _wrap(r, w)) {
      out.add(chunk);
    }
    if (out.isEmpty) out.add(l);
    return out;
  }

  /// Three columns. The style's bold flag is applied when printing.
  ///
  /// The two amount columns (Kiwango / Kiasi) are separated by a clear
  /// [columnGap] of spaces so the rate and the amount never touch — on
  /// both 80 mm (48 cols) and 58 mm (32 cols).
  String triple(String left, String mid, String right) {
    final w = width;
    final l = _ascii(left);
    final m = _ascii(mid);
    final r = _ascii(right);
    const leftCol = 8;
    const columnGap = 3;
    final midEnd = w - r.length - columnGap;
    if (midEnd - m.length < leftCol + 1) return '$l $m $r';
    var line = l.padRight(leftCol);
    line += ' ' * (midEnd - m.length - line.length) + m;
    line += ' ' * columnGap + r;
    return line.length > w ? line.substring(0, w) : line;
  }

  String separatorText() {
    final count = style.separator.count == 0
        ? width
        : (style.separator.count > width ? width : style.separator.count);
    return style.separator.char.char * count;
  }

  void addSeparator() {
    add(
      separatorText(),
      ReceiptStyleSection.separator,
      SectionStyle(
        align: style.separator.align,
        bold: style.separator.bold,
      ),
    );
  }

  /// The divider glyphs for a style. `solid` is an unbroken run; `dashed`
  /// leaves every other cell blank; `dotted` uses '.' (or the chosen char).
  /// Without this, dashed and solid rendered identically.
  String dividerText(DividerStyleConfig cfg) {
    final count =
        cfg.count == 0 ? width : (cfg.count > width ? width : cfg.count);
    final ch = cfg.style == DividerStyle.dotted ? '.' : cfg.char.char;
    return switch (cfg.style) {
      DividerStyle.none => '',
      DividerStyle.solid => ch * count,
      DividerStyle.dashed =>
        List.generate(count, (i) => i.isEven ? ch : ' ').join(),
      DividerStyle.dotted => ch * count,
    };
  }

  // Optional company block, OFF by default. Only fields that actually
  // exist are printed — never a fabricated address or TIN.
  if (style.headerEnabled) {
    if ((receipt.businessAddress ?? '').trim().isNotEmpty) {
      add(receipt.businessAddress!.trim(), ReceiptStyleSection.header,
          style.header);
    }
    if ((receipt.businessPhone ?? '').trim().isNotEmpty) {
      add(receipt.businessPhone!.trim(), ReceiptStyleSection.header,
          style.header);
    }
    if ((receipt.tin ?? '').trim().isNotEmpty) {
      add('TIN: ${receipt.tin!.trim()}', ReceiptStyleSection.header,
          style.header);
    }
  }

  // Header — business name, rule, title. Each honours its own section.
  // The name is WRAPPED: a long business name used to be emitted as one
  // line and cut off at the printer's real line width (visible on the
  // client's printed sample). Never truncate it.
  for (final chunk in _wrap(
    _ascii(receipt.businessName.toUpperCase()),
    lineWidthFor(style.businessName.size),
  )) {
    add(chunk, ReceiptStyleSection.businessName, style.businessName);
  }
  addSeparator();
  add(style.resolvedTitle, ReceiptStyleSection.title, style.title);

  // Reference block. Centred (tra2 style) puts the label on its own line
  // and centres the wrapped value beneath it; left keeps the shipped
  // label+value pairing.
  void addReference(
    String label,
    String value, {
    ThermalTapTarget? tapTarget,
  }) {
    final s = style.reference;
    if (s.align == ReceiptAlign.center) {
      add(label, ReceiptStyleSection.reference, s, tapTarget: tapTarget);
      for (final chunk in _wrap(_ascii(value), lineWidthFor(s.size))) {
        add(chunk, ReceiptStyleSection.reference, s, tapTarget: tapTarget);
      }
    } else {
      for (final line in pairWrapped(label, value, s)) {
        add(line, ReceiptStyleSection.reference, s, tapTarget: tapTarget);
      }
    }
  }

  addReference('Na.', receipt.naRef ?? '');
  addReference(
    'Kumb. Na.',
    receipt.kumbNo ?? '',
    tapTarget: ThermalTapTarget.kumb,
  );
  add('Tarehe: ${formatReceiptDateTime(receipt.date)}',
      ReceiptStyleSection.date, style.date);
  if (receipt.status == 'voided') {
    add('VOIDED', ReceiptStyleSection.voided, style.voided);
  }
  addSeparator();

  // Items: header, optional divider, then name + the three-column rows.
  for (final line in pairWrapped('Maelezo', 'Kiasi (TZS)', style.itemsHeader)) {
    add(line, ReceiptStyleSection.itemsHeader, style.itemsHeader);
  }
  if (style.maelezoDivider.style != DividerStyle.none) {
    lines.add(ThermalLine(
      text: _ascii(dividerText(style.maelezoDivider)),
      section: ReceiptStyleSection.divider,
      // Centred on the paper width (48 cols @ 80 mm, 32 @ 58 mm) — a
      // short dashed/dotted rule no longer hugs the left edge.
      align: ReceiptAlign.center,
      bold: style.maelezoDivider.bold,
      size: ReceiptSize.normal,
    ));
  }
  for (var i = 0; i < receipt.lines.length; i++) {
    final line = receipt.lines[i];
    final w = lineWidthFor(style.itemRows.size);
    for (final chunk in _wrap(line.name, w)) {
      add(
        chunk,
        ReceiptStyleSection.itemRows,
        style.itemRows,
        tapTarget: ThermalTapTarget.itemName,
        itemIndex: i,
      );
    }
    // Table rows ignore the section's size (existing ESC/POS behaviour);
    // only the bold flag applies.
    final boldNumbers = style.numbers.bold;
    lines.add(ThermalLine(
      text: _ascii(triple('Number', 'Kiwango', 'Kiasi')),
      section: ReceiptStyleSection.numbers,
      align: ReceiptAlign.left,
      bold: boldNumbers,
      size: ReceiptSize.normal,
    ));
    lines.add(ThermalLine(
      text: _ascii(triple(
        '${line.qty}',
        line.unitPrice.formatPlain(),
        line.lineTotal.formatPlain(),
      )),
      section: ReceiptStyleSection.numbers,
      align: ReceiptAlign.left,
      bold: boldNumbers,
      size: ReceiptSize.normal,
      tapTarget: ThermalTapTarget.itemValues,
      itemIndex: i,
    ));
  }
  addSeparator();

  // JUMLA — optionally with the amount in words, as on the sample.
  final totalText = receipt.total.formatPlain();
  if (style.amountInWords) {
    final generated = amountInWordsFor(
      receipt.total.roundToTsh().minor ~/ 100,
      style.wordsLanguage,
    );
    final words = (style.wordsOverride ?? '').trim().isEmpty
        ? generated
        : style.wordsOverride!.trim();
    final s = style.total;
    final w = lineWidthFor(s.size);
    final body = style.wordsInBrackets
        ? 'JUMLA:$totalText ($words)'
        : 'JUMLA:$totalText $words';
    for (final chunk in _wrap(body, w)) {
      add(chunk, ReceiptStyleSection.total, s);
    }
  } else {
    for (final line in pairWrapped('JUMLA:', totalText, style.total)) {
      add(line, ReceiptStyleSection.total, style.total);
    }
  }
  addSeparator();

  // Payer / receiver — wrapped, never truncated.
  for (final line in pairWrapped('Mpokea Fedha:', receipt.receivedBy ?? '',
      style.parties)) {
    add(
      line,
      ReceiptStyleSection.parties,
      style.parties,
      tapTarget: ThermalTapTarget.receiver,
    );
  }
  for (final line in pairWrapped('Mlipaji:', receipt.paidBy ?? '', style.parties)) {
    add(
      line,
      ReceiptStyleSection.parties,
      style.parties,
      tapTarget: ThermalTapTarget.payer,
    );
  }

  // Genuine QR code of the receipt reference payload (model 2, ECC M,
  // module 4 dots — fixed by the builder). No verification claim is
  // printed near it: it is a local receipt reference. QR is never scaled:
  // GS ! persists until reset, so the writer forces normal first (every
  // sized section already resets — belt-and-braces).
  lines.add(ThermalLine(
    text: '',
    section: ReceiptStyleSection.qr,
    align: style.qr.align,
    bold: false,
    size: ReceiptSize.normal,
    isQr: true,
  ));

  add('*** MWISHO WA STAKABADHI ***', ReceiptStyleSection.footer,
      style.footer);
  return lines;
}

/// Halmashauri thermal layout — follows the client's sample receipt
/// (STAKABADHI YA MALIPO) line for line. Writes exactly the lines from
/// [buildHalmashauriThermalLines] as ESC/POS commands; the thermal-grid
/// preview renders that same list.
EscPosBuilder _buildHalmashauriEscPosReceipt(
  Receipt receipt, {
  int paperWidthMm = 80,
}) {
  final b = EscPosBuilder()..init();

  PosAlign posAlign(ReceiptAlign a) => switch (a) {
        ReceiptAlign.left => PosAlign.left,
        ReceiptAlign.center => PosAlign.center,
        ReceiptAlign.right => PosAlign.right,
      };

  int gsCode(ReceiptSize s) => switch (s) {
        ReceiptSize.normal => 0x00,
        ReceiptSize.doubleHeight => 0x01,
        ReceiptSize.doubleWidth => 0x10,
        ReceiptSize.doubleBoth => 0x11,
      };

  // The hosted builder models no character size. `raster()` appends raw
  // bytes verbatim (it does NOT wrap them in a GS v 0 raster header), so
  // it is the seam for GS ! 1D 21 nn here. Emitted ONLY for a non-normal
  // line, and always reset afterwards so a size can never leak into the
  // next section, the QR, the footer or the next receipt.
  for (final line in buildHalmashauriThermalLines(
    receipt,
    paperWidthMm: paperWidthMm,
  )) {
    if (line.isQr) {
      // QR is never scaled: GS ! persists until reset, so force normal
      // first. This guarantees a previous receipt's size can never leak
      // into this one.
      b.raster([0x1D, 0x21, 0x00]);
      b.setAlign(posAlign(line.align));
      b.qrCode(receipt.qrPayload);
      continue;
    }
    final size = line.size;
    if (size != ReceiptSize.normal) {
      b.raster([0x1D, 0x21, gsCode(size)]);
    }
    b.text(line.text, align: posAlign(line.align), bold: line.bold);
    if (size != ReceiptSize.normal) {
      b.raster([0x1D, 0x21, 0x00]);
    }
  }
  b.feed(2);
  b.cut();
  return b;
}

/// Test-print body: a short header + rule, no sale data.
EscPosBuilder buildEscPosTestPrint() {
  final b = EscPosBuilder()..init();
  b.text('BIASHARA POS', align: PosAlign.center, bold: true);
  b.text('Test print', align: PosAlign.center);
  b.text('--------------------------------', align: PosAlign.center);
  b.text('If you can read this,', align: PosAlign.center);
  b.text('the printer is connected.', align: PosAlign.center);
  b.feed(2);
  b.cut();
  return b;
}

/// Printer-font diagnostic: digits and sample amounts in the printer's
/// built-in font A, then in font B (ESC M 1) when the model provides one.
///
/// The point is to see ON PAPER whether this printer draws a slashed zero
/// in its own font. The app cannot load a font into the printer, so this is
/// the only honest way to answer that for the client's hardware.
/// Every line is ASCII and fixed-width so a mismatch is obvious.
EscPosBuilder buildEscPosFontTest() {
  final b = EscPosBuilder()..init();
  void section(String label) {
    b.text('BIASHARA POS', align: PosAlign.center, bold: true);
    b.text(label, align: PosAlign.center, bold: true);
    b.text('--------------------------------', align: PosAlign.center);
    b.text('0123456789');
    b.text('2,000    50,000    668,000');
    b.text('TOTAL 50,000');
    b.text('--------------------------------', align: PosAlign.center);
  }

  section('FONT TEST A');
  // ESC M 1 selects the alternate built-in font on ESC/POS printers that
  // have one. Emitted through the raw-byte seam, same as GS !.
  b.raster([0x1B, 0x4D, 0x01]);
  section('FONT TEST B');
  b.raster([0x1B, 0x4D, 0x00]);
  b.feed(3);
  b.cut();
  return b;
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

/// Thermal printers expect ASCII: map the few non-ASCII characters the
/// receipts use ("·", "—", curly quotes) to ASCII, and drop anything else
/// that has no printable equivalent.
String _ascii(String s) {
  final mapped = s
      .replaceAll('·', '-')
      .replaceAll('—', '-')
      .replaceAll('–', '-')
      .replaceAll('‘', "'")
      .replaceAll('’', "'")
      .replaceAll('“', '"')
      .replaceAll('”', '"')
      .replaceAll('×', 'x');
  final buf = StringBuffer();
  for (final unit in mapped.codeUnits) {
    buf.writeCharCode(unit >= 32 && unit < 127 ? unit : 63); // '?' fallback
  }
  return buf.toString();
}

/// Word-wraps [s] to chunks of at most [width] characters (long words are
/// hard-split so a long product name can never overflow the paper).
List<String> _wrap(String s, int width) {
  final text = _ascii(s);
  if (text.length <= width) return [text];
  final words = text.split(' ');
  final lines = <String>[];
  var current = '';
  for (final word in words) {
    var w = word;
    while (w.length > width) {
      if (current.isNotEmpty) {
        lines.add(current);
        current = '';
      }
      lines.add(w.substring(0, width));
      w = w.substring(width);
    }
    if (current.isEmpty) {
      current = w;
    } else if (current.length + 1 + w.length <= width) {
      current = '$current $w';
    } else {
      lines.add(current);
      current = w;
    }
  }
  if (current.isNotEmpty) lines.add(current);
  return lines;
}
