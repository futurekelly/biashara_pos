import '../data/receipt.dart';
import '../utils/receipt_format.dart';

/// Plain-text receipt for Share / Download (Day 2) and as the layout model
/// for the thermal printer (Day 3). Monospace, column-aligned, bold totals
/// are represented by uppercase + spacing — the thermal printer renders its
/// own font, so layout (not font) is what matters here.
///
/// The Halmashauri template mirrors the STAKABADHI YA MALIPO layout
/// (Kumb. Na. wrapped, Tarehe in DD/MM/YYYY HH:MM:SS, Number | Kiwango |
/// Kiasi table, JUMLA, Mpokea Fedha, Mlipaji, the QR payload as a text
/// line, MWISHO footer). It has no barcode line and no VAT/discount rows.
String buildTextReceipt(Receipt receipt, {int width = 42}) {
  if (receipt.isHalmashauri) {
    return _buildHalmashauriTextReceipt(receipt, width);
  }
  final b = StringBuffer();
  final rule = '-' * width;

  String center(String s) {
    if (s.length >= width) return s;
    final pad = (width - s.length) ~/ 2;
    return ' ' * pad + s;
  }

  String pair(String left, String right) {
    final space = width - left.length - right.length;
    if (space < 1) return '$left $right';
    return '$left${' ' * space}$right';
  }

  b.writeln(center(receipt.businessName.toUpperCase()));
  if (receipt.businessAddress != null) {
    b.writeln(center(receipt.businessAddress!));
  }
  if (receipt.businessPhone != null) {
    b.writeln(center(receipt.businessPhone!));
  }
  if (receipt.businessEmail != null) {
    b.writeln(center(receipt.businessEmail!));
  }
  b.writeln(center('TIN: ${receipt.tin ?? '—'}'));
  if (receipt.sellerLine != null) {
    b.writeln(center('Served by ${receipt.sellerLine}'));
  }
  b.writeln(rule);
  b.writeln(pair('Receipt No.', receipt.receiptNo));
  b.writeln(pair('Date', formatReceiptDate(receipt.date)));
  b.writeln(pair('Customer', receipt.customerName));
  b.writeln(rule);
  for (final line in receipt.lines) {
    b.writeln(line.name);
    b.writeln(
      pair(
        '${line.qty} x ${line.unitPrice.formatPlain()}',
        line.lineTotal.formatPlain(),
      ),
    );
  }
  b.writeln(rule);
  b.writeln(pair('Subtotal', receipt.subtotal.formatPlain()));
  if (receipt.discountAmount.minor > 0) {
    b.writeln(
      pair(
        receipt.discountLabel ?? 'Discount',
        '-${receipt.discountAmount.formatPlain()}',
      ),
    );
  }
  b.writeln(pair('VAT ${receipt.taxRatePercent}%', receipt.taxAmount.formatPlain()));
  b.writeln(pair('TOTAL', receipt.total.format()));
  b.writeln(rule);
  b.writeln(pair('Payment', _paymentLabel(receipt.paymentMethod)));
  if (receipt.paymentReference != null) {
    b.writeln(pair('Reference', receipt.paymentReference!));
  }
  b.writeln(pair('Tendered', receipt.tendered.formatPlain()));
  b.writeln(pair('Change', receipt.changeDue.formatPlain()));
  b.writeln(rule);
  b.writeln(center('[ barcode: ${receipt.receiptNo} ]'));
  b.writeln(center('ASANTE · THANK YOU'));
  // The thermal printer draws the real barcode from the receipt number
  // (Day 3 printing); this text line is only the layout model.
  return b.toString();
}

String _buildHalmashauriTextReceipt(Receipt receipt, int width) {
  final b = StringBuffer();
  final stars = '*' * width;

  String center(String s) {
    if (s.length >= width) return s;
    final pad = (width - s.length) ~/ 2;
    return ' ' * pad + s;
  }

  String pair(String left, String right) {
    final space = width - left.length - right.length;
    if (space < 1) return '$left $right';
    return '$left${' ' * space}$right';
  }

  List<String> wrap(String s) {
    if (s.length <= width) return [s];
    final lines = <String>[];
    var rest = s;
    while (rest.length > width) {
      lines.add(rest.substring(0, width));
      rest = rest.substring(width);
    }
    if (rest.isNotEmpty) lines.add(rest);
    return lines;
  }

  void labelWrapped(String label, String value) {
    if (label.length + 1 + value.length <= width) {
      b.writeln('$label $value');
      return;
    }
    b.writeln(label);
    for (final chunk in wrap(value)) {
      b.writeln(chunk);
    }
  }

  b.writeln(center(receipt.businessName.toUpperCase()));
  b.writeln(center(stars));
  b.writeln(center('STAKABADHI YA MALIPO'));
  labelWrapped('Na.', receipt.naRef ?? '');
  labelWrapped('Kumb. Na.', receipt.kumbNo ?? '');
  b.writeln('Tarehe: ${formatReceiptDateTime(receipt.date)}');
  if (receipt.status == 'voided') b.writeln(center('VOIDED'));
  b.writeln(center(stars));
  b.writeln(pair('Maelezo', 'Kiasi (TZS)'));
  for (final line in receipt.lines) {
    for (final chunk in wrap(line.name)) {
      b.writeln(chunk);
    }
    b.writeln('Number  Kiwango  Kiasi');
    b.writeln(
      pair(
        '${line.qty} x ${line.unitPrice.formatPlain()}',
        line.lineTotal.formatPlain(),
      ),
    );
  }
  b.writeln(center(stars));
  b.writeln(pair('JUMLA:', receipt.total.formatPlain()));
  b.writeln(center(stars));
  labelWrapped('Mpokea Fedha:', receipt.receivedBy ?? '');
  labelWrapped('Mlipaji:', receipt.paidBy ?? '');
  b.writeln(center('[ QR: ${receipt.qrPayload} ]'));
  b.writeln(center('*** MWISHO WA STAKABADHI ***'));
  return b.toString();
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
