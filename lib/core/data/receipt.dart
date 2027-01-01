import '../utils/money.dart';
import 'app_database.dart';
import 'halmashauri.dart';
import 'receipt_style.dart';
import 'repositories.dart';

/// The receipt as the printer, PDF and share flows all see it.
/// Thermal output is monochrome; the A4 PDF may use brand colours.
/// Fiscal fields stay null until phase 2 — never fabricate them.
class Receipt {
  final int saleId;
  final String receiptNo;
  final String status; // 'paid' | 'voided'
  final DateTime date;
  final String businessName;
  final String? businessAddress;
  final String? businessPhone;
  final String? businessEmail;
  final String? tin;
  final String customerName;
  final List<ReceiptLine> lines;
  final Money subtotal;
  final Money discountAmount;
  final String? discountLabel;
  final int taxRatePercent;
  final Money taxAmount;
  final Money total;
  final String paymentMethod;
  final String? paymentReference;
  final Money tendered;
  final Money changeDue;
  final String currency;

  /// Seller/owner name, shown on the receipt ONLY when
  /// [showSellerOnReceipt] is true (default off). The business name stays
  /// the receipt identity; the seller line is an optional extra.
  final String? sellerName;
  final bool showSellerOnReceipt;

  /// Halmashauri fields (v4). [kumbNo] is the 33-character council
  /// reference, stored on the sale row and identical on reprint.
  /// [receivedBy] / [paidBy] are the Mpokea Fedha / Mlipaji names.
  /// [template] is frozen on the sale row at record time.
  /// [naRef] (v5) is the sale's own opaque `Na.` reference (UUID v4),
  /// also stored on the sale row and identical on reprint — never the
  /// date-based receipt number.
  final String? kumbNo;
  final String? naRef;
  final String? receivedBy;
  final String? paidBy;
  final ReceiptTemplate template;

  /// The resolved Halmashauri style for this receipt (v6): the sale's
  /// frozen style when it has one, otherwise the business style, otherwise
  /// the shipped default. Resolved once in [buildReceipt] so every renderer
  /// prints exactly the same look.
  final ReceiptStyle style;

  const Receipt({
    required this.saleId,
    required this.receiptNo,
    required this.status,
    required this.date,
    required this.businessName,
    required this.businessAddress,
    required this.businessPhone,
    required this.businessEmail,
    required this.tin,
    required this.customerName,
    required this.lines,
    required this.subtotal,
    required this.discountAmount,
    required this.discountLabel,
    required this.taxRatePercent,
    required this.taxAmount,
    required this.total,
    required this.paymentMethod,
    required this.paymentReference,
    required this.tendered,
    required this.changeDue,
    required this.currency,
    this.sellerName,
    this.showSellerOnReceipt = false,
    this.kumbNo,
    this.naRef,
    this.receivedBy,
    this.paidBy,
    this.template = ReceiptTemplate.standard,
    this.style = const ReceiptStyle(),
  });

  /// A copy of this receipt with a different [style]. Used by the
  /// per-sale style editor to preview the sale's REAL receipt with the
  /// draft style applied — everything else (identifiers, items, parties,
  /// date) stays exactly as saved.
  Receipt copyWith({ReceiptStyle? style, String? businessName}) => Receipt(
        saleId: saleId,
        receiptNo: receiptNo,
        status: status,
        date: date,
        businessName: businessName ?? this.businessName,
        businessAddress: businessAddress,
        businessPhone: businessPhone,
        businessEmail: businessEmail,
        tin: tin,
        customerName: customerName,
        lines: lines,
        subtotal: subtotal,
        discountAmount: discountAmount,
        discountLabel: discountLabel,
        taxRatePercent: taxRatePercent,
        taxAmount: taxAmount,
        total: total,
        paymentMethod: paymentMethod,
        paymentReference: paymentReference,
        tendered: tendered,
        changeDue: changeDue,
        currency: currency,
        sellerName: sellerName,
        showSellerOnReceipt: showSellerOnReceipt,
        kumbNo: kumbNo,
        naRef: naRef,
        receivedBy: receivedBy,
        paidBy: paidBy,
        template: template,
        style: style ?? this.style,
      );

  /// True when this receipt renders with the STAKABADHI YA MALIPO layout.
  bool get isHalmashauri => template == ReceiptTemplate.halmashauri;

  /// The QR payload for a Halmashauri receipt (see halmashauri.dart).
  String get qrPayload => buildQrPayload(this);

  /// The seller line to print, or null when the setting is off / no name.
  String? get sellerLine =>
      showSellerOnReceipt && sellerName != null && sellerName!.isNotEmpty
          ? sellerName
          : null;
}

class ReceiptLine {
  final String name;
  final int qty;
  final Money unitPrice;
  final Money lineTotal;

  const ReceiptLine({
    required this.name,
    required this.qty,
    required this.unitPrice,
    required this.lineTotal,
  });
}

/// Builds a [Receipt] from a recorded sale. Pure function — no I/O.
Future<Receipt> buildReceipt(
  AppDatabase db,
  Sale sale, {
  String? customerNameOverride,
}) async {
  final business = await db.getBusiness();
  final items = await SaleRepository(db).itemsForSale(sale.id);
  String customerName = customerNameOverride ?? 'Walk-in';
  if (sale.customerId != null) {
    final rows = await (db.select(db.customers)
          ..where((c) => c.id.equals(sale.customerId!)))
        .get();
    if (rows.isNotEmpty) customerName = rows.first.name;
  }
  final style = ReceiptStyle.decode(sale.receiptStyleJson);
  return Receipt(
    saleId: sale.id,
    receiptNo: sale.receiptNo,
    status: sale.status,
    date: sale.date,
    businessName:
        style.resolvedBusinessName(business?.name ?? 'Biashara Yangu'),
    businessAddress: business?.address,
    businessPhone: business?.phone,
    businessEmail: business?.email,
    tin: business?.tin,
    customerName: customerName,
    lines: items
        .map(
          (i) => ReceiptLine(
            name: i.name,
            qty: i.qty,
            unitPrice: Money(i.unitPriceMinor),
            lineTotal: Money(i.lineTotalMinor),
          ),
        )
        .toList(),
    subtotal: Money(sale.subtotalMinor),
    discountAmount: Money(sale.discountAmountMinor),
    discountLabel: sale.discountType == null
        ? null
        : sale.discountType == 'percent'
            ? 'Discount ${sale.discountValue}%'
            : 'Discount',
    taxRatePercent: sale.taxRatePercent,
    taxAmount: Money(sale.taxAmountMinor),
    total: Money(sale.totalMinor),
    paymentMethod: sale.paymentMethod,
    paymentReference: sale.paymentReference,
    tendered: Money(sale.amountTenderedMinor),
    changeDue: Money(sale.changeDueMinor),
    currency: business?.currency ?? 'TSH',
    sellerName: business?.sellerName,
    showSellerOnReceipt: business?.showSellerOnReceipt ?? false,
    kumbNo: sale.kumbNo,
    naRef: sale.naRef,
    receivedBy: sale.receivedBy,
    paidBy: sale.paidBy,
    template: effectiveTemplate(business, sale),
    // The style comes from the SALE only. Every sale is frozen with a
    // non-NULL style (v7), and decode(null) returns the shipped default,
    // so a business-style edit can never reach a historical receipt. There
    // is deliberately no `?? business.receiptStyleJson` fallback: that was
    // the one line where the v3->v4 template bug could return.
    style: style,
  );
}
