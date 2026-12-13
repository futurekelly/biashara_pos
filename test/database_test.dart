import 'dart:io';

import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/services/backup_service.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Future<AppDatabase> openTestDb() async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.ensureSeeded();
  return db;
}

/// "YYYYMMDD" for today — the date prefix of new-format receipt numbers
/// ("20261201-0008"). Tests that record sales today use this so they do
/// not hardcode the calendar date.
String todayPrefix() {
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${now.year}${two(now.month)}${two(now.day)}';
}

Future<int> insertTestProduct(
  AppDatabase db, {
  String name = 'Sukari 1kg',
  int priceMinor = 280000,
  int stock = 10,
  bool isService = false,
  String? barcode,
}) async {
  return ProductRepository(db).insertProduct(
    ProductsCompanion.insert(
      name: name,
      priceMinor: priceMinor,
      stock: drift.Value(stock),
      category: const drift.Value('Food'),
      isService: drift.Value(isService),
      barcode: drift.Value(barcode),
    ),
  );
}

void main() {
  late AppDatabase db;
  // Set by a test that closes `db` early (backup round-trip, below) so
  // tearDown does not close it a second time.
  var dbClosed = false;

  setUp(() async {
    db = await openTestDb();
    dbClosed = false;
  });

  tearDown(() async {
    if (!dbClosed) await db.close();
  });

  test('fresh database starts empty (clean first run)', () async {
    final business = await db.getBusiness();
    expect(business, isNotNull);
    // An empty row the registration form fills in — not sample data.
    expect(business!.name, '');
    expect(business.setupComplete, isFalse);
    expect(business.isSample, isFalse);
    expect(business.businessType, 'general');
    expect(business.sellerName, isNull);
    expect(business.showSellerOnReceipt, isFalse);

    expect((await ProductRepository(db).getProducts()).length, 0);
    expect((await CustomerRepository(db).getCustomers()).length, 0);
    expect((await SaleRepository(db).todaysSales()).length, 0);
    expect(await SaleRepository(db).nextReceiptNo(),
        '${todayPrefix()}-0001');

    // Starter categories exist (editable, deletable — not a fixed list).
    final categories = await CategoryRepository(db).getCategories();
    expect(categories.length, 7);
    expect(categories.map((c) => c.name), contains('General'));
  });

  test('loadDemoData inserts the sample set without touching the business',
      () async {
    expect(await db.loadDemoData(), isTrue);

    final business = await db.getBusiness();
    expect(business!.name, ''); // demo data never overwrites the business
    expect(business.setupComplete, isFalse);

    final products = await ProductRepository(db).getProducts();
    expect(products.length, 4);
    expect(products.map((p) => p.name), contains('Isinya Feeds 90kg'));
    expect(products.map((p) => p.name), contains('Mchele 5kg'));
    expect(products.map((p) => p.name), contains('Sukari 1kg'));
    expect(products.map((p) => p.name), contains('Mafuta 1L'));

    final customers = await CustomerRepository(db).getCustomers();
    expect(customers.length, 2);
    expect(customers.map((c) => c.name), contains('Amina Juma'));
    expect(customers.any((c) => c.isWalkIn), isTrue);

    expect(await SaleRepository(db).nextReceiptNo(),
        '${todayPrefix()}-0008');
  });

  test('loadDemoData refuses a non-empty database', () async {
    await insertTestProduct(db);
    expect(await db.loadDemoData(), isFalse);
    expect((await ProductRepository(db).getProducts()).length, 1);
  });

  test('recordSale creates the sale + items, decrements stock, writes audit',
      () async {
    final repo = SaleRepository(db);
    final productId = await insertTestProduct(db, stock: 10);
    final product = (await ProductRepository(db).getById(productId))!;
    final totals = Pricing.totals(
      subtotal: Money(product.priceMinor) * 2,
      discountEnabled: true,
      discountType: 'percent',
      discountValue: 5,
      taxRatePercent: 18,
      taxInclusive: false,
    );
    final sale = await repo.recordSale(
      customerId: null,
      lines: [
        SaleLineInput(
          productId: product.id,
          name: product.name,
          qty: 2,
          unitPriceMinor: product.priceMinor,
        ),
      ],
      totals: totals,
      discountType: 'percent',
      discountValue: 5,
      taxRatePercent: 18,
      paymentMethod: 'cash',
      tendered: totals.total,
    );
    expect(sale.receiptNo, '${todayPrefix()}-0001');
    expect(sale.totalMinor, totals.total.minor);
    expect(sale.changeDueMinor, 0);

    final after = await ProductRepository(db).getById(product.id);
    expect(after!.stock, 8);

    final items = await repo.itemsForSale(sale.id);
    expect(items.length, 1);
    expect(items.first.qty, 2);
    expect(items.first.lineTotalMinor, product.priceMinor * 2);

    final audit = await db.select(db.auditLogs).get();
    expect(audit.any((a) => a.action == 'sale.completed'), isTrue);
    expect(await repo.nextReceiptNo(), '${todayPrefix()}-0002');
  });

  test('recordSale does NOT decrement stock for a service', () async {
    final repo = SaleRepository(db);
    final serviceId = await insertTestProduct(
      db,
      name: 'Haircut',
      priceMinor: 500000,
      stock: 0,
      isService: true,
    );
    final service = (await ProductRepository(db).getById(serviceId))!;
    expect(service.isService, isTrue);
    final totals = Pricing.totals(
      subtotal: Money(service.priceMinor),
      discountEnabled: false,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 18,
      taxInclusive: false,
    );
    await repo.recordSale(
      customerId: null,
      lines: [
        SaleLineInput(
          productId: service.id,
          name: service.name,
          qty: 1,
          unitPriceMinor: service.priceMinor,
        ),
      ],
      totals: totals,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 18,
      paymentMethod: 'cash',
      tendered: totals.total,
    );
    final after = await ProductRepository(db).getById(service.id);
    expect(after!.stock, 0);
  });

  test('voidSale marks voided with reason and audit row, never deletes',
      () async {
    final repo = SaleRepository(db);
    final productId = await insertTestProduct(db);
    final product = (await ProductRepository(db).getById(productId))!;
    final totals = Pricing.totals(
      subtotal: Money(product.priceMinor),
      discountEnabled: false,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 18,
      taxInclusive: false,
    );
    final sale = await repo.recordSale(
      customerId: null,
      lines: [
        SaleLineInput(
          productId: product.id,
          name: product.name,
          qty: 1,
          unitPriceMinor: product.priceMinor,
        ),
      ],
      totals: totals,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 18,
      paymentMethod: 'cash',
      tendered: totals.total,
    );
    await repo.voidSale(sale.id, 'Wrong item');
    final after = await repo.getById(sale.id);
    expect(after, isNotNull);
    expect(after!.status, 'voided');
    expect(after.voidReason, 'Wrong item');
    expect(after.voidedAt, isNotNull);

    final audit = await db.select(db.auditLogs).get();
    expect(audit.any((a) => a.action == 'sale.voided'), isTrue);
  });

  test('backup round-trip: export then restore keeps the data', () async {
    await db.loadDemoData();
    final tmp = await Directory.systemTemp.createTemp('biashara-backup');
    final path = await LocalBackupService(
      db,
      resolveDirectory: () async => tmp,
    ).exportJson();
    final text = await File(path).readAsString();

    // Close the first database BEFORE opening a second one. Drift warns
    // (debug builds only) whenever two instances of the same database
    // class are alive at once, because it cannot tell whether they share
    // a QueryExecutor — and two live instances sharing one executor can
    // race and corrupt the database. Here the two in-memory databases
    // never shared an executor (each NativeDatabase.memory() opens its
    // own sqlite3 connection), so the warning was a false positive for
    // this test — but the overlap is still the wrong shape, and the
    // restore-into-a-fresh-database proof works exactly the same with
    // the first database closed. This keeps the warning meaningful:
    // it is NOT suppressed with dontWarnAboutMultipleDatabases.
    await db.close();
    dbClosed = true;

    final db2 = AppDatabase(NativeDatabase.memory());
    await LocalBackupService(db2).restoreJson(text);
    final business = await db2.getBusiness();
    expect(business?.name, '');
    final products = await ProductRepository(db2).getProducts();
    expect(products.length, 4);
    final sales = await SaleRepository(db2).todaysSales();
    expect(sales.length, 3);
    final categories = await CategoryRepository(db2).getCategories();
    expect(categories.length, 7);
    await db2.close();
  });

  test('restore rejects a file that is not a Biashara POS backup', () async {
    await expectLater(
      LocalBackupService(db).restoreJson('{"format":"other"}'),
      throwsA(isA<FormatException>()),
    );
  });

  // --- v3 isDemo flag (UI correction audit) -------------------------------

  test('demoDataCounts is zero on a fresh database', () async {
    final counts = await db.demoDataCounts();
    expect(counts.total, 0);
    expect(counts.products, 0);
    expect(counts.customers, 0);
    expect(counts.sales, 0);
    expect(counts.templates, 0);
  });

  test('loadDemoData flags every inserted row as demo', () async {
    expect(await db.loadDemoData(), isTrue);

    final counts = await db.demoDataCounts();
    expect(counts.products, 4);
    expect(counts.customers, 2);
    expect(counts.sales, 3);
    expect(counts.templates, 0);

    final products = await ProductRepository(db).getProducts();
    expect(products.length, 4);
    expect(products.every((p) => p.isDemo), isTrue);
    final customers = await CustomerRepository(db).getCustomers();
    expect(customers.length, 2);
    expect(customers.every((c) => c.isDemo), isTrue);
    final sales = await SaleRepository(db).todaysSales();
    expect(sales.length, 3);
    expect(sales.every((s) => s.isDemo), isTrue);
  });

  test('removeDemoData deletes only demo rows; real records survive',
      () async {
    expect(await db.loadDemoData(), isTrue);

    // Real records, created after the demo load: a product, a customer and
    // a sale (receipt YYYYMMDD-0008 — after the demo receipts 0005–0007).
    final realProductId = await insertTestProduct(
      db,
      name: 'Chai 500g',
      priceMinor: 50000,
      stock: 10,
    );
    final realProduct =
        (await ProductRepository(db).getById(realProductId))!;
    final realCustomerId = await CustomerRepository(db).insertCustomer(
      CustomersCompanion.insert(
        name: 'Juma Khamis',
        phone: const drift.Value('+255 755 123 456'),
      ),
    );
    final totals = Pricing.totals(
      subtotal: Money(realProduct.priceMinor),
      discountEnabled: false,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 18,
      taxInclusive: false,
    );
    final realSale = await SaleRepository(db).recordSale(
      customerId: realCustomerId,
      lines: [
        SaleLineInput(
          productId: realProduct.id,
          name: realProduct.name,
          qty: 1,
          unitPriceMinor: realProduct.priceMinor,
        ),
      ],
      totals: totals,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 18,
      paymentMethod: 'cash',
      tendered: totals.total,
    );
    expect(realSale.receiptNo, '${todayPrefix()}-0008');

    final removed = await db.removeDemoData();
    expect(removed.products, 4);
    expect(removed.customers, 2);
    expect(removed.sales, 3);

    // Only the real rows remain — with their data intact.
    final products = await ProductRepository(db).getProducts();
    expect(products.length, 1);
    expect(products.first.name, 'Chai 500g');
    expect(products.first.stock, 9); // the sale decremented it
    expect(products.first.isDemo, isFalse);
    final customers = await CustomerRepository(db).getCustomers();
    expect(customers.length, 1);
    expect(customers.first.name, 'Juma Khamis');
    expect(customers.first.isDemo, isFalse);
    final sales = await SaleRepository(db).todaysSales();
    expect(sales.length, 1);
    expect(sales.first.receiptNo, '${todayPrefix()}-0008');
    expect(sales.first.isDemo, isFalse);
    // The demo sale items went with their sales; the real sale's item stays.
    final items = await SaleRepository(db).itemsForSale(realSale.id);
    expect(items.length, 1);
    expect(items.first.name, 'Chai 500g');
    // Business row and starter categories are never touched by the action.
    final business = await db.getBusiness();
    expect(business, isNotNull);
    expect((await CategoryRepository(db).getCategories()).length, 7);
    // Second removal is a no-op.
    expect((await db.removeDemoData()).total, 0);
  });

  test('registration completes with zero products, customers and sales',
      () async {
    // A genuinely new business registration (completeSetup) starts empty:
    // it sets isSample=false + setupComplete=true and inserts nothing.
    await BusinessRepository(db).completeSetup(
      name: 'Duka la Juma',
      currency: 'TSH',
      language: 'en',
    );
    final business = await db.getBusiness();
    expect(business, isNotNull);
    expect(business!.name, 'Duka la Juma');
    expect(business.isSample, isFalse);
    expect(business.setupComplete, isTrue);

    expect((await ProductRepository(db).getProducts()).length, 0);
    expect((await CustomerRepository(db).getCustomers()).length, 0);
    expect((await SaleRepository(db).todaysSales()).length, 0);
    expect(await SaleRepository(db).nextReceiptNo(),
        '${todayPrefix()}-0001');
    expect((await db.demoDataCounts()).total, 0);
    // Starter categories are configuration, not mock business data.
    expect((await CategoryRepository(db).getCategories()).length, 7);
  });

  // --- v4 Halmashauri columns ------------------------------------------------

  test('recordSale assigns a kumbNo and freezes the template', () async {
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        businessType: drift.Value('halmashauri'),
        taxRatePercent: drift.Value(0),
        discountEnabled: drift.Value(false),
        discountValue: drift.Value(0),
      ),
    );
    final productId = await insertTestProduct(db, stock: 10);
    final product = (await ProductRepository(db).getById(productId))!;
    final totals = Pricing.totals(
      subtotal: Money(product.priceMinor),
      discountEnabled: false,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 0,
      taxInclusive: false,
    );
    final sale = await SaleRepository(db).recordSale(
      customerId: null,
      lines: [
        SaleLineInput(
          productId: product.id,
          name: product.name,
          qty: 1,
          unitPriceMinor: product.priceMinor,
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
    expect(sale.kumbNo, 'MC1353562023000262024250000000000');
    expect(sale.receivedBy, 'Juma Khamis');
    expect(sale.paidBy, 'Amina Juma');
    expect(sale.receiptTemplate, 'halmashauri');
  });

  test('backup round-trip keeps kumbNo, parties, template and counter',
      () async {
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(
        name: drift.Value('Halmashauri ya Jiji la Mwanza'),
        businessType: drift.Value('halmashauri'),
        taxRatePercent: drift.Value(0),
        discountEnabled: drift.Value(false),
        discountValue: drift.Value(0),
        receiptTemplate: drift.Value('halmashauri'),
      ),
    );
    final productId = await insertTestProduct(db, stock: 10);
    final product = (await ProductRepository(db).getById(productId))!;
    final totals = Pricing.totals(
      subtotal: Money(product.priceMinor),
      discountEnabled: false,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 0,
      taxInclusive: false,
    );
    final sale = await SaleRepository(db).recordSale(
      customerId: null,
      lines: [
        SaleLineInput(
          productId: product.id,
          name: product.name,
          qty: 1,
          unitPriceMinor: product.priceMinor,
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
    final tmp = await Directory.systemTemp.createTemp('biashara-backup-v4');
    final path = await LocalBackupService(
      db,
      resolveDirectory: () async => tmp,
    ).exportJson();
    final text = await File(path).readAsString();
    // The export carries the new tables/columns.
    expect(text, contains('MC1353562023000262024250000000000'));
    expect(text, contains('Juma Khamis'));
    expect(text, contains('paymentParties'));
    expect(text, contains('counters'));
    // The export carries the Na. reference too.
    expect(sale.naRef, isNotNull);
    expect(text, contains(sale.naRef!));

    await db.close();
    dbClosed = true;

    final db2 = AppDatabase(NativeDatabase.memory());
    await LocalBackupService(db2).restoreJson(text);
    final sales = await SaleRepository(db2).todaysSales();
    expect(sales.length, 1);
    expect(sales.first.kumbNo, 'MC1353562023000262024250000000000');
    // The frozen Na. reference survives the round-trip unchanged.
    expect(sales.first.naRef, sale.naRef);
    expect(sales.first.receivedBy, 'Juma Khamis');
    expect(sales.first.paidBy, 'Amina Juma');
    expect(sales.first.receiptTemplate, 'halmashauri');
    final business = await db2.getBusiness();
    expect(business!.receiptTemplate, 'halmashauri');
    // The counter survived: the next sale continues at suffix 1.
    final counterRows = await db2.select(db2.counters).get();
    expect(counterRows.length, 1);
    expect(counterRows.first.nextSuffix, 1);
    final parties = await PaymentPartyRepository(db2)
        .suggest(role: 'receiver', query: 'juma');
    expect(parties, ['Juma Khamis']);
    // And the next recorded sale gets the next suffix, not 0 again.
    final next = await SaleRepository(db2).recordSale(
      customerId: null,
      lines: [
        SaleLineInput(
          productId: null,
          name: 'Chai 500g',
          qty: 1,
          unitPriceMinor: 50000,
        ),
      ],
      totals: Pricing.totals(
        subtotal: const Money(50000),
        discountEnabled: false,
        discountType: 'percent',
        discountValue: 0,
        taxRatePercent: 0,
        taxInclusive: false,
      ),
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 0,
      paymentMethod: 'cash',
      tendered: const Money(50000),
      receivedBy: 'Juma Khamis',
      paidBy: 'Amina Juma',
    );
    expect(next.kumbNo, 'MC1353562023000262024250000000001');
    // And a different Na. reference — the restored one is not reused.
    expect(next.naRef, isNotNull);
    expect(next.naRef, isNot(sale.naRef));
    await db2.close();
    await tmp.delete(recursive: true);
  });

  test('sales CSV export has a kumb_no column', () async {
    await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
      const BusinessesCompanion(businessType: drift.Value('halmashauri')),
    );
    final productId = await insertTestProduct(db, stock: 10);
    final product = (await ProductRepository(db).getById(productId))!;
    final totals = Pricing.totals(
      subtotal: Money(product.priceMinor),
      discountEnabled: false,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 0,
      taxInclusive: false,
    );
    final sale = await SaleRepository(db).recordSale(
      customerId: null,
      lines: [
        SaleLineInput(
          productId: product.id,
          name: product.name,
          qty: 1,
          unitPriceMinor: product.priceMinor,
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
    final tmp = await Directory.systemTemp.createTemp('biashara-csv-v4');
    final path = await LocalBackupService(
      db,
      resolveDirectory: () async => tmp,
    ).exportSalesCsv();
    final csv = await File(path).readAsString();
    expect(csv.split('\n').first, contains('kumb_no'));
    expect(csv, contains(sale.kumbNo!));
    expect(csv.split('\n').first, contains('na_ref'));
    expect(csv, contains(sale.naRef!));
    await tmp.delete(recursive: true);
  });
}
