import 'dart:io';

import '../utils/receipt_format.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'receipt_style.dart';

part 'app_database.g.dart';

/// All money columns are INTEGER minor units (TSh cents).
/// Never store money as REAL — see `lib/core/utils/money.dart`.
///
/// Schema versions:
/// - v1 (Day 2): businesses, products, customers, sales, sale_items,
///   templates, audit_logs. Seeded a sample business + catalogue on first run.
/// - v2 (Day 2 corrections): adds `businesses.businessType`,
///   `businesses.sellerName`, `businesses.showSellerOnReceipt`;
///   adds `products.isService`, `products.categoryId` and
///   `products.duration`; adds the `categories` table. The migration only
///   adds — it never deletes rows. First-run seeding changed: a fresh
///   install creates an EMPTY business row (no sample products/customers/
///   sales); the old sample set is only inserted on explicit request via
///   [AppDatabase.loadDemoData].
/// - v3 (UI correction audit): adds `isDemo` to products, customers, sales
///   and templates. Demo rows are flagged so they can be removed safely:
///   [AppDatabase.loadDemoData] sets `isDemo=true` on every row it inserts,
///   and [AppDatabase.removeDemoData] deletes ONLY `isDemo` rows — real
///   records (`isDemo=false`) are untouchable by it. The migration
///   backfills `isDemo=true` for the old sample set (see
///   [_backfillDemoFlags]); it never deletes rows either.
@DataClassName('Business')
class Businesses extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get address => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get email => text().nullable()();
  TextColumn get tin => text().nullable()();
  // v2: business type (suggestion key or free-text custom type, default
  // 'general'), optional seller/owner name (used for the greeting, never
  // forced onto a receipt), and the receipt seller-line switch (default off).
  TextColumn get businessType =>
      text().withDefault(const Constant('general'))();
  TextColumn get sellerName => text().nullable()();
  BoolColumn get showSellerOnReceipt =>
      boolean().withDefault(const Constant(false))();
  TextColumn get currency => text().withDefault(const Constant('TSH'))();
  TextColumn get country => text().withDefault(const Constant('TZ'))();
  IntColumn get taxRatePercent => integer().withDefault(const Constant(18))();
  BoolColumn get taxInclusive => boolean().withDefault(const Constant(false))();
  TextColumn get language => text().withDefault(const Constant('en'))();
  TextColumn get themeMode => text().withDefault(const Constant('system'))();
  TextColumn get accent => text().withDefault(const Constant('emerald'))();
  BoolColumn get reduceAnimations =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get pinEnabled => boolean().withDefault(const Constant(false))();
  TextColumn get pinHash => text().nullable()();
  TextColumn get pinSalt => text().nullable()();
  TextColumn get recoveryCodeHash => text().nullable()();
  TextColumn get recoverySalt => text().nullable()();
  TextColumn get securityQuestion => text().nullable()();
  TextColumn get securityAnswerHash => text().nullable()();
  BoolColumn get biometricEnabled =>
      boolean().withDefault(const Constant(false))();
  TextColumn get printerMode => text().withDefault(const Constant('normal'))();
  IntColumn get paperWidth => integer().withDefault(const Constant(80))();
  BoolColumn get autoBackupReminder =>
      boolean().withDefault(const Constant(true))();
  // Discount business logic (configurable, never hardcoded):
  // type 'percent' -> value is the percent (e.g. 5); type 'fixed' -> value is
  // minor units. Default demo: 5% enabled.
  BoolColumn get discountEnabled =>
      boolean().withDefault(const Constant(true))();
  TextColumn get discountType => text().withDefault(const Constant('percent'))();
  IntColumn get discountValue => integer().withDefault(const Constant(5))();
  // v4: the receipt template this business renders new sales with
  // ('standard' | 'halmashauri'; NULL = derive from businessType).
  TextColumn get receiptTemplate => text().nullable()();
  // v6: the business's current Halmashauri receipt STYLE (JSON, see
  // receipt_style.dart). NULL only on a row that predates v6 and was not
  // backfilled; both renderers fall back to the shipped default then.
  // This is style, never data: it cannot change Kumb. Na., Na., totals
  // or the QR payload.
  TextColumn get receiptStyleJson => text().nullable()();
  // v8: the last printer that connected successfully, so Fast Mode can
  // reconnect on Chapisha without a scan. NULL = none saved yet.
  // (v9 will be the receipt-designer layout freeze.)
  TextColumn get lastPrinterName => text().nullable()();
  TextColumn get lastPrinterAddress => text().nullable()();
  BoolColumn get isSample => boolean().withDefault(const Constant(true))();
  BoolColumn get setupComplete => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt =>
      dateTime().withDefault(currentDateAndTime)();
}

class Products extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get priceMinor => integer()();
  IntColumn get costPriceMinor => integer().nullable()();
  IntColumn get stock => integer().withDefault(const Constant(0))();
  IntColumn get lowStockThreshold => integer().withDefault(const Constant(5))();
  TextColumn get category => text().withDefault(const Constant('General'))();
  TextColumn get imagePath => text().nullable()();
  TextColumn get barcode => text().nullable()();
  // v2: services are priced like any line item but have no stock, no image
  // and no barcode requirement. `categoryId` links to the managed
  // `categories` table when the product was created from one; `category`
  // keeps the display name (and survives a category being deleted).
  // `duration` is a free-text service length (e.g. "30 min"), null for
  // products.
  BoolColumn get isService => boolean().withDefault(const Constant(false))();
  IntColumn get categoryId => integer().nullable().references(Categories, #id)();
  TextColumn get duration => text().nullable()();
  // v3: true when this row came from the demo/sample set (loadDemoData or
  // the old Day 2 seed). Only `isDemo` rows can be removed by the
  // Settings → Data "Remove demo data" action; real records are false and
  // are never touched by it.
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt =>
      dateTime().withDefault(currentDateAndTime)();
}

/// User-created categories (Products screen → Categories). The list is never
/// hardcoded: these rows are only editable starters, and the user can add,
/// edit or delete any of them. `kind` is 'product', 'service' or 'both';
/// `iconKey` maps to a bundled Material icon (see category_icons.dart).
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get iconKey => text().withDefault(const Constant('tag'))();
  TextColumn get kind => text().withDefault(const Constant('both'))();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}

class Customers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  BoolColumn get isWalkIn => boolean().withDefault(const Constant(false))();
  // v3: demo flag — see Products.isDemo.
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}

class Sales extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Receipt number: date + daily serial, e.g. "20261201-0005".
  TextColumn get receiptNo => text().unique()();
  DateTimeColumn get date => dateTime()();
  IntColumn get customerId =>
      integer().nullable().references(Customers, #id)();

  IntColumn get subtotalMinor => integer()();
  TextColumn get discountType => text().nullable()();
  IntColumn get discountValue => integer().withDefault(const Constant(0))();
  IntColumn get discountAmountMinor => integer().withDefault(const Constant(0))();
  IntColumn get taxRatePercent => integer()();
  IntColumn get taxAmountMinor => integer()();
  IntColumn get totalMinor => integer()();
  TextColumn get paymentMethod => text()();
  TextColumn get paymentReference => text().nullable()();
  IntColumn get amountTenderedMinor => integer()();
  IntColumn get changeDueMinor => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withDefault(const Constant('paid'))();
  TextColumn get voidReason => text().nullable()();
  DateTimeColumn get voidedAt => dateTime().nullable()();

  // FISCAL-READY (NULL until phase 2). Never fabricate values here.
  TextColumn get deviceId => text().nullable()();
  TextColumn get fiscalSerial => text().nullable()();
  TextColumn get verificationCode => text().nullable()();
  TextColumn get verificationQr => text().nullable()();
  TextColumn get fiscalStatus => text().withDefault(const Constant('none'))();

  // v3: demo flag — see Products.isDemo.
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();

  // v4 (Halmashauri): the council reference number, fixed 23-char
  // prefix + 10-digit sequential suffix (33 chars total, e.g.
  // MC1353562023000262024250000000000). UNIQUE, generated inside the
  // recordSale transaction from the `counters` table; NULL only on
  // legacy rows (migration backfills them) and demo seed sales.
  // `receivedBy` / `paidBy` are the Mpokea Fedha / Mlipaji names for a
  // Halmashauri sale. `receiptTemplate` freezes the template this sale
  // renders with ('standard' | 'halmashauri'; NULL on legacy rows =
  // standard) so a later business change never rewrites history.
  TextColumn get kumbNo => text().unique().nullable()();
  // `Na.` reference (v5): a UUID v4, UPPERCASE hyphenated hex, 36
  // characters — the council receipt's opaque one-off ID, generated
  // per sale (see generateNaRef in receipt_format.dart). UNIQUE,
  // generated inside the recordSale transaction; NULL only on legacy
  // rows (migration backfills them) and never on a recorded sale.
  TextColumn get naRef => text().unique().nullable()();
  TextColumn get receivedBy => text().nullable()();
  TextColumn get paidBy => text().nullable()();
  TextColumn get receiptTemplate => text().nullable()();
  // v6: the style FROZEN on this sale at record time (JSON). A reprint
  // uses this, so changing the business style later never rewrites a
  // historical receipt. NULL = fall back to the business style at render
  // time (same rule as receiptTemplate) — historical sales keep NULL so
  // they follow the business default exactly as they do today.
  TextColumn get receiptStyleJson => text().nullable()();

  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt =>
      dateTime().withDefault(currentDateAndTime)();
}

class SaleItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get saleId =>
      integer().references(Sales, #id, onDelete: KeyAction.cascade)();
  IntColumn get productId =>
      integer().nullable().references(Products, #id)();
  TextColumn get name => text()();
  IntColumn get qty => integer()();
  IntColumn get unitPriceMinor => integer()();
  IntColumn get lineTotalMinor => integer()();
  TextColumn get taxCode => text().withDefault(const Constant('A'))();
}

class Templates extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get recurrence => text().withDefault(const Constant('none'))();
  IntColumn get customerId =>
      integer().nullable().references(Customers, #id)();
  TextColumn get itemsJson => text()();
  // v3: demo flag — see Products.isDemo.
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}

class AuditLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get at => dateTime().withDefault(currentDateAndTime)();
  TextColumn get actor => text().withDefault(const Constant('owner'))();
  TextColumn get action => text()();
  TextColumn get detail => text()();
}

/// v4 (Halmashauri): the Kumb. Na. counter. Exactly ONE row (id 1)
/// holds the NEXT 10-digit suffix to issue. A fresh database starts at
/// 0, so the first receipt is `...0000000000`; the migration sets it to
/// the count of existing sales after backfilling them. The counter is
/// read + incremented inside the `recordSale` transaction, so a
/// rolled-back sale rolls the counter back too — and deleting demo data
/// never reuses a number, because the counter is a separate row.
class Counters extends Table {
  IntColumn get id => integer()();
  IntColumn get nextSuffix => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// v4 (Halmashauri): saved Mpokea Fedha / Mlipaji names for type-ahead
/// suggestions. `role` is 'receiver' | 'payer'; names are unique per
/// role. Receiver names suggest only for Mpokea Fedha, payer names only
/// for Mlipaji.
class PaymentParties extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get role => text()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {role, name},
      ];
}

@DriftDatabase(
  tables: [
    Businesses,
    Products,
    Customers,
    Sales,
    SaleItems,
    Templates,
    AuditLogs,
    Categories,
    Counters,
    PaymentParties,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Production opener (phone storage).
  static Future<AppDatabase> open() async {
    return AppDatabase(
      LazyDatabase(() async {
        final dir = await getApplicationDocumentsDirectory();
        final file = File(p.join(dir.path, 'biashara_pos.sqlite'));
        return NativeDatabase(file);
      }),
    );
  }

  @override
  int get schemaVersion => 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async => m.createAll(),
        onUpgrade: (m, from, to) async {
          // v1 -> v2 (Day 2 corrections): only ADD. Never delete rows.
          if (from < 2) {
            await m.addColumn(businesses, businesses.businessType);
            await m.addColumn(businesses, businesses.sellerName);
            await m.addColumn(businesses, businesses.showSellerOnReceipt);
            await m.addColumn(products, products.isService);
            await m.addColumn(products, products.categoryId);
            await m.addColumn(products, products.duration);
            await m.createTable(categories);
          }
          // v2 -> v3 (UI correction audit): add the `isDemo` flag and
          // backfill it for the old sample set. Only ADDs + flag updates —
          // no rows are ever deleted by a migration.
          if (from < 3) {
            await m.addColumn(products, products.isDemo);
            await m.addColumn(customers, customers.isDemo);
            await m.addColumn(sales, sales.isDemo);
            await m.addColumn(templates, templates.isDemo);
            await _backfillDemoFlags();
          }
          // v3 -> v4 (Halmashauri): Kumb. Na. + payer/receiver + frozen
          // receipt template on sales, template on the business, the
          // Kumb. Na. counter and the saved payment-party names. Only
          // ADDs + backfills — no rows are ever deleted by a migration.
          if (from < 4) {
            await m.addColumn(businesses, businesses.receiptTemplate);
            // SQLite forbids `ADD COLUMN ... UNIQUE`, so kumb_no is
            // added plain and its uniqueness is enforced with an index
            // after the backfill (fresh installs get the inline UNIQUE
            // from createAll — the same guarantee, different mechanism).
            await customStatement(
              'ALTER TABLE sales ADD COLUMN kumb_no TEXT NULL',
            );
            await m.addColumn(sales, sales.receivedBy);
            await m.addColumn(sales, sales.paidBy);
            await m.addColumn(sales, sales.receiptTemplate);
            // Freeze the template on every historical sale. A NULL
            // template falls back to the business's CURRENT template in
            // effectiveTemplate(), so an old receipt would change
            // appearance if the business type or template changes later.
            // All pre-v4 sales were recorded under the standard template.
            await customStatement(
              "UPDATE sales SET receipt_template = 'standard' "
              "WHERE receipt_template IS NULL",
            );
            await m.createTable(counters);
            await m.createTable(paymentParties);
            await _backfillKumbNos();
            await customStatement(
              'CREATE UNIQUE INDEX IF NOT EXISTS sales_kumb_no_idx '
              'ON sales (kumb_no)',
            );
          }
          // v4 -> v5 (Na. reference): every sale gets its own opaque
          // `Na.` reference (UUID v4, UPPERCASE hyphenated hex). Only
          // ADDs + backfills — no rows are ever deleted by a migration,
          // and no other column is touched (paperWidth, receipt numbers,
          // kumbNo, totals and sale items are all preserved as-is).
          if (from < 5) {
            // SQLite forbids `ADD COLUMN ... UNIQUE`, so na_ref is
            // added plain and its uniqueness is enforced with an index
            // after the backfill (same pattern as kumb_no in v4).
            await customStatement(
              'ALTER TABLE sales ADD COLUMN na_ref TEXT NULL',
            );
            await _backfillNaRefs();
            await customStatement(
              'CREATE UNIQUE INDEX IF NOT EXISTS sales_na_ref_idx '
              'ON sales (na_ref)',
            );
          }
          if (from > schemaVersion) {
            throw UnsupportedError('Unknown database version $from');
          }
          // v5 -> v6 (Halmashauri receipt style): two ADD-only columns.
          //
          // BOTH the business and EVERY existing sale are backfilled with
          // the DEFAULT style JSON. The business needs it so it has a
          // starting style. The sales need it for a subtler reason: a NULL
          // sale style means "fall back to the business style at render
          // time", so editing the business style later would silently
          // rewrite every historical receipt — exactly the v3 -> v4
          // template bug. Freezing the default style on each old sale
          // makes history immutable from the moment of migration.
          if (from < 6) {
            await m.addColumn(businesses, businesses.receiptStyleJson);
            await m.addColumn(sales, sales.receiptStyleJson);
            await customStatement(
              'UPDATE businesses SET receipt_style_json = ? '
              'WHERE receipt_style_json IS NULL',
              [ReceiptStyle.halmashauriDefault().encode()],
            );
            await customStatement(
              'UPDATE sales SET receipt_style_json = ? '
              'WHERE receipt_style_json IS NULL',
              [ReceiptStyle.halmashauriDefault().encode()],
            );
          }
          // v6 -> v7 (frozen-style correction): the first v6 build left
          // sales NULL, which re-introduced the fallback hole above. Any
          // device that already ran it still has those NULL rows, so the
          // same backfill runs once more. Idempotent: it only touches
          // NULLs, never a style a sale already carries.
          if (from < 7) {
            await customStatement(
              'UPDATE sales SET receipt_style_json = ? '
              'WHERE receipt_style_json IS NULL',
              [ReceiptStyle.halmashauriDefault().encode()],
            );
          }
          // v7 -> v8 (Halmashauri Fast Mode): remember the last printer.
          // Two ADD-only nullable columns; NULL means "no printer saved",
          // and nothing is backfilled. The receipt-designer freeze will be
          // v9, kept separate on purpose.
          if (from < 8) {
            await m.addColumn(businesses, businesses.lastPrinterName);
            await m.addColumn(businesses, businesses.lastPrinterAddress);
          }
        },
      );

  /// Backfills `isDemo=true` for the sample set that existed before v3  /// (the Day 2 seed and `loadDemoData` had no flag). Two rules, in order:
  ///
  /// 1. If the business row is still flagged `isSample=1`, the whole
  ///    database IS the old sample set (Day 2 seed): every product,
  ///    customer, sale and template is demo, by definition.
  /// 2. Otherwise the user already registered (registration sets
  ///    `isSample=false`) but the old demo rows may still be there. Those
  ///    rows are recognised ONLY by the COMPLETE seed signature: all four
  ///    seed products (exact name + price + cost + category), both seed
  ///    customers (Walk-in, and Amina Juma on +255 700 000 001) AND all
  ///    three seed sales (receipts 0005/0006/0007 with their exact line
  ///    items). A partial match marks NOTHING — a real shop that happens
  ///    to sell "Sukari 1kg" at the same price must never be flagged demo.
  ///    When a seed product has duplicate rows (a real product added later
  ///    with the same name/price), only the EARLIEST-created row is the
  ///    demo one; later rows are real and stay `isDemo=false`.
  Future<void> _backfillDemoFlags() async {
    final businessRows = await select(businesses).get();
    if (businessRows.any((b) => b.isSample)) {
      await customStatement('UPDATE products SET is_demo = 1');
      await customStatement('UPDATE customers SET is_demo = 1');
      await customStatement('UPDATE sales SET is_demo = 1');
      await customStatement('UPDATE templates SET is_demo = 1');
      return;
    }

    final allProducts = await select(products).get();
    final allCustomers = await select(customers).get();
    final allSales = await select(sales).get();

    // All four seed products present (name + price + cost + category)?
    // Stock is deliberately NOT part of the signature: stock changes when
    // the demo sales are made or the user sells more.
    final seedProductIds = <int>[];
    for (final seed in _seedProducts) {
      final matches = allProducts
          .where(
            (p) =>
                p.name == seed.name &&
                p.priceMinor == seed.priceMinor &&
                p.costPriceMinor == seed.costPriceMinor &&
                p.category == seed.category,
          )
          .toList()
        ..sort((a, b) {
          final byDate = a.createdAt.compareTo(b.createdAt);
          return byDate != 0 ? byDate : a.id.compareTo(b.id);
        });
      if (matches.isEmpty) return; // partial signature: mark nothing.
      seedProductIds.add(matches.first.id);
    }

    final walkIn = allCustomers.where((c) => c.isWalkIn).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    final amina = allCustomers
        .where((c) => c.name == 'Amina Juma' && c.phone == '+255 700 000 001')
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    if (walkIn.isEmpty || amina.isEmpty) return; // partial: mark nothing.

    // All three seed sales present, with their exact line items?
    const seedSales = <String, (String, int, int)>{
      '0005': ('Sukari 1kg', 2, 280000),
      '0006': ('Mchele 5kg', 1, 1250000),
      '0007': ('Isinya Feeds 90kg', 1, 380000),
    };
    final seedSaleIds = <int>[];
    for (final entry in seedSales.entries) {
      final sale = allSales
          .where((s) => s.receiptNo == entry.key)
          .toList(growable: false);
      if (sale.length != 1) return; // partial: mark nothing.
      final items = await (select(saleItems)
            ..where((t) => t.saleId.equals(sale.first.id)))
          .get();
      final (itemName, itemQty, itemPrice) = entry.value;
      final matchesItems = items.length == 1 &&
          items.first.name == itemName &&
          items.first.qty == itemQty &&
          items.first.unitPriceMinor == itemPrice;
      if (!matchesItems) return; // partial: mark nothing.
      seedSaleIds.add(sale.first.id);
    }

    // Full signature confirmed: flag exactly those rows.
    for (final id in seedProductIds) {
      await (update(products)..where((t) => t.id.equals(id))).write(
        const ProductsCompanion(isDemo: Value(true)),
      );
    }
    for (final id in [walkIn.first.id, amina.first.id]) {
      await (update(customers)..where((t) => t.id.equals(id))).write(
        const CustomersCompanion(isDemo: Value(true)),
      );
    }
    for (final id in seedSaleIds) {
      await (update(sales)..where((t) => t.id.equals(id))).write(
        const SalesCompanion(isDemo: Value(true)),
      );
    }
  }

  /// v3 -> v4 backfill: every existing sale gets a Kumb. Na., assigned
  /// sequentially in id order starting at suffix 0 (first row by id →
  /// `...0000000000`, next → `...0000000001`, …), and the `counters` row
  /// is set to the count of existing sales (i.e. the next suffix to
  /// issue). Only ADDs + updates — no rows are ever deleted.
  Future<void> _backfillKumbNos() async {
    final existing = await (select(sales)
          ..orderBy([(s) => OrderingTerm(expression: s.id)]))
        .get();
    var suffix = 0;
    for (final sale in existing) {
      await (update(sales)..where((t) => t.id.equals(sale.id))).write(
        SalesCompanion(kumbNo: Value(formatKumbNo(suffix))),
      );
      suffix++;
    }
    await into(counters).insert(
      CountersCompanion.insert(id: const Value(1), nextSuffix: Value(suffix)),
      mode: InsertMode.insertOrReplace,
    );
  }

  /// v4 -> v5 backfill: every existing sale gets its own unique `Na.`
  /// reference (UUID v4), in id order. Only ADDs + updates — no rows
  /// are ever deleted, and no other column is touched.
  Future<void> _backfillNaRefs() async {
    final existing = await (select(sales)
          ..orderBy([(s) => OrderingTerm(expression: s.id)]))
        .get();
    for (final sale in existing) {
      await (update(sales)..where((t) => t.id.equals(sale.id))).write(
        SalesCompanion(naRef: Value(generateNaRef())),
      );
    }
  }

  /// Counts of demo-flagged rows, per table. Used by Settings → Data to
  /// show (and enable) the "Remove demo data" action only when demo rows
  /// actually exist.
  Future<DemoDataCounts> demoDataCounts() async {
    Future<int> countIsDemo(
      TableInfo<Table, dynamic> table,
      GeneratedColumn<bool> flag,
    ) async =>
        (await (selectOnly(table)
                  ..addColumns([flag.count()])
                  ..where(flag.equals(true)))
                .map((row) => row.read(flag.count()) ?? 0)
                .getSingle());
    return DemoDataCounts(
      products: await countIsDemo(products, products.isDemo),
      customers: await countIsDemo(customers, customers.isDemo),
      sales: await countIsDemo(sales, sales.isDemo),
      templates: await countIsDemo(templates, templates.isDemo),
    );
  }

  /// Deletes ONLY rows flagged `isDemo=true` — the sample set. Real records
  /// (`isDemo=false`) are never touched, and neither are the business row,
  /// categories, settings or audit log. Sale items of demo sales are
  /// deleted explicitly (the FK cascade would also do it, but explicit does
  /// not depend on FK enforcement). Returns what was deleted, for the
  /// confirmation/snackbar. Runs in one transaction: all-or-nothing.
  Future<DemoDataCounts> removeDemoData() async {
    return transaction(() async {
      final counts = await demoDataCounts();
      final demoSaleIds = await (selectOnly(sales)
            ..addColumns([sales.id])
            ..where(sales.isDemo.equals(true)))
          .map((row) => row.read(sales.id)!)
          .get();
      if (demoSaleIds.isNotEmpty) {
        await (delete(saleItems)
              ..where((t) => t.saleId.isIn(demoSaleIds)))
            .go();
      }
      await (delete(sales)..where((t) => t.isDemo.equals(true))).go();
      await (delete(products)..where((t) => t.isDemo.equals(true))).go();
      await (delete(customers)..where((t) => t.isDemo.equals(true))).go();
      await (delete(templates)..where((t) => t.isDemo.equals(true))).go();
      return counts;
    });
  }

  Future<Business?> getBusiness() async {
    final rows = await select(businesses).get();
    return rows.isEmpty ? null : rows.first;
  }

  /// First-run setup for a NEW install: creates an EMPTY business row (the
  /// registration form fills it in) and the editable starter categories.
  /// It inserts NO sample products, customers or sales — a new business
  /// starts with zero everything. Existing installs are untouched.
  Future<void> ensureSeeded() async {
    final existing = await select(businesses).get();
    if (existing.isEmpty) {
      await into(businesses).insert(
        BusinessesCompanion.insert(
          name: '',
          currency: const Value('TSH'),
          country: const Value('TZ'),
          taxRatePercent: const Value(18),
          isSample: const Value(false),
          setupComplete: const Value(false),
          // A fresh install prints the shipped Halmashauri look until the
          // user customises it (Settings -> Receipt style).
          receiptStyleJson:
              Value(ReceiptStyle.halmashauriDefault().encode()),
        ),
      );
    }
    final categoryCount =
        await (selectOnly(categories)..addColumns([categories.id.count()]))
            .map((row) => row.read(categories.id.count()) ?? 0)
            .getSingle();
    if (categoryCount == 0) {
      for (final (name, icon, kind) in _defaultCategories) {
        await into(categories).insert(
          CategoriesCompanion.insert(
            name: name,
            iconKey: Value(icon),
            kind: Value(kind),
          ),
        );
      }
    }
  }

  /// Explicit demo/developer option (Settings → Data → "Load demo data").
  /// SAFE VARIANT: loads the old sample set ONLY into an empty database —
  /// it refuses when any product or sale already exists, and it never
  /// touches the business row (a real business is never overwritten).
  /// Returns true when the demo data was loaded.
  Future<bool> loadDemoData() async {
    final productCount =
        await (selectOnly(products)..addColumns([products.id.count()]))
            .map((row) => row.read(products.id.count()) ?? 0)
            .getSingle();
    final saleCount =
        await (selectOnly(sales)..addColumns([sales.id.count()]))
            .map((row) => row.read(sales.id.count()) ?? 0)
            .getSingle();
    if (productCount > 0 || saleCount > 0) return false;

    await transaction(() async {
      final categoryIds = <String, int>{};
      for (final row in await select(categories).get()) {
        categoryIds[row.name] = row.id;
      }
      final productIds = <String, int>{};
      for (final seed in _seedProducts) {
        final id = await into(products).insert(
          ProductsCompanion.insert(
            name: seed.name,
            priceMinor: seed.priceMinor,
            costPriceMinor: Value(seed.costPriceMinor),
            stock: Value(seed.stock),
            lowStockThreshold: const Value(5),
            category: Value(seed.category),
            categoryId: categoryIds[seed.category] == null
                ? const Value.absent()
                : Value(categoryIds[seed.category]),
            // v3: every demo row is flagged, so "Remove demo data" can
            // delete exactly this set and never a real record.
            isDemo: const Value(true),
          ),
        );
        productIds[seed.name] = id;
      }

      final walkInId = await into(customers).insert(
        CustomersCompanion.insert(
          name: 'Walk-in',
          isWalkIn: const Value(true),
          isDemo: const Value(true),
        ),
      );
      await into(customers).insert(
        CustomersCompanion.insert(
          name: 'Amina Juma',
          phone: const Value('+255 700 000 001'),
          isDemo: const Value(true),
        ),
      );

      // Historical sample sales (stock already reflects these sales).
      final now = DateTime.now();
      final day = DateTime(now.year, now.month, now.day);
      await _insertSeedSale(
        receiptNo: '0005',
        date: day.add(const Duration(hours: 8, minutes: 58)),
        customerId: walkInId,
        items: [
          (productIds['Sukari 1kg']!, 'Sukari 1kg', 2, 280000),
        ],
        paymentMethod: 'cash',
      );
      await _insertSeedSale(
        receiptNo: '0006',
        date: day.add(const Duration(hours: 9, minutes: 15)),
        customerId: walkInId,
        items: [
          (productIds['Mchele 5kg']!, 'Mchele 5kg', 1, 1250000),
        ],
        paymentMethod: 'mpesa',
      );
      await _insertSeedSale(
        receiptNo: '0007',
        date: day.add(const Duration(hours: 9, minutes: 42)),
        customerId: walkInId,
        items: [
          (productIds['Isinya Feeds 90kg']!, 'Isinya Feeds 90kg', 1, 380000),
        ],
        paymentMethod: 'cash',
      );
    });
    return true;
  }

  Future<void> _insertSeedSale({
    required String receiptNo,
    required DateTime date,
    required int customerId,
    required List<(int, String, int, int)> items,
    required String paymentMethod,
  }) async {
    var subtotal = 0;
    for (final (_, _, qty, unit) in items) {
      subtotal += qty * unit;
    }
    final tax = (subtotal * 18 + 50) ~/ 100;
    final total = subtotal + tax;
    final saleId = await into(sales).insert(
      SalesCompanion.insert(
        receiptNo: receiptNo,
        date: date,
        customerId: Value(customerId),
        subtotalMinor: subtotal,
        taxRatePercent: 18,
        taxAmountMinor: tax,
        totalMinor: total,
        paymentMethod: paymentMethod,
        amountTenderedMinor: total,
        // Seed sales were recorded under the standard template — freeze
        // it, like recordSale does, so they never follow a later
        // business type/template change.
        receiptTemplate: const Value('standard'),
        // v6/v7: every sale carries a frozen style — never NULL, because
        // NULL falls back to the live business style. Demo sales are
        // standard-template rows that ignore the style, but the value is
        // still written explicitly.
        receiptStyleJson:
            Value(ReceiptStyle.halmashauriDefault().encode()),
        // v5: every sale row carries its own frozen Na. reference.
        naRef: Value(generateNaRef()),
        // v3: seed sales are demo rows (see loadDemoData).
        isDemo: const Value(true),
      ),
    );
    for (final (productId, name, qty, unit) in items) {
      await into(saleItems).insert(
        SaleItemsCompanion.insert(
          saleId: saleId,
          productId: Value(productId),
          name: name,
          qty: qty,
          unitPriceMinor: unit,
          lineTotalMinor: qty * unit,
        ),
      );
    }
  }
}

/// Counts of demo-flagged rows, returned by [AppDatabase.demoDataCounts]
/// and [AppDatabase.removeDemoData].
class DemoDataCounts {
  final int products;
  final int customers;
  final int sales;
  final int templates;

  const DemoDataCounts({
    this.products = 0,
    this.customers = 0,
    this.sales = 0,
    this.templates = 0,
  });

  int get total => products + customers + sales + templates;
}

class _SeedProduct {
  final String name;
  final int priceMinor;
  final int costPriceMinor;
  final int stock;
  final String category;

  const _SeedProduct(
    this.name,
    this.priceMinor,
    this.costPriceMinor,
    this.stock,
    this.category,
  );
}

/// Starter categories (name, iconKey, kind). Editable and deletable in the
/// app — they are a starting point, never a fixed list.
const _defaultCategories = <(String, String, String)>[
  ('General', 'tag', 'both'),
  ('Food', 'restaurant', 'product'),
  ('Feeds', 'inventory', 'product'),
  ('Household', 'home', 'product'),
  ('Salon', 'scissors', 'service'),
  ('Repair', 'wrench', 'service'),
  ('Transport', 'car', 'service'),
];

/// Sample catalogue (prices in minor units). Cost is ~70% of price so the
/// dashboard can show an honest "estimated profit".
const _seedProducts = <_SeedProduct>[
  _SeedProduct('Isinya Feeds 90kg', 380000, 266000, 12, 'Feeds'),
  _SeedProduct('Mchele 5kg', 1250000, 875000, 4, 'Food'),
  _SeedProduct('Sukari 1kg', 280000, 196000, 2, 'Food'),
  _SeedProduct('Mafuta 1L', 850000, 595000, 20, 'Household'),
];
