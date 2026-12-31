import 'package:drift/drift.dart';

import '../utils/money.dart';
import '../utils/receipt_format.dart';
import 'app_database.dart';
import 'halmashauri.dart';
import 'receipt_style.dart';

/// Thin data-access layer. Widgets and providers never touch Drift directly;
/// all queries go through these repositories.
class BusinessRepository {
  final AppDatabase db;
  BusinessRepository(this.db);

  Stream<Business?> watchBusiness() {
    final query = db.select(db.businesses)..limit(1);
    return query.watchSingleOrNull();
  }

  Future<Business?> getBusiness() => db.getBusiness();

  Future<void> updateBusiness(BusinessesCompanion data) async {
    final business = await db.getBusiness();
    if (business == null) return;
    await (db.update(db.businesses)..where((t) => t.id.equals(business.id)))
        .write(data.copyWith(updatedAt: Value(DateTime.now())));
  }

  /// Remembers the last printer that connected, for Fast Mode reconnect.
  Future<void> setLastPrinter(String name, String address) async {
    await updateBusiness(
      BusinessesCompanion(
        lastPrinterName: Value(name),
        lastPrinterAddress: Value(address),
      ),
    );
  }

  Future<void> completeSetup({
    required String name,
    String? address,
    String? phone,
    String? email,
    String? tin,
    String businessType = 'general',
    String? sellerName,
    required String currency,
    required String language,
  }) async {
    // Halmashauri businesses never charge VAT and never offer discounts:
    // tax 0, discount off, discount value 0 — set at registration so the
    // sale flow and the settings UI never show them (decision 6).
    // Thermal paper defaults to 80mm for Halmashauri (58mm stays
    // selectable in printer settings); other types keep the column
    // default, also 80.
    final isHalmashauri = businessType == halmashauriBusinessType;
    await updateBusiness(
      BusinessesCompanion(
        name: Value(name),
        address: Value(address),
        phone: Value(phone),
        email: Value(email),
        tin: Value(tin),
        businessType: Value(businessType),
        sellerName: Value(sellerName),
        currency: Value(currency),
        language: Value(language),
        taxRatePercent:
            isHalmashauri ? const Value(0) : const Value.absent(),
        discountEnabled:
            isHalmashauri ? const Value(false) : const Value.absent(),
        discountValue:
            isHalmashauri ? const Value(0) : const Value.absent(),
        paperWidth:
            isHalmashauri ? const Value(80) : const Value.absent(),
        isSample: const Value(false),
        setupComplete: const Value(true),
      ),
    );
  }

  /// An existing business switching its type TO Halmashauri (an explicit
  /// user action in Settings) also flips its VAT/discount flags to 0/off.
  /// Switching away leaves the flags alone — the user can set them.
  Future<void> setBusinessType(String businessType) async {
    if (businessType == halmashauriBusinessType) {
      await updateBusiness(
        const BusinessesCompanion(
          businessType: Value(halmashauriBusinessType),
          taxRatePercent: Value(0),
          discountEnabled: Value(false),
          discountValue: Value(0),
        ),
      );
    } else {
      await updateBusiness(
        BusinessesCompanion(businessType: Value(businessType)),
      );
    }
  }
}

class ProductRepository {
  final AppDatabase db;
  ProductRepository(this.db);

  Stream<List<Product>> watchProducts({String query = ''}) {
    final select = db.select(db.products);
    if (query.isNotEmpty) {
      select.where((p) => p.name.like('%$query%'));
    }
    select.orderBy([(p) => OrderingTerm(expression: p.name)]);
    return select.watch();
  }

  Future<List<Product>> getProducts({String query = ''}) async {
    final select = db.select(db.products);
    if (query.isNotEmpty) {
      select.where((p) => p.name.like('%$query%'));
    }
    select.orderBy([(p) => OrderingTerm(expression: p.name)]);
    return select.get();
  }

  /// Services have no stock, so they never appear in the low-stock list.
  Stream<List<Product>> watchLowStock() {
    final select = db.select(db.products)
      ..where(
        (p) =>
            p.isService.equals(false) &
            p.stock.isSmallerOrEqual(p.lowStockThreshold),
      )
      ..orderBy([(p) => OrderingTerm(expression: p.stock)]);
    return select.watch();
  }

  Future<Product?> getById(int id) async {
    final rows = await (db.select(db.products)
          ..where((p) => p.id.equals(id)))
        .get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Barcode lookup for the scanner: exact match on the stored value.
  Future<Product?> getByBarcode(String barcode) async {
    final rows = await (db.select(db.products)
          ..where((p) => p.barcode.equals(barcode)))
        .get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> insertProduct(ProductsCompanion data) =>
      db.into(db.products).insert(data);

  Future<void> updateProduct(int id, ProductsCompanion data) async {
    await (db.update(db.products)..where((p) => p.id.equals(id))).write(
      data.copyWith(updatedAt: Value(DateTime.now())),
    );
  }

  /// True when any recorded sale line points at this product.
  Future<bool> hasSalesHistory(int id) async {
    final row = await (db.selectOnly(db.saleItems)
          ..addColumns([db.saleItems.id.count()])
          ..where(db.saleItems.productId.equals(id)))
        .getSingle();
    return (row.read(db.saleItems.id.count()) ?? 0) > 0;
  }

  /// Deletes a product only when no sale line references it. Returns false
  /// (without deleting) when the product has sales history: receipts are
  /// snapshots, but hiding the product keeps the history meaningful and
  /// avoids a dangling foreign key. Callers show a message on false.
  Future<bool> deleteProduct(int id) async {
    if (await hasSalesHistory(id)) return false;
    await (db.delete(db.products)..where((p) => p.id.equals(id))).go();
    return true;
  }

  /// Number of times each product was sold in NON-voided sales. Used by
  /// Halmashauri Fast Mode to put the most-used items first (in memory,
  /// no schema change).
  Stream<Map<int, int>> watchUsageCounts() {
    final query = db.customSelect(
      'SELECT si.product_id AS pid, COUNT(*) AS c '
      'FROM sale_items si JOIN sales s ON s.id = si.sale_id '
      "WHERE si.product_id IS NOT NULL AND s.status <> 'voided' "
      'GROUP BY si.product_id',
      readsFrom: {db.saleItems, db.sales},
    );
    return query.watch().map((rows) {
      final counts = <int, int>{};
      for (final row in rows) {
        counts[row.read<int>('pid')] = row.read<int>('c');
      }
      return counts;
    });
  }
}

/// User-created categories. The list is never hardcoded: the starter rows
/// come from [AppDatabase.ensureSeeded] and the user can add, edit or
/// delete any of them. Deleting a category never deletes products — they
/// keep their display name in `products.category`.
class CategoryRepository {
  final AppDatabase db;
  CategoryRepository(this.db);

  Stream<List<Category>> watchCategories() {
    final select = db.select(db.categories)
      ..orderBy([(c) => OrderingTerm(expression: c.name)]);
    return select.watch();
  }

  Future<List<Category>> getCategories() async {
    final select = db.select(db.categories)
      ..orderBy([(c) => OrderingTerm(expression: c.name)]);
    return select.get();
  }

  Future<Category?> getByName(String name) async {
    final rows = await (db.select(db.categories)
          ..where((c) => c.name.equals(name)))
        .get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> insertCategory(CategoriesCompanion data) =>
      db.into(db.categories).insert(data);

  Future<void> updateCategory(int id, CategoriesCompanion data) async {
    await (db.update(db.categories)..where((c) => c.id.equals(id))).write(
      data,
    );
  }

  Future<void> deleteCategory(int id) async {
    await (db.delete(db.categories)..where((c) => c.id.equals(id))).go();
  }
}

class CustomerRepository {
  final AppDatabase db;
  CustomerRepository(this.db);

  Stream<List<Customer>> watchCustomers() {
    final select = db.select(db.customers)
      ..orderBy([(c) => OrderingTerm(expression: c.name)]);
    return select.watch();
  }

  Future<List<Customer>> getCustomers() async {
    final select = db.select(db.customers)
      ..orderBy([(c) => OrderingTerm(expression: c.name)]);
    return select.get();
  }

  Future<Customer?> getWalkIn() async {
    final rows = await (db.select(db.customers)
          ..where((c) => c.isWalkIn.equals(true)))
        .get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> insertCustomer(CustomersCompanion data) =>
      db.into(db.customers).insert(data);

  Future<void> updateCustomer(int id, CustomersCompanion data) async {
    await (db.update(db.customers)..where((c) => c.id.equals(id))).write(data);
  }

  Future<void> deleteCustomer(int id) async {
    await (db.delete(db.customers)..where((c) => c.id.equals(id))).go();
  }
}

/// A line on a sale being recorded.
class SaleLineInput {
  final int? productId;
  final String name;
  final int qty;
  final int unitPriceMinor;

  /// Optional explicit line total (Fast Mode's editable "kiasi"). When set
  /// it is stored AS the line total, so the receipt prints the rate and the
  /// overridden amount exactly as the cashier typed them, and JUMLA is the
  /// sum of these totals. Null keeps the normal qty × price rule.
  final int? lineTotalOverrideMinor;

  const SaleLineInput({
    required this.productId,
    required this.name,
    required this.qty,
    required this.unitPriceMinor,
    this.lineTotalOverrideMinor,
  });
}

/// Thrown when a manually entered Kumb. Na. suffix is already used by an
/// issued or voided sale. Kumb. Na. suffixes are never reused.
class KumbNoInUseException implements Exception {
  final String kumbNo;

  const KumbNoInUseException(this.kumbNo);

  @override
  String toString() => 'KumbNoInUseException($kumbNo)';
}

class SaleRepository {
  final AppDatabase db;
  SaleRepository(this.db);

  /// Receipt number: date + daily serial, e.g. "20261201-0005" for the
  /// 5th sale of 1 Dec 2026. The date makes the number unique across
  /// days (a bare 4-digit serial repeated every morning); the serial is
  /// one more than the highest serial used today — never reuses a voided
  /// sale's number, and never assumes the count equals the last number
  /// (seeded/sample sales start at 0005). Past 9999 the serial grows to
  /// 5 digits, never truncated.
  ///
  /// Old-format rows ("0005", from before the date prefix) still count:
  /// a bare number is its own serial; a new-format row counts by the
  /// part after the dash. Existing rows are never rewritten.
  ///
  /// The computation lives in [_nextReceiptNoFor], which [recordSale]
  /// calls INSIDE its transaction — computing it outside (as before)
  /// raced: two concurrent sales could read the same max serial and
  /// collide on the UNIQUE constraint. The public method stays for
  /// callers that only need a preview (tests, UI hints).
  Future<String> nextReceiptNo({DateTime? on}) async {
    return _nextReceiptNoFor(on ?? DateTime.now());
  }

  Future<String> _nextReceiptNoFor(DateTime now) async {
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));
    final today = await (db.select(db.sales)
          ..where(
            (s) =>
                s.date.isBiggerOrEqualValue(start) &
                s.date.isSmallerThanValue(end),
          ))
        .get();
    var maxSerial = 0;
    for (final sale in today) {
      final serial = _serialOf(sale.receiptNo);
      if (serial > maxSerial) maxSerial = serial;
    }
    final serial = (maxSerial + 1).toString().padLeft(4, '0');
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}-$serial';
  }

  /// Read-only peek at the Kumb. Na. the NEXT sale will receive.
  ///
  /// Never creates or advances the `counters` row ([_nextKumbNo] does
  /// that inside [recordSale]'s transaction). Used by the Fast Mode verify
  /// sheet preview so the cashier sees the real next reference; previewing
  /// cannot change numbering. A fresh database (no row yet) previews
  /// suffix 0 — the same value the first sale will get.
  Future<String> peekNextKumbNo() async {
    final rows = await db.select(db.counters).get();
    if (rows.isEmpty) return formatKumbNo(0);
    return formatKumbNo(rows.first.nextSuffix);
  }

  /// True when [suffix] is already used by ANY sale row - issued or
  /// voided. Manual Kumb. Na. entry checks this before accepting a value.
  Future<bool> isKumbSuffixUsed(int suffix) async {
    final query = db.select(db.sales)
      ..where((s) => s.kumbNo.equals(formatKumbNo(suffix)));
    return (await query.get()).isNotEmpty;
  }

  /// Daily serial of a receipt number: the part after the dash for
  /// new-format numbers ("20261201-0005" -> 5), the whole number for
  /// old-format rows ("0005" -> 5). Anything unparseable counts as 0.
  static int _serialOf(String receiptNo) {
    final part =
        receiptNo.contains('-') ? receiptNo.split('-').last : receiptNo;
    return int.tryParse(part) ?? 0;
  }

  Stream<List<Sale>> watchSales({String filter = 'all'}) {
    final select = db.select(db.sales);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (filter) {
      case 'today':
        select.where(
          (s) =>
              s.date.isBiggerOrEqualValue(today) &
              s.date.isSmallerThanValue(today.add(const Duration(days: 1))),
        );
      case 'week':
        select.where(
          (s) => s.date.isBiggerOrEqualValue(
            today.subtract(const Duration(days: 7)),
          ),
        );
      case 'paid':
        select.where((s) => s.status.equals('paid'));
      case 'voided':
        select.where((s) => s.status.equals('voided'));
    }
    select.orderBy([
      (s) => OrderingTerm(expression: s.date, mode: OrderingMode.desc),
    ]);
    return select.watch();
  }

  Future<Sale?> getById(int id) async {
    final rows = await (db.select(db.sales)..where((s) => s.id.equals(id)))
        .get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Re-styles ONE recorded sale (the frozen-style rule). A reprint uses
  /// this style; the business default is untouched unless the caller also
  /// writes the business row.
  Future<void> setReceiptStyle(int saleId, String? styleJson) async {
    await (db.update(db.sales)..where((s) => s.id.equals(saleId))).write(
      SalesCompanion(receiptStyleJson: Value(styleJson)),
    );
  }

  /// The Mpokea Fedha name used on the most recent non-voided sale, or
  /// null when none exists. Fast Mode prefills the receiver with this (a
  /// deliberate Stage-2 rule relaxation — the payer is never prefilled).
  Future<String?> lastReceiver() async {
    final rows = await db.customSelect(
      'SELECT received_by FROM sales '
      "WHERE received_by IS NOT NULL AND TRIM(received_by) <> '' "
      "AND status <> 'voided' "
      'ORDER BY date DESC, id DESC LIMIT 1',
      readsFrom: {db.sales},
    ).get();
    if (rows.isEmpty) return null;
    final name = rows.first.readNullable<String>('received_by');
    return (name == null || name.trim().isEmpty) ? null : name.trim();
  }

  /// Today's collected total: sum of today's NON-voided sales.
  Stream<Money> watchTodaysCollected() {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));
    final query = db.select(db.sales)
      ..where(
        (s) =>
            s.date.isBiggerOrEqualValue(start) &
            s.date.isSmallerThanValue(end) &
            s.status.isNotValue('voided'),
      );
    return query.watch().map(
          (rows) => Money(rows.fold<int>(0, (sum, s) => sum + s.totalMinor)),
        );
  }

  Future<List<SaleItem>> itemsForSale(int saleId) async {
    return (db.select(db.saleItems)
          ..where((i) => i.saleId.equals(saleId)))
        .get();
  }

  /// Records a completed sale in one transaction: sale + items + stock
  /// decrement + audit row. Stock never goes below zero.
  ///
  /// The receipt number AND the Kumb. Na. are both assigned INSIDE this
  /// transaction (the receipt number used to be computed outside it,
  /// which raced under concurrent sales). The Kumb. Na. counter is read
  /// and incremented in the same transaction, so a rollback rolls the
  /// counter back too. The receipt template is frozen on the sale row
  /// from the business's effective template, so later business changes
  /// never rewrite this receipt. [receivedBy] / [paidBy] are the
  /// Halmashauri Mpokea Fedha / Mlipaji names; each is saved for future
  /// type-ahead suggestions (insert-or-ignore per role).
  ///
  /// [naRefOverride] (28 Dec, rule amended openly): the Fast Mode verify
  /// sheet generates the Na. UUID when the sheet opens so the previewed
  /// Na. is the saved Na. When supplied (non-blank) it is stored as-is;
  /// null/blank keeps the old behaviour — [generateNaRef] inside this
  /// transaction. The Na. is a random opaque reference, never a counter,
  /// so previewing it never affects numbering.
  ///
  /// [kumbSuffixOverride] (30 Dec, rule amended openly): emergency manual
  /// Kumb. Na. suffix entered from the verify-sheet preview. The prefix is
  /// fixed by [formatKumbNo]; the suffix must be unused across issued AND
  /// voided sales or [KumbNoInUseException] is thrown. The counter still
  /// advances past a manual value >= the current next suffix, while a
  /// gap-fill below the counter leaves it unchanged - all inside this
  /// transaction. The final Kumb. Na. is stored on the sale and is what
  /// the QR payload and reprints use. Null keeps automatic numbering.
  Future<Sale> recordSale({
    required int? customerId,
    required List<SaleLineInput> lines,
    required SaleTotals totals,
    required String discountType,
    required int discountValue,
    required int taxRatePercent,
    required String paymentMethod,
    String? paymentReference,
    required Money tendered,
    String? receivedBy,
    String? paidBy,
    String? styleOverride,
    String? naRefOverride,
    int? kumbSuffixOverride,
  }) async {
    final now = DateTime.now();
    return db.transaction(() async {
      final receiptNo = await _nextReceiptNoFor(now);
      final kumbNo = kumbSuffixOverride == null
          ? await _nextKumbNo()
          : await _applyManualKumbNo(kumbSuffixOverride);
      // The Na. reference: the caller's pre-generated value when supplied
      // (Fast Mode verify sheet preview == saved Na.), otherwise generated
      // here, inside the same transaction as the receipt number and
      // Kumb. Na. — one unique opaque reference per sale, stored
      // permanently.
      final providedNa = naRefOverride?.trim();
      final naRef = (providedNa == null || providedNa.isEmpty)
          ? generateNaRef()
          : providedNa;
      final business = await db.getBusiness();
      final template = effectiveBusinessTemplate(business);
      // v6: freeze the business's CURRENT style on every sale, regardless
      // of template. A standard-template receipt simply ignores the style,
      // but the value must be non-NULL: NULL means "fall back to the
      // business style", which would let a later business edit rewrite
      // this receipt (the v3 -> v4 template bug).
      //
      // Phase 2.5: [styleOverride] is a style edited in the verify sheet
      // for THIS sale only. When supplied it is frozen instead of the
      // business style; null keeps the previous behaviour exactly.
      final styleJson = styleOverride ??
          business?.receiptStyleJson ??
          ReceiptStyle.halmashauriDefault().encode();
      final saleId = await db.into(db.sales).insert(
            SalesCompanion.insert(
              receiptNo: receiptNo,
              date: now,
              customerId: Value(customerId),
              subtotalMinor: totals.subtotal.minor,
              discountType: Value(discountType),
              discountValue: Value(discountValue),
              discountAmountMinor: Value(totals.discountAmount.minor),
              taxRatePercent: taxRatePercent,
              taxAmountMinor: totals.taxAmount.minor,
              totalMinor: totals.total.minor,
              paymentMethod: paymentMethod,
              paymentReference: Value(paymentReference),
              amountTenderedMinor: tendered.minor,
              changeDueMinor: Value(Pricing.changeDue(tendered, totals.total).minor),
              kumbNo: Value(kumbNo),
              naRef: Value(naRef),
              receivedBy: Value(receivedBy),
              paidBy: Value(paidBy),
              receiptTemplate: Value(receiptTemplateKey(template)),
              receiptStyleJson: Value(styleJson),
            ),
          );
      await _savePartyIfNew(
        role: PaymentPartyRole.receiver,
        name: receivedBy,
      );
      await _savePartyIfNew(role: PaymentPartyRole.payer, name: paidBy);
      for (final line in lines) {
        await db.into(db.saleItems).insert(
              SaleItemsCompanion.insert(
                saleId: saleId,
                productId: Value(line.productId),
                name: line.name,
                qty: line.qty,
                unitPriceMinor: line.unitPriceMinor,
                lineTotalMinor:
                    line.lineTotalOverrideMinor ?? line.qty * line.unitPriceMinor,
              ),
            );
        if (line.productId != null) {
          final product = await (db.select(db.products)
                ..where((p) => p.id.equals(line.productId!)))
              .getSingleOrNull();
          // Services have no stock to decrement.
          if (product != null && !product.isService) {
            final newStock = product.stock - line.qty;
            await (db.update(db.products)
                  ..where((p) => p.id.equals(line.productId!)))
                .write(
              ProductsCompanion(
                stock: Value(newStock < 0 ? 0 : newStock),
                updatedAt: Value(now),
              ),
            );
          }
        }
      }
      await db.into(db.auditLogs).insert(
            AuditLogsCompanion.insert(
              at: Value(now),
              action: 'sale.completed',
              detail: 'Receipt $receiptNo, ${totals.total.format()}',
            ),
          );
      final sale = await (db.select(db.sales)
            ..where((s) => s.id.equals(saleId)))
          .getSingle();
      return sale;
    });
  }

  /// Issues the next Kumb. Na. from the `counters` table (one row, id 1)
  /// and advances the counter — MUST be called inside the `recordSale`
  /// transaction. A fresh database has no row yet: the first suffix is 0
  /// and the row is created at 1. Deleting demo data never touches this
  /// row, so numbers are never reused.
  Future<String> _nextKumbNo() async {
    final rows = await db.select(db.counters).get();
    if (rows.isEmpty) {
      await db.into(db.counters).insert(
            CountersCompanion.insert(id: const Value(1), nextSuffix: const Value(1)),
          );
      return formatKumbNo(0);
    }
    final next = rows.first.nextSuffix;
    await (db.update(db.counters)..where((t) => t.id.equals(1))).write(
      CountersCompanion(nextSuffix: Value(next + 1)),
    );
    return formatKumbNo(next);
  }

  /// Applies an emergency manual Kumb. Na. suffix inside [recordSale]'s
  /// transaction. The fixed prefix is added by [formatKumbNo]; a suffix
  /// already used by an issued or voided sale is rejected. The counter
  /// advances past a manual value that is >= the current next suffix; a
  /// gap-fill below the counter leaves the counter unchanged.
  Future<String> _applyManualKumbNo(int suffix) async {
    if (suffix < 0 || suffix > 9999999999) {
      throw ArgumentError.value(
        suffix,
        'kumbSuffixOverride',
        'Kumb. Na. suffix must be 0..9999999999',
      );
    }
    final kumbNo = formatKumbNo(suffix);
    final existing = await (db.select(db.sales)
          ..where((s) => s.kumbNo.equals(kumbNo)))
        .get();
    if (existing.isNotEmpty) {
      throw KumbNoInUseException(kumbNo);
    }
    final rows = await db.select(db.counters).get();
    final current = rows.isEmpty ? 0 : rows.first.nextSuffix;
    final next = current > suffix ? current : suffix + 1;
    if (rows.isEmpty) {
      await db.into(db.counters).insert(
            CountersCompanion.insert(
              id: const Value(1),
              nextSuffix: Value(next),
            ),
          );
    } else {
      await (db.update(db.counters)..where((t) => t.id.equals(1))).write(
        CountersCompanion(nextSuffix: Value(next)),
      );
    }
    return kumbNo;
  }

  /// Saves a payment-party name for future suggestions, if it is not
  /// already saved for that role. Blank names are ignored. The UNIQUE
  /// (role, name) constraint + insert-or-ignore makes this a no-op for
  /// names that are already known.
  Future<void> _savePartyIfNew({
    required String role,
    required String? name,
  }) async {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return;
    await db.into(db.paymentParties).insert(
          PaymentPartiesCompanion.insert(role: role, name: trimmed),
          mode: InsertMode.insertOrIgnore,
        );
  }

  /// Voiding never deletes: status -> voided + reason + audit row.
  Future<void> voidSale(int saleId, String reason) async {
    final now = DateTime.now();
    await db.transaction(() async {
      await (db.update(db.sales)..where((s) => s.id.equals(saleId))).write(
            SalesCompanion(
              status: const Value('voided'),
              voidReason: Value(reason),
              voidedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      await db.into(db.auditLogs).insert(
            AuditLogsCompanion.insert(
              at: Value(now),
              action: 'sale.voided',
              detail: 'Sale $saleId voided: $reason',
            ),
          );
    });
  }

  /// Today's paid sales (for the dashboard).
  Future<List<Sale>> todaysSales() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));
    return (db.select(db.sales)
          ..where(
            (s) =>
                s.date.isBiggerOrEqualValue(start) &
                s.date.isSmallerThanValue(end) &
                s.status.equals('paid'),
          )
          ..orderBy([
            (s) => OrderingTerm(expression: s.date, mode: OrderingMode.desc),
          ]))
        .get();
  }

  /// Sales in the last [days] days (for the reports chart).
  Future<List<Sale>> salesSince(DateTime from) async {
    return (db.select(db.sales)
          ..where(
            (s) =>
                s.date.isBiggerOrEqualValue(from) &
                s.status.equals('paid'),
          )
          ..orderBy([
            (s) => OrderingTerm(expression: s.date, mode: OrderingMode.desc),
          ]))
        .get();
  }
}

/// Saved Mpokea Fedha / Mlipaji names (Halmashauri type-ahead).
///
/// Roles are separate: receiver names suggest only for Mpokea Fedha,
/// payer names only for Mlipaji. Suggestions match the typed text
/// case-insensitively (SQLite LIKE is case-insensitive for ASCII) and
/// are ordered alphabetically, at most 8.
class PaymentPartyRole {
  static const receiver = 'receiver';
  static const payer = 'payer';
}

class PaymentPartyRepository {
  final AppDatabase db;
  PaymentPartyRepository(this.db);

  /// Saves [name] for [role] unless it is already saved (blank names
  /// are ignored). Returns true when a new row was inserted. The
  /// existence check (not the insert's return value) decides: with
  /// `insertOrIgnore` SQLite leaves last_insert_rowid unchanged on a
  /// conflict, so the return value cannot tell "inserted" from "ignored"
  /// — the UNIQUE (role, name) constraint stays as the backstop.
  Future<bool> saveIfNew({required String role, required String name}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final existing = await (db.select(db.paymentParties)
          ..where((t) => t.role.equals(role) & t.name.equals(trimmed))
          ..limit(1))
        .get();
    if (existing.isNotEmpty) return false;
    await db.into(db.paymentParties).insert(
          PaymentPartiesCompanion.insert(role: role, name: trimmed),
          mode: InsertMode.insertOrIgnore,
        );
    return true;
  }

  /// Names saved for [role] whose name contains [query] (case-insensitive
  /// for ASCII), alphabetical, at most [limit]. An empty query returns
  /// nothing — suggestions appear only once the user starts typing, and
  /// the previous transaction's names are never auto-reused.
  Future<List<String>> suggest({
    required String role,
    required String query,
    int limit = 8,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final rows = await (db.select(db.paymentParties)
          ..where(
            (t) => t.role.equals(role) & t.name.like('%$q%'),
          )
          ..orderBy([(t) => OrderingTerm(expression: t.name)])
          ..limit(limit))
        .get();
    return rows.map((r) => r.name).toList();
  }

  /// Most recently saved names for [role], newest first — Fast Mode shows
  /// these as tap chips (recent payers). Distinct because (role, name) is
  /// unique.
  Future<List<String>> recent({required String role, int limit = 6}) async {
    final rows = await (db.select(db.paymentParties)
          ..where((t) => t.role.equals(role))
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.desc,
                ),
            (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc),
          ])
          ..limit(limit))
        .get();
    return rows.map((r) => r.name).toList();
  }
}

class TemplateRepository {
  final AppDatabase db;
  TemplateRepository(this.db);

  Stream<List<Template>> watchTemplates() {
    final select = db.select(db.templates)
      ..orderBy([(t) => OrderingTerm(expression: t.name)]);
    return select.watch();
  }

  Future<int> insertTemplate(TemplatesCompanion data) =>
      db.into(db.templates).insert(data);

  Future<void> deleteTemplate(int id) async {
    await (db.delete(db.templates)..where((t) => t.id.equals(id))).go();
  }
}
