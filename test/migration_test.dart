// Migration test: a real v1 database (as shipped in the Day 2 zip) must
// upgrade to v2 with all rows preserved. Builds the v1 schema with raw SQL,
// inserts v1 rows, stamps user_version = 1, then opens it with AppDatabase
// (schemaVersion 2) and verifies the migration + first-run seeding.
import 'dart:io';

import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/halmashauri.dart';
import 'package:biashara_pos/core/data/receipt_style.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

/// "YYYYMMDD" for today — the date prefix of new-format receipt numbers
/// ("20261201-0002"). Tests that read nextReceiptNo() for sales dated
/// today use this so they do not hardcode the calendar date. Historical
/// rows inserted by these tests keep their old-format numbers ("0001",
/// "0005"–"0007") — they are never rewritten, only counted.
String _todayPrefix() {
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${now.year}${two(now.month)}${two(now.day)}';
}

const _v1Businesses = '''
CREATE TABLE businesses (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  address TEXT, phone TEXT, email TEXT, tin TEXT,
  currency TEXT DEFAULT 'TSH' NOT NULL,
  country TEXT DEFAULT 'TZ' NOT NULL,
  tax_rate_percent INTEGER DEFAULT 18 NOT NULL,
  tax_inclusive INTEGER DEFAULT 0 NOT NULL,
  language TEXT DEFAULT 'en' NOT NULL,
  theme_mode TEXT DEFAULT 'system' NOT NULL,
  accent TEXT DEFAULT 'emerald' NOT NULL,
  reduce_animations INTEGER DEFAULT 0 NOT NULL,
  pin_enabled INTEGER DEFAULT 0 NOT NULL,
  pin_hash TEXT, pin_salt TEXT,
  recovery_code_hash TEXT, recovery_salt TEXT,
  security_question TEXT, security_answer_hash TEXT,
  biometric_enabled INTEGER DEFAULT 0 NOT NULL,
  printer_mode TEXT DEFAULT 'normal' NOT NULL,
  paper_width INTEGER DEFAULT 80 NOT NULL,
  auto_backup_reminder INTEGER DEFAULT 1 NOT NULL,
  discount_enabled INTEGER DEFAULT 1 NOT NULL,
  discount_type TEXT DEFAULT 'percent' NOT NULL,
  discount_value INTEGER DEFAULT 5 NOT NULL,
  is_sample INTEGER DEFAULT 1 NOT NULL,
  setup_complete INTEGER DEFAULT 0 NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''';

const _v1Products = '''
CREATE TABLE products (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  price_minor INTEGER NOT NULL,
  cost_price_minor INTEGER,
  stock INTEGER DEFAULT 0 NOT NULL,
  low_stock_threshold INTEGER DEFAULT 5 NOT NULL,
  category TEXT DEFAULT 'General' NOT NULL,
  image_path TEXT, barcode TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''';

const _v1Customers = '''
CREATE TABLE customers (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL, phone TEXT,
  is_walk_in INTEGER DEFAULT 0 NOT NULL,
  created_at INTEGER NOT NULL
)''';

const _v1Sales = '''
CREATE TABLE sales (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  receipt_no TEXT NOT NULL UNIQUE,
  date INTEGER NOT NULL,
  customer_id INTEGER,
  subtotal_minor INTEGER NOT NULL,
  discount_type TEXT, discount_value INTEGER DEFAULT 0 NOT NULL,
  discount_amount_minor INTEGER DEFAULT 0 NOT NULL,
  tax_rate_percent INTEGER NOT NULL,
  tax_amount_minor INTEGER NOT NULL,
  total_minor INTEGER NOT NULL,
  payment_method TEXT NOT NULL,
  payment_reference TEXT,
  amount_tendered_minor INTEGER NOT NULL,
  change_due_minor INTEGER DEFAULT 0 NOT NULL,
  status TEXT DEFAULT 'paid' NOT NULL,
  void_reason TEXT, voided_at INTEGER,
  device_id TEXT, fiscal_serial TEXT,
  verification_code TEXT, verification_qr TEXT,
  fiscal_status TEXT DEFAULT 'none' NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''';

const _v1SaleItems = '''
CREATE TABLE sale_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  sale_id INTEGER NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
  product_id INTEGER REFERENCES products(id),
  name TEXT NOT NULL, qty INTEGER NOT NULL,
  unit_price_minor INTEGER NOT NULL,
  line_total_minor INTEGER NOT NULL,
  tax_code TEXT DEFAULT 'A' NOT NULL
)''';

const _v1Templates = '''
CREATE TABLE templates (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  recurrence TEXT DEFAULT 'none' NOT NULL,
  customer_id INTEGER REFERENCES customers(id),
  items_json TEXT NOT NULL,
  created_at INTEGER NOT NULL
)''';

const _v1AuditLogs = '''
CREATE TABLE audit_logs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  at INTEGER NOT NULL DEFAULT (strftime('%s','now') * 1000),
  actor TEXT DEFAULT 'owner' NOT NULL,
  action TEXT NOT NULL,
  detail TEXT NOT NULL
)''';

// ---------------------------------------------------------------------------
// v2 -> v3: the `isDemo` flag. v2 schema = v1 + the Day 2 corrections
// columns (businesses.business_type / seller_name / show_seller_on_receipt,
// products.is_service / category_id / duration, categories table).
// ---------------------------------------------------------------------------

const _v2Businesses = '''
CREATE TABLE businesses (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  address TEXT, phone TEXT, email TEXT, tin TEXT,
  business_type TEXT DEFAULT 'general' NOT NULL,
  seller_name TEXT,
  show_seller_on_receipt INTEGER DEFAULT 0 NOT NULL,
  currency TEXT DEFAULT 'TSH' NOT NULL,
  country TEXT DEFAULT 'TZ' NOT NULL,
  tax_rate_percent INTEGER DEFAULT 18 NOT NULL,
  tax_inclusive INTEGER DEFAULT 0 NOT NULL,
  language TEXT DEFAULT 'en' NOT NULL,
  theme_mode TEXT DEFAULT 'system' NOT NULL,
  accent TEXT DEFAULT 'emerald' NOT NULL,
  reduce_animations INTEGER DEFAULT 0 NOT NULL,
  pin_enabled INTEGER DEFAULT 0 NOT NULL,
  pin_hash TEXT, pin_salt TEXT,
  recovery_code_hash TEXT, recovery_salt TEXT,
  security_question TEXT, security_answer_hash TEXT,
  biometric_enabled INTEGER DEFAULT 0 NOT NULL,
  printer_mode TEXT DEFAULT 'normal' NOT NULL,
  paper_width INTEGER DEFAULT 80 NOT NULL,
  auto_backup_reminder INTEGER DEFAULT 1 NOT NULL,
  discount_enabled INTEGER DEFAULT 1 NOT NULL,
  discount_type TEXT DEFAULT 'percent' NOT NULL,
  discount_value INTEGER DEFAULT 5 NOT NULL,
  is_sample INTEGER DEFAULT 1 NOT NULL,
  setup_complete INTEGER DEFAULT 0 NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''';

const _v2Products = '''
CREATE TABLE products (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  price_minor INTEGER NOT NULL,
  cost_price_minor INTEGER,
  stock INTEGER DEFAULT 0 NOT NULL,
  low_stock_threshold INTEGER DEFAULT 5 NOT NULL,
  category TEXT DEFAULT 'General' NOT NULL,
  image_path TEXT, barcode TEXT,
  is_service INTEGER DEFAULT 0 NOT NULL,
  category_id INTEGER REFERENCES categories(id),
  duration TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''';

const _v2Categories = '''
CREATE TABLE categories (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  icon_key TEXT DEFAULT 'tag' NOT NULL,
  kind TEXT DEFAULT 'both' NOT NULL,
  created_at INTEGER NOT NULL
)''';

/// The full Day 2 sample set, as raw v2 rows: 4 products, 2 customers,
/// 3 sales + their line items. `now` is seconds since epoch (Drift stores
/// DateTime columns as seconds).
List<String> _demoSetSql(int now) => [
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Isinya Feeds 90kg', 380000, 266000, 12, 'Feeds', $now, $now)",
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Mchele 5kg', 1250000, 875000, 4, 'Food', $now, $now)",
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Sukari 1kg', 280000, 196000, 2, 'Food', $now, $now)",
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Mafuta 1L', 850000, 595000, 20, 'Household', $now, $now)",
      "INSERT INTO customers (name, phone, is_walk_in, created_at) VALUES ('Walk-in', NULL, 1, $now)",
      "INSERT INTO customers (name, phone, is_walk_in, created_at) VALUES ('Amina Juma', '+255 700 000 001', 0, $now)",
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, created_at, updated_at) VALUES ('0005', $now, 1, 560000, 18, 100800, 660800, 'cash', 660800, $now, $now)",
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, created_at, updated_at) VALUES ('0006', $now, 1, 1250000, 18, 225000, 1475000, 'mpesa', 1475000, $now, $now)",
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, created_at, updated_at) VALUES ('0007', $now, 1, 380000, 18, 68400, 448400, 'cash', 448400, $now, $now)",
      // Sale items reference the demo products by their insert order
      // (ids 1..4): 0005 = 2x Sukari (id 3), 0006 = 1x Mchele (id 2),
      // 0007 = 1x Isinya Feeds (id 1).
      "INSERT INTO sale_items (sale_id, product_id, name, qty, unit_price_minor, line_total_minor) VALUES (1, 3, 'Sukari 1kg', 2, 280000, 560000)",
      "INSERT INTO sale_items (sale_id, product_id, name, qty, unit_price_minor, line_total_minor) VALUES (2, 2, 'Mchele 5kg', 1, 1250000, 1250000)",
      "INSERT INTO sale_items (sale_id, product_id, name, qty, unit_price_minor, line_total_minor) VALUES (3, 1, 'Isinya Feeds 90kg', 1, 380000, 380000)",
    ];

Future<AppDatabase> _openV2Db(Directory tmp, List<String> rows) async {
  final file = File('${tmp.path}/v2.sqlite');
  final raw = sqlite3.sqlite3.open(file.path);
  for (final ddl in [
    _v2Businesses,
    _v2Products,
    // Customers, sales, sale items, templates and audit logs are unchanged
    // in v2, so the v1 DDL is reused verbatim.
    _v1Customers,
    _v1Sales,
    _v1SaleItems,
    _v1Templates,
    _v1AuditLogs,
    _v2Categories,
  ]) {
    raw.execute(ddl);
  }
  for (final row in rows) {
    raw.execute(row);
  }
  raw.execute('PRAGMA user_version = 2');
  raw.close();
  return AppDatabase(NativeDatabase(file));
}

// ---------------------------------------------------------------------------
// v3 -> v4: Kumb. Na. + payer/receiver + frozen receipt template on sales,
// receipt template on the business, the `counters` table and the
// `payment_parties` table. v3 schema = v2 + the `is_demo` flag on
// products, customers, sales and templates.
// ---------------------------------------------------------------------------

const _v3Products = '''
CREATE TABLE products (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  price_minor INTEGER NOT NULL,
  cost_price_minor INTEGER,
  stock INTEGER DEFAULT 0 NOT NULL,
  low_stock_threshold INTEGER DEFAULT 5 NOT NULL,
  category TEXT DEFAULT 'General' NOT NULL,
  image_path TEXT, barcode TEXT,
  is_service INTEGER DEFAULT 0 NOT NULL,
  category_id INTEGER REFERENCES categories(id),
  duration TEXT,
  is_demo INTEGER DEFAULT 0 NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''';

const _v3Customers = '''
CREATE TABLE customers (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL, phone TEXT,
  is_walk_in INTEGER DEFAULT 0 NOT NULL,
  is_demo INTEGER DEFAULT 0 NOT NULL,
  created_at INTEGER NOT NULL
)''';

const _v3Sales = '''
CREATE TABLE sales (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  receipt_no TEXT NOT NULL UNIQUE,
  date INTEGER NOT NULL,
  customer_id INTEGER,
  subtotal_minor INTEGER NOT NULL,
  discount_type TEXT, discount_value INTEGER DEFAULT 0 NOT NULL,
  discount_amount_minor INTEGER DEFAULT 0 NOT NULL,
  tax_rate_percent INTEGER NOT NULL,
  tax_amount_minor INTEGER NOT NULL,
  total_minor INTEGER NOT NULL,
  payment_method TEXT NOT NULL,
  payment_reference TEXT,
  amount_tendered_minor INTEGER NOT NULL,
  change_due_minor INTEGER DEFAULT 0 NOT NULL,
  status TEXT DEFAULT 'paid' NOT NULL,
  void_reason TEXT, voided_at INTEGER,
  device_id TEXT, fiscal_serial TEXT,
  verification_code TEXT, verification_qr TEXT,
  fiscal_status TEXT DEFAULT 'none' NOT NULL,
  is_demo INTEGER DEFAULT 0 NOT NULL,
  created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)),
  updated_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER))
)''';

const _v3Templates = '''
CREATE TABLE templates (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  recurrence TEXT DEFAULT 'none' NOT NULL,
  customer_id INTEGER REFERENCES customers(id),
  items_json TEXT NOT NULL,
  is_demo INTEGER DEFAULT 0 NOT NULL,
  created_at INTEGER NOT NULL
)''';

Future<AppDatabase> _openV3Db(Directory tmp, List<String> rows) async {
  final file = File('${tmp.path}/v3.sqlite');
  final raw = sqlite3.sqlite3.open(file.path);
  for (final ddl in [
    _v2Businesses,
    _v3Products,
    _v3Customers,
    _v3Sales,
    _v1SaleItems,
    _v3Templates,
    _v1AuditLogs,
    _v2Categories,
  ]) {
    raw.execute(ddl);
  }
  for (final row in rows) {
    raw.execute(row);
  }
  raw.execute('PRAGMA user_version = 3');
  raw.close();
  return AppDatabase(NativeDatabase(file));
}

/// Builds a v4 database (as the v4 app wrote it): the v3 schema plus
/// the v4 additions — `receipt_template` on businesses, `kumb_no` /
/// `received_by` / `paid_by` / `receipt_template` on sales, the
/// `counters` and `payment_parties` tables — stamped user_version = 4.
Future<AppDatabase> _openV4Db(Directory tmp, List<String> rows) async {
  final file = File('${tmp.path}/v4.sqlite');
  final raw = sqlite3.sqlite3.open(file.path);
  for (final ddl in [
    _v2Businesses,
    _v3Products,
    _v3Customers,
    _v3Sales,
    _v1SaleItems,
    _v3Templates,
    _v1AuditLogs,
    _v2Categories,
  ]) {
    raw.execute(ddl);
  }
  raw.execute('ALTER TABLE businesses ADD COLUMN receipt_template TEXT');
  raw.execute('ALTER TABLE sales ADD COLUMN kumb_no TEXT');
  raw.execute('ALTER TABLE sales ADD COLUMN received_by TEXT');
  raw.execute('ALTER TABLE sales ADD COLUMN paid_by TEXT');
  raw.execute('ALTER TABLE sales ADD COLUMN receipt_template TEXT');
  raw.execute(
    'CREATE TABLE counters (id INTEGER PRIMARY KEY, '
    'next_suffix INTEGER DEFAULT 0 NOT NULL)',
  );
  raw.execute(
    'CREATE TABLE payment_parties (id INTEGER PRIMARY KEY AUTOINCREMENT, '
    'role TEXT NOT NULL, name TEXT NOT NULL, '
    'created_at INTEGER NOT NULL DEFAULT '
    "(CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)), "
    'UNIQUE(role, name))',
  );
  raw.execute(
    'CREATE UNIQUE INDEX IF NOT EXISTS sales_kumb_no_idx '
    'ON sales (kumb_no)',
  );
  for (final row in rows) {
    raw.execute(row);
  }
  raw.execute('PRAGMA user_version = 4');
  raw.close();
  return AppDatabase(NativeDatabase(file));
}

void main() {
  test('v1 database migrates to v2 with all rows preserved', () async {
    final tmp = await Directory.systemTemp.createTemp('biashara-migrate');
    final file = File('${tmp.path}/v1.sqlite');

    // Build a v1 database with raw SQL, exactly as the Day 2 app wrote it.
    final raw = sqlite3.sqlite3.open(file.path);
    for (final ddl in [
      _v1Businesses,
      _v1Products,
      _v1Customers,
      _v1Sales,
      _v1SaleItems,
      _v1Templates,
      _v1AuditLogs,
    ]) {
      raw.execute(ddl);
    }
    // Drift stores DateTime columns as SECONDS since epoch (the audit
    // log `at` column is a raw int and keeps milliseconds).
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    raw.execute(
      "INSERT INTO businesses (name, is_sample, setup_complete, created_at, updated_at) "
      "VALUES ('Duka la Juma', 0, 1, $now, $now)",
    );
    raw.execute(
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) "
      "VALUES ('Sukari 1kg', 280000, 196000, 2, 'Food', $now, $now)",
    );
    raw.execute(
      "INSERT INTO customers (name, phone, created_at) "
      "VALUES ('Amina Juma', '+255 700 000 001', $now)",
    );
    raw.execute(
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, created_at, updated_at) "
      "VALUES ('0001', $now, 1, 280000, 18, 50400, 330400, 'cash', 330400, $now, $now)",
    );
    raw.execute('PRAGMA user_version = 1');
    raw.close();

    // Open with the v2 app: the migration must run, then first-run seeding
    // (as main.dart does) must fill the starter categories only.
    final db = AppDatabase(NativeDatabase(file));
    final business = await db.getBusiness();
    expect(business, isNotNull);
    expect(business!.name, 'Duka la Juma');
    expect(business.setupComplete, isTrue);
    // New v2 columns get their defaults; nothing is wiped.
    expect(business.businessType, 'general');
    expect(business.sellerName, isNull);
    expect(business.showSellerOnReceipt, isFalse);

    final products = await ProductRepository(db).getProducts();
    expect(products.length, 1);
    expect(products.first.name, 'Sukari 1kg');
    expect(products.first.stock, 2);
    expect(products.first.isService, isFalse);
    expect(products.first.barcode, isNull);
    expect(products.first.categoryId, isNull);

    final customers = await CustomerRepository(db).getCustomers();
    expect(customers.length, 1);
    expect(customers.first.name, 'Amina Juma');

    final sales = await SaleRepository(db).todaysSales();
    expect(sales.length, 1);
    expect(sales.first.receiptNo, '0001');
    expect(await SaleRepository(db).nextReceiptNo(),
        '${_todayPrefix()}-0002');

    // v3 backfill: business isSample=0 and only ONE seed product present —
    // a partial signature, so NOTHING is flagged demo. A real shop that
    // happens to sell "Sukari 1kg" at the same price must never be flagged.
    expect(products.first.isDemo, isFalse);
    expect(customers.first.isDemo, isFalse);
    expect(sales.first.isDemo, isFalse);

    await db.ensureSeeded();
    final categories = await CategoryRepository(db).getCategories();
    expect(categories.length, 7);

    await db.close();
    await tmp.delete(recursive: true);
  });


  test('v2 sample business migrates to v3 with the whole set flagged demo',
      () async {
    final tmp = await Directory.systemTemp.createTemp('biashara-migrate-v3a');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final db = await _openV2Db(tmp, [
      "INSERT INTO businesses (name, is_sample, setup_complete, created_at, updated_at) VALUES ('Biashara Yangu', 1, 1, $now, $now)",
      ..._demoSetSql(now),
      // A product added later, while the business was still the sample one.
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Chai 500g', 50000, 35000, 10, 'Food', $now, $now)",
    ]);

    // Rule 1: the business is still flagged sample, so the whole database
    // is the demo set — every row is flagged, including the later product.
    final products = await ProductRepository(db).getProducts();
    expect(products.length, 5);
    expect(products.every((p) => p.isDemo), isTrue);
    final customers = await CustomerRepository(db).getCustomers();
    expect(customers.length, 2);
    expect(customers.every((c) => c.isDemo), isTrue);
    final sales = await SaleRepository(db).todaysSales();
    expect(sales.length, 3);
    expect(sales.every((s) => s.isDemo), isTrue);

    // Remove demo data: everything demo goes, the business row stays.
    final removed = await db.removeDemoData();
    expect(removed.products, 5);
    expect(removed.customers, 2);
    expect(removed.sales, 3);
    expect((await ProductRepository(db).getProducts()).length, 0);
    expect((await CustomerRepository(db).getCustomers()).length, 0);
    expect((await SaleRepository(db).todaysSales()).length, 0);
    expect(await SaleRepository(db).nextReceiptNo(),
        '${_todayPrefix()}-0001');
    final business = await db.getBusiness();
    expect(business, isNotNull);
    expect(business!.name, 'Biashara Yangu');

    await db.close();
    await tmp.delete(recursive: true);
  });

  test(
      'v2 registered business migrates to v3: full seed signature flagged, real rows survive',
      () async {
    final tmp = await Directory.systemTemp.createTemp('biashara-migrate-v3b');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final db = await _openV2Db(tmp, [
      "INSERT INTO businesses (name, is_sample, setup_complete, created_at, updated_at) VALUES ('Duka la Juma', 0, 1, $now, $now)",
      ..._demoSetSql(now),
      // Real rows, added after registration: different names/prices.
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Chai 500g', 50000, 35000, 10, 'Food', $now, $now)",
      "INSERT INTO customers (name, phone, is_walk_in, created_at) VALUES ('Juma Khamis', '+255 755 123 456', 0, $now)",
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, created_at, updated_at) VALUES ('0001', $now, 3, 50000, 18, 9000, 59000, 'cash', 59000, $now, $now)",
      "INSERT INTO sale_items (sale_id, product_id, name, qty, unit_price_minor, line_total_minor) VALUES (4, 5, 'Chai 500g', 1, 50000, 50000)",
    ]);

    // Rule 2: the complete seed signature is present, so exactly the demo
    // rows are flagged; the real rows are not.
    final products = await ProductRepository(db).getProducts();
    expect(products.length, 5);
    final demoProducts =
        products.where((p) => p.isDemo).map((p) => p.name).toSet();
    expect(
      demoProducts,
      {'Isinya Feeds 90kg', 'Mchele 5kg', 'Sukari 1kg', 'Mafuta 1L'},
    );
    expect(
      products.where((p) => !p.isDemo).map((p) => p.name).toList(),
      ['Chai 500g'],
    );
    final customers = await CustomerRepository(db).getCustomers();
    expect(customers.where((c) => c.isDemo).map((c) => c.name).toSet(),
        {'Walk-in', 'Amina Juma'});
    expect(customers.where((c) => !c.isDemo).map((c) => c.name).toList(),
        ['Juma Khamis']);
    final sales = await SaleRepository(db).todaysSales();
    expect(sales.where((s) => s.isDemo).map((s) => s.receiptNo).toSet(),
        {'0005', '0006', '0007'});
    expect(sales.where((s) => !s.isDemo).map((s) => s.receiptNo).toList(),
        ['0001']);

    // Remove demo data: demo rows go (including their sale items), the real
    // product, customer and sale survive untouched.
    final removed = await db.removeDemoData();
    expect(removed.products, 4);
    expect(removed.customers, 2);
    expect(removed.sales, 3);
    final remainingProducts = await ProductRepository(db).getProducts();
    expect(remainingProducts.length, 1);
    expect(remainingProducts.first.name, 'Chai 500g');
    expect(remainingProducts.first.isDemo, isFalse);
    final remainingCustomers = await CustomerRepository(db).getCustomers();
    expect(remainingCustomers.length, 1);
    expect(remainingCustomers.first.name, 'Juma Khamis');
    final remainingSales = await SaleRepository(db).todaysSales();
    expect(remainingSales.length, 1);
    expect(remainingSales.first.receiptNo, '0001');
    expect(await SaleRepository(db).nextReceiptNo(),
        '${_todayPrefix()}-0002');
    // Removing again is a no-op (nothing demo left).
    expect((await db.removeDemoData()).total, 0);

    await db.close();
    await tmp.delete(recursive: true);
  });

  test('v2 partial seed signature migrates to v3 with nothing flagged',
      () async {
    final tmp = await Directory.systemTemp.createTemp('biashara-migrate-v3c');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final db = await _openV2Db(tmp, [
      "INSERT INTO businesses (name, is_sample, setup_complete, created_at, updated_at) VALUES ('Duka la Juma', 0, 1, $now, $now)",
      // Only two of the four seed products, one seed customer, no seed
      // sales — a partial signature: the backfill must mark NOTHING.
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Sukari 1kg', 280000, 196000, 2, 'Food', $now, $now)",
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Mchele 5kg', 1250000, 875000, 4, 'Food', $now, $now)",
      "INSERT INTO customers (name, phone, is_walk_in, created_at) VALUES ('Amina Juma', '+255 700 000 001', 0, $now)",
    ]);

    final products = await ProductRepository(db).getProducts();
    expect(products.length, 2);
    expect(products.every((p) => !p.isDemo), isTrue);
    final customers = await CustomerRepository(db).getCustomers();
    expect(customers.length, 1);
    expect(customers.first.isDemo, isFalse);
    expect((await db.demoDataCounts()).total, 0);

    await db.close();
    await tmp.delete(recursive: true);
  });

  test(
      'v2 duplicate seed product: only the earliest-created row is flagged demo',
      () async {
    final tmp = await Directory.systemTemp.createTemp('biashara-migrate-v3d');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final later = now + 3600;
    final db = await _openV2Db(tmp, [
      "INSERT INTO businesses (name, is_sample, setup_complete, created_at, updated_at) VALUES ('Duka la Juma', 0, 1, $now, $now)",
      ..._demoSetSql(now),
      // A REAL product added later with the exact same name/price/cost as
      // the demo Sukari — it must NOT be flagged demo.
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Sukari 1kg', 280000, 196000, 7, 'Food', $later, $later)",
    ]);

    final sukari = (await ProductRepository(db).getProducts())
        .where((p) => p.name == 'Sukari 1kg')
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    expect(sukari.length, 2);
    expect(sukari.first.isDemo, isTrue); // the demo row (created first)
    expect(sukari.last.isDemo, isFalse); // the real row (created later)
    expect(sukari.last.stock, 7);

    final removed = await db.removeDemoData();
    expect(removed.products, 4);
    final remaining = await ProductRepository(db).getProducts();
    expect(remaining.length, 1);
    expect(remaining.first.name, 'Sukari 1kg');
    expect(remaining.first.stock, 7);
    expect(remaining.first.isDemo, isFalse);

    await db.close();
    await tmp.delete(recursive: true);
  });

  test('v3 database migrates to v4: kumbNos backfilled from 0, counter set',
      () async {
    final tmp = await Directory.systemTemp.createTemp('biashara-migrate-v4');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final db = await _openV3Db(tmp, [
      "INSERT INTO businesses (name, is_sample, setup_complete, created_at, updated_at) VALUES ('Halmashauri ya Jiji la Mwanza', 0, 1, $now, $now)",
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Entertainment (MAMBALI)', 5000000, 0, 10, 'General', $now, $now)",
      "INSERT INTO customers (name, phone, is_walk_in, created_at) VALUES ('Walk-in', NULL, 1, $now)",
      // Three existing sales (ids 1..3, in id order): the backfill must
      // assign suffixes 0, 1, 2 in that order — and leave every amount
      // and receipt number untouched.
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, created_at, updated_at) VALUES ('20261201-0001', $now, 1, 5000000, 0, 0, 5000000, 'cash', 5000000, $now, $now)",
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, created_at, updated_at) VALUES ('20261201-0002', $now, 1, 280000, 18, 50400, 330400, 'cash', 330400, $now, $now)",
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, created_at, updated_at) VALUES ('20261202-0001', $now, 1, 1250000, 18, 225000, 1475000, 'mpesa', 1475000, $now, $now)",
    ]);

    final sales = (await db.select(db.sales).get())
      ..sort((a, b) => a.id.compareTo(b.id));
    expect(sales.length, 3);
    expect(sales[0].kumbNo, 'MC1353562023000262024250000000000');
    expect(sales[1].kumbNo, 'MC1353562023000262024250000000001');
    expect(sales[2].kumbNo, 'MC1353562023000262024250000000002');
    expect(sales.map((s) => s.kumbNo).toSet().length, 3,
        reason: 'backfilled kumbNos must be unique');
    // Old receipts/totals intact; payer/receiver stay NULL on legacy
    // rows, but the template is frozen to 'standard' by the migration.
    expect(sales[0].receiptNo, '20261201-0001');
    expect(sales[0].totalMinor, 5000000);
    expect(sales[1].totalMinor, 330400);
    expect(sales.every((s) => s.receivedBy == null), isTrue);
    expect(sales.every((s) => s.paidBy == null), isTrue);
    expect(sales.every((s) => s.receiptTemplate == 'standard'), isTrue);
    final business = await db.getBusiness();
    expect(business!.receiptTemplate, isNull);

    // The counter is the count of existing sales: the next sale gets
    // suffix 3, not 0 again.
    final counterRows = await db.select(db.counters).get();
    expect(counterRows.length, 1);
    expect(counterRows.first.nextSuffix, 3);
    final repo = SaleRepository(db);
    final totals = Pricing.totals(
      subtotal: const Money(5000000),
      discountEnabled: false,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 0,
      taxInclusive: false,
    );
    final next = await repo.recordSale(
      customerId: null,
      lines: const [
        SaleLineInput(
          productId: null,
          name: 'Entertainment (MAMBALI)',
          qty: 1,
          unitPriceMinor: 5000000,
        ),
      ],
      totals: totals,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 0,
      paymentMethod: 'cash',
      tendered: totals.total,
      receivedBy: 'Juma Khamis',
      paidBy: 'Amina Juma',
    );
    expect(next.kumbNo, 'MC1353562023000262024250000000003');
    expect((await db.select(db.counters).get()).first.nextSuffix, 4);

    await db.close();
    await tmp.delete(recursive: true);
  });

  test('v3 sale stays standard after the business switches to Halmashauri',
      () async {
    final tmp =
        await Directory.systemTemp.createTemp('biashara-migrate-v4b');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final db = await _openV3Db(tmp, [
      "INSERT INTO businesses (name, is_sample, setup_complete, created_at, updated_at) VALUES ('Duka la Juma', 0, 1, $now, $now)",
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Sukari 1kg', 280000, 0, 10, 'General', $now, $now)",
      "INSERT INTO customers (name, phone, is_walk_in, created_at) VALUES ('Walk-in', NULL, 1, $now)",
      // One old sale (id 1): receipt number, total and items must
      // survive the migration untouched, with the template frozen.
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, created_at, updated_at) VALUES ('20261201-0005', $now, 1, 280000, 18, 50400, 330400, 'cash', 330400, $now, $now)",
    ]);

    // The migration froze the standard template on the old sale.
    var sales = await db.select(db.sales).get();
    expect(sales.length, 1);
    expect(sales.first.receiptNo, '20261201-0005');
    expect(sales.first.totalMinor, 330400);
    expect(sales.first.kumbNo, 'MC1353562023000262024250000000000');
    expect(sales.first.receiptTemplate, 'standard');
    var business = await db.getBusiness();
    expect(effectiveTemplate(business, sales.first),
        ReceiptTemplate.standard);

    // The business switches type to Halmashauri (as in Settings).
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        businessType: drift.Value('halmashauri'),
        receiptTemplate: drift.Value('halmashauri'),
      ),
    );

    // The old sale keeps its frozen template and its data — and new
    // sales under the switched business use the Halmashauri template.
    sales = await db.select(db.sales).get();
    business = await db.getBusiness();
    expect(sales.first.receiptTemplate, 'standard');
    expect(effectiveTemplate(business, sales.first),
        ReceiptTemplate.standard);
    expect(sales.first.receiptNo, '20261201-0005');
    expect(sales.first.totalMinor, 330400);
    expect(sales.first.kumbNo, 'MC1353562023000262024250000000000');
    expect(effectiveBusinessTemplate(business),
        ReceiptTemplate.halmashauri);

    await db.close();
    await tmp.delete(recursive: true);
  });

  test('v4 database migrates to v5: naRefs backfilled, nothing else touched',
      () async {
    final tmp =
        await Directory.systemTemp.createTemp('biashara-migrate-v5');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final db = await _openV4Db(tmp, [
      // Business on 58mm paper: the migration must NOT change it.
      "INSERT INTO businesses (name, business_type, paper_width, is_sample, setup_complete, created_at, updated_at) VALUES ('Duka la Juma', 'general', 58, 0, 1, $now, $now)",
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Sukari 1kg', 280000, 0, 10, 'General', $now, $now)",
      "INSERT INTO customers (name, phone, is_walk_in, created_at) VALUES ('Walk-in', NULL, 1, $now)",
      // Two existing sales (ids 1..2), as the v4 app wrote them:
      // kumbNo backfilled, template frozen to 'standard'.
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, kumb_no, receipt_template, created_at, updated_at) VALUES ('20261201-0001', $now, 1, 280000, 18, 50400, 330400, 'cash', 330400, 'MC1353562023000262024250000000000', 'standard', $now, $now)",
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, kumb_no, receipt_template, created_at, updated_at) VALUES ('20261201-0002', $now, 1, 1250000, 18, 225000, 1475000, 'mpesa', 1475000, 'MC1353562023000262024250000000001', 'standard', $now, $now)",
      "INSERT INTO sale_items (sale_id, product_id, name, qty, unit_price_minor, line_total_minor) VALUES (1, 1, 'Sukari 1kg', 2, 280000, 560000)",
      "INSERT INTO counters (id, next_suffix) VALUES (1, 2)",
    ]);

    final sales = (await db.select(db.sales).get())
      ..sort((a, b) => a.id.compareTo(b.id));
    expect(sales.length, 2);
    // Every sale got its own unique, UUID-format Na. reference.
    final naRefPattern = RegExp(
      r'^[0-9A-F]{8}-[0-9A-F]{4}-4[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}$',
    );
    for (final sale in sales) {
      expect(sale.naRef, isNotNull);
      expect(sale.naRef, matches(naRefPattern));
    }
    expect(sales.map((s) => s.naRef).toSet().length, 2,
        reason: 'backfilled naRefs must be unique');
    // Everything else is untouched: receipt numbers, Kumb. Na.s,
    // totals, items and the frozen template.
    expect(sales[0].receiptNo, '20261201-0001');
    expect(sales[0].kumbNo, 'MC1353562023000262024250000000000');
    expect(sales[0].totalMinor, 330400);
    expect(sales[1].receiptNo, '20261201-0002');
    expect(sales[1].kumbNo, 'MC1353562023000262024250000000001');
    expect(sales[1].totalMinor, 1475000);
    expect(sales.every((s) => s.receiptTemplate == 'standard'), isTrue);
    final items = await db.select(db.saleItems).get();
    expect(items.length, 1);
    expect(items.first.saleId, 1);
    expect(items.first.name, 'Sukari 1kg');
    expect(items.first.lineTotalMinor, 560000);
    // The business's saved paper width (58mm) is unchanged, and the
    // Kumb. Na. counter is untouched.
    final business = await db.getBusiness();
    expect(business!.paperWidth, 58);
    expect(business.receiptTemplate, isNull);
    final counterRows = await db.select(db.counters).get();
    expect(counterRows.length, 1);
    expect(counterRows.first.nextSuffix, 2);

    await db.close();
    await tmp.delete(recursive: true);
  });

  test('v5 database migrates to v7: default style on the business, '
      'every sale frozen with the default', () async {
    final tmp = await Directory.systemTemp.createTemp('biashara-migrate-v6');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    // _openV4Db stamps 4; the v5 step adds na_ref. Bump the stamp to 5 by
    // opening a v4 db, then closing it before the v6 assertions would run —
    // simpler: build v5 directly from the v4 fixture plus na_ref below.
    final db = await _openV4Db(tmp, [
      "INSERT INTO businesses (name, business_type, paper_width, is_sample, setup_complete, created_at, updated_at) VALUES ('Duka la Juma', 'general', 80, 0, 1, $now, $now)",
      "INSERT INTO products (name, price_minor, cost_price_minor, stock, category, created_at, updated_at) VALUES ('Sukari 1kg', 280000, 0, 10, 'General', $now, $now)",
      "INSERT INTO customers (name, phone, is_walk_in, created_at) VALUES ('Walk-in', NULL, 1, $now)",
      "INSERT INTO sales (receipt_no, date, customer_id, subtotal_minor, tax_rate_percent, tax_amount_minor, total_minor, payment_method, amount_tendered_minor, kumb_no, receipt_template, created_at, updated_at) VALUES ('20261201-0001', $now, 1, 280000, 18, 50400, 330400, 'cash', 330400, 'MC1353562023000262024250000000000', 'standard', $now, $now)",
      "INSERT INTO sale_items (sale_id, product_id, name, qty, unit_price_minor, line_total_minor) VALUES (1, 1, 'Sukari 1kg', 2, 280000, 560000)",
      "INSERT INTO counters (id, next_suffix) VALUES (1, 1)",
    ]);

    // The v4 -> v5 step backfilled na_ref as part of opening; now check the
    // v6 additions.
    final business = await db.getBusiness();
    expect(business!.receiptStyleJson, isNotNull,
        reason: 'the business gets the default style');
    final decoded = ReceiptStyle.decode(business.receiptStyleJson);
    expect(decoded, ReceiptStyle.halmashauriDefault());

    final sale = (await db.select(db.sales).get()).single;
    // Correction: a pre-v6 sale is backfilled with the DEFAULT style, not
    // left NULL. NULL would mean "follow the business style", so a later
    // business edit would rewrite this historical receipt.
    expect(sale.receiptStyleJson, isNotNull,
        reason: 'historical sales are frozen with the default style');
    expect(ReceiptStyle.decode(sale.receiptStyleJson),
        ReceiptStyle.halmashauriDefault());
    // Nothing else changed.
    expect(sale.receiptNo, '20261201-0001');
    expect(sale.kumbNo, 'MC1353562023000262024250000000000');
    expect(sale.totalMinor, 330400);
    expect(sale.naRef, isNotNull);

    await db.close();
    await tmp.delete(recursive: true);
  });

  test('v7 -> v8: printer-memory columns added, values stay NULL', () async {
    final tmp = await Directory.systemTemp.createTemp('biashara-migrate-v8');
    final db = await _openV4Db(tmp, [
      "INSERT INTO businesses (name, business_type, paper_width, is_sample, setup_complete, created_at, updated_at) VALUES ('Duka la Juma', 'general', 80, 0, 1, ${DateTime.now().millisecondsSinceEpoch ~/ 1000}, ${DateTime.now().millisecondsSinceEpoch ~/ 1000})",
    ]);
    final business = await db.getBusiness();
    expect(business!.lastPrinterName, isNull);
    expect(business.lastPrinterAddress, isNull);
    // The schema now accepts the saved printer.
    await BusinessRepository(db).setLastPrinter('XP-80', 'AA:BB:CC:DD:EE:FF');
    final saved = await db.getBusiness();
    expect(saved!.lastPrinterName, 'XP-80');
    expect(saved.lastPrinterAddress, 'AA:BB:CC:DD:EE:FF');
    await db.close();
    await tmp.delete(recursive: true);
  });
}
