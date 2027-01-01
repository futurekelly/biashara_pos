// Halmashauri Fast Mode (Phase 1+2): shell gating, redirects, settings
// trim, bidhaa grid + usage sort, verify sheet, double-tap safety,
// kiasi override, prefill rule, printer memory, and v8 migration.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/data/receipt_style.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/providers/providers.dart';
import 'package:biashara_pos/core/services/printer_driver.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:biashara_pos/core/utils/receipt_format.dart';
import 'package:biashara_pos/features/receipts/thermal_receipt_preview.dart'
    show ThermalReceiptPreview;
import 'package:biashara_pos/main.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'database_test.dart' show insertTestProduct, openTestDb, todayPrefix;
import 'printer_service_test.dart' show FakePosPrinterAdapter;
import 'widget_test.dart' show closeTestDb, testAppDb;

Future<AppDatabase> _halDb({bool setup = true}) async {
  final db = await openTestDb();
  await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
    BusinessesCompanion(
      name: const Value('Halmashauri ya Juma'),
      businessType: const Value('halmashauri'),
      setupComplete: Value(setup),
      isSample: const Value(false),
      taxRatePercent: const Value(0),
      discountEnabled: const Value(false),
      discountValue: const Value(0),
    ),
  );
  return db;
}

Future<void> _pumpHal(
  WidgetTester tester,
  AppDatabase db, {
  FakePosPrinterAdapter? fake,
}) async {
  final business = await db.getBusiness();
  await tester.pumpWidget(buildApp(
    db: db,
    business: business,
    extraOverrides: [
      // Never touch the real plugin in a widget test: the singleton starts
      // a periodic timer that stays pending after the tree is disposed.
      printerDriverProvider.overrideWithValue(
        NormalPrinter(
          adapter: fake ?? FakePosPrinterAdapter(),
          paperWidthMm: business?.paperWidth ?? 80,
        ),
      ),
    ],
  ));
  await tester.pumpAndSettle();
}

Future<void> _openFastPrint(WidgetTester tester, AppDatabase db, int pid) async {
  final context = tester.element(find.byType(NavigationBar));
  GoRouter.of(context).push('/fast-print/$pid');
  await tester.pumpAndSettle();
}

/// Scrolls the verify sheet until [finder] is built and visible.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

/// The draft style editor's scrolling section list. The editor's sticky
/// preview has its own inner scroll view above it, so tests target the
/// section list by key instead of `Scrollable.first`.
final Finder _styleEditorScrollable = find.descendant(
  of: find.byKey(const ValueKey('style-editor-scroll')),
  matching: find.byType(Scrollable),
).first;

Future<void> _openDraftEditor(WidgetTester tester) async {
  await _scrollTo(tester, find.text('Receipt appearance'));
  await tester.tap(find.text('Receipt appearance'));
  await tester.pumpAndSettle();
}

Future<void> _tapEditorRegion(WidgetTester tester, String name) async {
  final region = find.byKey(ValueKey('style-preview-region-$name'));
  await tester.ensureVisible(region);
  await tester.pumpAndSettle();
  await tester.tap(region);
  await tester.pumpAndSettle();
}

String _fieldText(WidgetTester tester, String key) => tester
    .widget<TextField>(find.byKey(ValueKey(key)))
    .controller!
    .text;

void main() {
  group('shell gating', () {
    testWidgets('Halmashauri shows only Bidhaa, Risiti, Mipangilio',
        (tester) async {
      final db = await _halDb();
      await _pumpHal(tester, db);
      expect(tester.takeException(), isNull);
      final nav = find.byType(NavigationBar);
      expect(nav, findsOneWidget);
      expect(
        find.descendant(of: nav, matching: find.text('Products')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: nav, matching: find.text('Receipts')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: nav, matching: find.text('Settings')),
        findsOneWidget,
      );
      // The standard tabs are absent.
      for (final label in ['Home', 'Sell', 'Reports']) {
        expect(
          find.descendant(of: nav, matching: find.text(label)),
          findsNothing,
          reason: '$label must be hidden for Halmashauri',
        );
      }
      await closeTestDb(tester, db);
    });

    testWidgets('standard business keeps the six tabs', (tester) async {
      final (db, business) =
          await testAppDb(setupComplete: true, demoData: true);
      await tester.pumpWidget(buildApp(db: db, business: business));
      await tester.pumpAndSettle();
      for (final label in ['Home', 'Sell', 'Products', 'Receipts', 'Reports', 'Settings']) {
        expect(find.text(label), findsWidgets);
      }
      await closeTestDb(tester, db);
    });

    testWidgets('Halmashauri /sale redirects to the bidhaa grid',
        (tester) async {
      final db = await _halDb();
      await _pumpHal(tester, db);
      final context = tester.element(find.byType(NavigationBar));
      GoRouter.of(context).go('/sale');
      await tester.pumpAndSettle();
      expect(find.text('Register item'), findsWidgets);
      expect(find.text('New sale'), findsNothing);
      await closeTestDb(tester, db);
    });

    testWidgets('Halmashauri /receipt-success redirects to the grid',
        (tester) async {
      final db = await _halDb();
      await _pumpHal(tester, db);
      final context = tester.element(find.byType(NavigationBar));
      GoRouter.of(context).go('/receipt-success');
      await tester.pumpAndSettle();
      expect(find.text('Register item'), findsWidgets);
      await closeTestDb(tester, db);
    });
  });

  group('PIN gate', () {
    testWidgets('PIN still blocks /home and /fast-print for Halmashauri',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final db = await _halDb();
      // Enable a PIN so the gate applies.
      final productId = await insertTestProduct(db, stock: 10);
      await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
        const BusinessesCompanion(pinEnabled: Value(true)),
      );
      await _pumpHal(tester, db);
      // Boot lands on the lock screen, not the grid.
      expect(find.text('Enter your PIN'), findsOneWidget);
      expect(find.text('Register item'), findsNothing);
      // Even a direct route is held by the PIN gate.
      final context = tester.element(find.text('Enter your PIN'));
      GoRouter.of(context).go('/fast-print/$productId');
      await tester.pumpAndSettle();
      expect(find.text('Enter your PIN'), findsOneWidget);
      await closeTestDb(tester, db);
    });
  });

  group('settings trim + Reports', () {
    testWidgets('Halmashauri hides VAT/discount/seller/fiscal/demo, keeps Reports',
        (tester) async {
      final db = await _halDb();
      await _pumpHal(tester, db);
      final context = tester.element(find.byType(NavigationBar));
      GoRouter.of(context).go('/settings');
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Reports'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Reports'), findsOneWidget);
      expect(find.text('VAT rate (%)'), findsNothing);
      expect(find.text('Discount enabled'), findsNothing);
      expect(find.text('Show seller name on receipts'), findsNothing);
      expect(find.text('Fiscalization'), findsNothing);
      expect(find.text('Load demo data'), findsNothing);
      await closeTestDb(tester, db);
    });

    testWidgets('Reports tile opens the reports screen', (tester) async {
      final db = await _halDb();
      await _pumpHal(tester, db);
      final context = tester.element(find.byType(NavigationBar));
      GoRouter.of(context).go('/settings');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Reports'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Reports'));
      await tester.pumpAndSettle();
      expect(find.text('How your shop is doing.'), findsOneWidget);
      await closeTestDb(tester, db);
    });
  });

  group('bidhaa grid + usage sort', () {
    test('most-used first, then alphabetical; voided excluded', () async {
      final db = await _halDb();
      final aId = await insertTestProduct(db, name: 'Apple', priceMinor: 10000);
      final bId = await insertTestProduct(db, name: 'Banana', priceMinor: 10000);
      final cId = await insertTestProduct(db, name: 'Cherry', priceMinor: 10000);
      final repo = SaleRepository(db);
      Future<void> sell(int productId, {bool voidIt = false}) async {
        final totals = Pricing.totals(
          subtotal: const Money(10000),
          discountEnabled: false,
          discountType: 'percent',
          discountValue: 0,
          taxRatePercent: 0,
          taxInclusive: false,
        );
        final s = await repo.recordSale(
          customerId: null,
          lines: [
            SaleLineInput(
              productId: productId,
              name: 'x',
              qty: 1,
              unitPriceMinor: 10000,
            ),
          ],
          totals: totals,
          discountType: 'percent',
          discountValue: 0,
          taxRatePercent: 0,
          paymentMethod: 'cash',
          tendered: totals.total,
          receivedBy: 'R',
          paidBy: 'P',
        );
        if (voidIt) await repo.voidSale(s.id, 'test');
      }

      // Banana sells twice (one voided → counts once); Cherry sells once;
      // Apple never sells.
      await sell(bId);
      await sell(bId, voidIt: true);
      await sell(cId);
      // Add a second valid Banana sale so Banana = 2.
      await sell(bId);

      final counts = await ProductRepository(db).watchUsageCounts().first;
      expect(counts[bId], 2, reason: 'voided sales are excluded');
      expect(counts[cId], 1);
      expect(counts[aId] ?? 0, 0);

      // Sorted order matches the provider's rule.
      final products =
          (await ProductRepository(db).getProducts()).toList()
            ..sort((x, y) {
              final byUse = (counts[y.id] ?? 0).compareTo(counts[x.id] ?? 0);
              if (byUse != 0) return byUse;
              return x.name.toLowerCase().compareTo(y.name.toLowerCase());
            });
      expect(products.map((p) => p.name).toList(),
          ['Banana', 'Cherry', 'Apple']);
      await db.close();
    });

    test('deleting a product with sales history is blocked', () async {
      final db = await _halDb();
      final pid = await insertTestProduct(db, stock: 10);
      final product = (await ProductRepository(db).getById(pid))!;
      final totals = Pricing.totals(
        subtotal: Money(product.priceMinor),
        discountEnabled: false,
        discountType: 'percent',
        discountValue: 0,
        taxRatePercent: 0,
        taxInclusive: false,
      );
      await SaleRepository(db).recordSale(
        customerId: null,
        lines: [
          SaleLineInput(
            productId: pid,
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
        receivedBy: 'R',
        paidBy: 'P',
      );
      final repo = ProductRepository(db);
      expect(await repo.hasSalesHistory(pid), isTrue);
      expect(await repo.deleteProduct(pid), isFalse);
      expect(await repo.getById(pid), isNotNull,
          reason: 'history keeps the product');
      // A product with no sales still deletes.
      final fresh = await insertTestProduct(db, name: 'Fresh');
      expect(await repo.deleteProduct(fresh), isTrue);
      await db.close();
    });
  });

  group('fast verify flow', () {
    testWidgets('single item saves cash, tendered = total, no discount/tax',
        (tester) async {
      final db = await _halDb();
      final pid = await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      final product = (await ProductRepository(db).getById(pid))!;
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);

      // Appears in the line editor and in the live preview card.
      expect(find.text('Mahindi'), findsWidgets);
      // Mpokea prefilled? No prior sale → blank. Fill both names.
      await tester.enterText(
          find.byKey(const ValueKey('fast-receiver')), 'Juma Khamis');
      await tester.enterText(
          find.byKey(const ValueKey('fast-payer')), 'Amina Juma');
      await tester.pumpAndSettle();
      // The Print button is sticky (bottom bar), so it is always tappable.
      await tester.tap(find.text('Print receipt'));
      await tester.pumpAndSettle();

      final sales = await SaleRepository(db).todaysSales();
      expect(sales, hasLength(1));
      final sale = sales.single;
      expect(sale.paymentMethod, 'cash');
      expect(sale.amountTenderedMinor, sale.totalMinor);
      expect(sale.changeDueMinor, 0);
      expect(sale.taxRatePercent, 0);
      expect(sale.taxAmountMinor, 0);
      expect(sale.discountAmountMinor, 0);
      expect(sale.totalMinor, product.priceMinor);
      expect(sale.receivedBy, 'Juma Khamis');
      expect(sale.paidBy, 'Amina Juma');
      expect(sale.kumbNo, isNotNull);
      await closeTestDb(tester, db);
    });

    testWidgets('kiasi override prints as the line total; JUMLA sums it',
        (tester) async {
      final db = await _halDb();
      final pid = await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);

      // qty 2 → amount auto 4,000; override amount to 3,500.
      await tester.tap(find.byIcon(Icons.add_circle_outline).first);
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('fast-amount-0')), '3500');
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('fast-receiver')), 'Juma Khamis');
      await tester.enterText(
          find.byKey(const ValueKey('fast-payer')), 'Amina Juma');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Print receipt'));
      await tester.pumpAndSettle();

      final sale = (await SaleRepository(db).todaysSales()).single;
      expect(sale.subtotalMinor, 350000);
      expect(sale.totalMinor, 350000, reason: 'JUMLA is the sum of kiasi');
      final items = await SaleRepository(db).itemsForSale(sale.id);
      expect(items.single.qty, 2);
      expect(items.single.unitPriceMinor, 200000,
          reason: 'Kiwango (rate) is unchanged');
      expect(items.single.lineTotalMinor, 350000,
          reason: 'Kiasi override becomes the line total');
      await closeTestDb(tester, db);
    });

    testWidgets('Mpokea Fedha prefills last-used; Mlipaji stays blank',
        (tester) async {
      final db = await _halDb();
      final pid = await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);
      await tester.enterText(
          find.byKey(const ValueKey('fast-receiver')), 'Juma Khamis');
      await tester.enterText(
          find.byKey(const ValueKey('fast-payer')), 'Amina Juma');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Print receipt'));
      await tester.pumpAndSettle();

      // Second visit: receiver is prefilled, payer is blank.
      final context = tester.element(find.byType(NavigationBar));
      GoRouter.of(context).push('/fast-print/$pid');
      await tester.pumpAndSettle();
      final receiverField = tester
          .widget<TextField>(find.byKey(const ValueKey('fast-receiver')));
      final payerField =
          tester.widget<TextField>(find.byKey(const ValueKey('fast-payer')));
      expect(receiverField.controller!.text, 'Juma Khamis');
      expect(payerField.controller!.text, '');
      await closeTestDb(tester, db);
    });

    testWidgets('double-tap on Chapisha creates exactly one sale',
        (tester) async {
      final db = await _halDb();
      final pid = await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);
      await tester.enterText(
          find.byKey(const ValueKey('fast-receiver')), 'Juma Khamis');
      await tester.enterText(
          find.byKey(const ValueKey('fast-payer')), 'Amina Juma');
      await tester.pumpAndSettle();

      // The button is sticky; two taps in the same frame.
      final button = find.text('Print receipt');
      await tester.tap(button);
      await tester.tap(button, warnIfMissed: false);
      await tester.pumpAndSettle();

      final sales = await SaleRepository(db).todaysSales();
      expect(sales, hasLength(1),
          reason: 'a double-tap must never create two sales');
      await closeTestDb(tester, db);
    });
  });

  group('printer memory + reconnect', () {
    test('connect remembers the printer on the business row', () async {
      final db = await _halDb();
      final fake = FakePosPrinterAdapter();
      final business = await db.getBusiness();
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          currentBusinessProvider.overrideWith((ref) => business),
          printerDriverProvider.overrideWithValue(
            NormalPrinter(adapter: fake, paperWidthMm: 80),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(printerProvider.notifier).connect(
            const PrinterDevice(
              name: 'XPrinter XP-80',
              address: 'AA:BB:CC:DD:EE:FF',
              type: 'bluetooth',
            ),
          );
      final saved = await db.getBusiness();
      expect(saved!.lastPrinterName, 'XPrinter XP-80');
      expect(saved.lastPrinterAddress, 'AA:BB:CC:DD:EE:FF');
      await db.close();
    });

    test('printWithReconnect reconnects from the saved address', () async {
      final db = await _halDb();
      await BusinessRepository(db).setLastPrinter(
        'XPrinter XP-80',
        'AA:BB:CC:DD:EE:FF',
      );
      final pid = await insertTestProduct(db, stock: 10);
      final product = (await ProductRepository(db).getById(pid))!;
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
            productId: pid,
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
        receivedBy: 'R',
        paidBy: 'P',
      );
      final receipt = await buildReceipt(db, sale);

      final fake = FakePosPrinterAdapter();
      final business = await db.getBusiness();
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          currentBusinessProvider.overrideWith((ref) => business),
          printerDriverProvider.overrideWithValue(
            NormalPrinter(adapter: fake, paperWidthMm: 80),
          ),
        ],
      );
      addTearDown(container.dispose);
      final attempt = await container
          .read(printerProvider.notifier)
          .printWithReconnect(receipt);
      expect(attempt, PrintAttempt.printed);
      expect(fake.registered?.address, 'AA:BB:CC:DD:EE:FF');
      expect(fake.sentBuilders, hasLength(1));
      await db.close();
    });

    test('no saved printer → needsPrinter (picker fallback)', () async {
      final db = await _halDb();
      final pid = await insertTestProduct(db, stock: 10);
      final product = (await ProductRepository(db).getById(pid))!;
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
            productId: pid,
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
        receivedBy: 'R',
        paidBy: 'P',
      );
      final receipt = await buildReceipt(db, sale);
      final fake = FakePosPrinterAdapter();
      final business = await db.getBusiness();
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          currentBusinessProvider.overrideWith((ref) => business),
          printerDriverProvider.overrideWithValue(
            NormalPrinter(adapter: fake, paperWidthMm: 80),
          ),
        ],
      );
      addTearDown(container.dispose);
      final attempt = await container
          .read(printerProvider.notifier)
          .printWithReconnect(receipt);
      expect(attempt, PrintAttempt.needsPrinter);
      expect(fake.sentBuilders, isEmpty);
      await db.close();
    });
  });

  group('printer memory migration', () {
    test('fresh database has null lastPrinter columns', () async {
      final db = await openTestDb();
      final business = await db.getBusiness();
      expect(business!.lastPrinterName, isNull);
      expect(business.lastPrinterAddress, isNull);
      await db.close();
    });
  });

  group('Phase 2.5 — preview + draft style editor', () {
    testWidgets(
        'preview shows the next real identifiers without consuming the counter',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);
      expect(tester.takeException(), isNull);

      // Fill the names while the fields are still mounted at the top of
      // the list (the ListView unmounts them once we scroll to the preview).
      await tester.enterText(
          find.byKey(const ValueKey('fast-receiver')), 'Juma Khamis');
      await tester.enterText(
          find.byKey(const ValueKey('fast-payer')), 'Amina Juma');
      await tester.pumpAndSettle();

      // The preview card is present with the "not a receipt" label.
      await _scrollTo(tester, find.text('Preview — not a receipt'));
      expect(find.text('Preview — not a receipt'), findsOneWidget);

      // 28 Dec rule amendment: the preview shows the REAL next Kumb. Na.
      // (suffix 0 on a fresh DB), a real UUID Na. and the next receipt
      // serial — no PREVIEW/HAKIKI placeholder text any more. The thermal
      // grid prints them as the printed lines (80 mm: 48 columns, so each
      // reference fits on one line).
      final expectedKumb = formatKumbNo(0);
      expect(find.text('Kumb. Na. $expectedKumb'), findsOneWidget);
      expect(find.text('PREVIEW'), findsNothing);
      expect(find.text('HAKIKI'), findsNothing);
      final naPattern = RegExp(
        r'[0-9A-F]{8}-[0-9A-F]{4}-4[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}',
      );
      final naFinder = find.byWidgetPredicate(
        (w) => w is Text && w.data != null && naPattern.hasMatch(w.data!),
      );
      expect(naFinder, findsOneWidget);
      final previewNa =
          naPattern.firstMatch(tester.widget<Text>(naFinder).data!)!.group(0)!;
      expect(find.text('Na. $previewNa'), findsOneWidget);

      // Peeking never creates or advances the Kumb. Na. counter.
      final counters = await db.select(db.counters).get();
      expect(counters, isEmpty,
          reason: 'preview must not touch the Kumb. Na. counter');
      expect(await SaleRepository(db).todaysSales(), isEmpty);
      expect(await SaleRepository(db).peekNextKumbNo(), expectedKumb);

      // Save (sticky Print button below the list): the sale carries the
      // previewed Na., the peeked Kumb. Na. and the peeked receipt serial.
      final expectedReceiptNo = await SaleRepository(db).nextReceiptNo();
      await tester.tap(find.text('Print receipt'));
      await tester.pumpAndSettle();

      final sale = (await SaleRepository(db).todaysSales()).single;
      expect(sale.naRef, previewNa, reason: 'previewed Na. == saved Na.');
      expect(sale.kumbNo, expectedKumb);
      expect(sale.receiptNo, expectedReceiptNo);
      expect(sale.receiptNo, '${todayPrefix()}-0001');
      // The saved sale advanced the counter exactly once.
      expect(await SaleRepository(db).peekNextKumbNo(), formatKumbNo(1));

      await closeTestDb(tester, db);
    });

    testWidgets('preview updates live as the rate changes', (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);

      // Rate 2,000 → preview shows 2,000 (JUMLA); change to 5,000.
      await tester.enterText(
          find.byKey(const ValueKey('fast-price-0')), '5000');
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.text('Preview — not a receipt'));
      expect(find.textContaining('5,000'), findsWidgets);
      await closeTestDb(tester, db);
    });

    testWidgets('preview taps focus Kiasi, Kiwango, Idadi, bidhaa and parties',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);

      Future<void> tapPreview(String key) async {
        final finder = find.byKey(ValueKey(key));
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      bool focused(String key) => tester
          .widget<TextField>(find.byKey(ValueKey(key)))
          .focusNode!
          .hasFocus;

      await tapPreview('style-preview-zone-item-0-qty');
      expect(focused('fast-qty-0'), isTrue,
          reason: 'Idadi tap must focus the quantity input');
      await tapPreview('style-preview-zone-item-0-rate');
      expect(focused('fast-price-0'), isTrue,
          reason: 'Kiwango tap must focus the rate input');
      await tapPreview('style-preview-zone-item-0-amount');
      expect(focused('fast-amount-0'), isTrue,
          reason: 'Kiasi tap must focus the amount input');
      await tapPreview('style-preview-region-itemRows');
      expect(focused('fast-price-0'), isTrue,
          reason: 'bidhaa tap must focus its editable field');
      await tapPreview('style-preview-region-parties');
      expect(focused('fast-receiver'), isTrue,
          reason: 'Mpokea tap must focus the receiver input');
      await tapPreview('style-preview-region-parties-1');
      expect(focused('fast-payer'), isTrue,
          reason: 'Mlipaji tap must focus the payer input');
      await closeTestDb(tester, db);
    });

    testWidgets('preview width toggle is preview-only (80/58 mm)',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);

      // Default: business paper width 80 -> 48-column grid, 38-star rule.
      await _scrollTo(tester, find.text('Preview — not a receipt'));
      expect(find.text('*' * 38), findsNWidgets(4));

      // Toggle to 58 mm: 32-column grid, stars capped to 32 columns.
      await _scrollTo(tester, find.text('58 mm'));
      await tester.tap(find.text('58 mm'));
      await tester.pumpAndSettle();
      expect(find.text('*' * 32), findsNWidgets(4));
      expect(find.text('*' * 38), findsNothing);
      // Preview only: the business paperWidth is unchanged.
      expect((await db.getBusiness())!.paperWidth, 80);
      await closeTestDb(tester, db);
    });

    testWidgets(
        'Kumb. Na. suffix edit blocks used values and saves a confirmed manual value',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      final product = (await ProductRepository(db).getById(pid))!;
      final totals = Pricing.totals(
        subtotal: Money(product.priceMinor),
        discountEnabled: false,
        discountType: 'percent',
        discountValue: 0,
        taxRatePercent: 0,
        taxInclusive: false,
      );
      // Seed suffix 0 so it is already issued.
      await SaleRepository(db).recordSale(
        customerId: null,
        lines: [
          SaleLineInput(
            productId: pid,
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
        receivedBy: 'Seed',
        paidBy: 'Seed',
      );

      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);
      await tester.enterText(
          find.byKey(const ValueKey('fast-receiver')), 'Juma Khamis');
      await tester.enterText(
          find.byKey(const ValueKey('fast-payer')), 'Amina Juma');
      await tester.pumpAndSettle();

      final kumbLine =
          find.byKey(const ValueKey('style-preview-region-reference-1'));
      await tester.ensureVisible(kumbLine);
      await tester.pumpAndSettle();
      await tester.tap(kumbLine);
      await tester.pumpAndSettle();

      expect(find.text('Edit Kumb. Na.'), findsOneWidget);
      expect(find.text(kumbNoPrefix), findsOneWidget);
      final suffixField = find.byKey(const ValueKey('kumb-suffix-field'));

      // Issued suffix 0 is rejected with a plain message, no confirmation.
      await tester.enterText(suffixField, '0');
      await tester.tap(find.byKey(const ValueKey('kumb-suffix-continue')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This Kumb. Na. number is already used. Enter a different number.',
        ),
        findsOneWidget,
      );
      expect(find.text('Use this Kumb. Na. manually?'), findsNothing);

      // Free suffix 7 requires confirmation before accepting.
      await tester.enterText(suffixField, '7');
      await tester.tap(find.byKey(const ValueKey('kumb-suffix-continue')));
      await tester.pumpAndSettle();
      expect(find.text('Use this Kumb. Na. manually?'), findsOneWidget);
      expect(find.textContaining(formatKumbNo(7)), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('kumb-manual-confirm')));
      await tester.pumpAndSettle();

      final preview = tester.widget<ThermalReceiptPreview>(
          find.byType(ThermalReceiptPreview));
      expect(preview.receipt.kumbNo, formatKumbNo(7));
      expect(preview.receipt.qrPayload, startsWith('KUMB:${formatKumbNo(7)}|'));
      expect(find.text('Kumb. Na. ${formatKumbNo(7)}'), findsOneWidget);

      await tester.tap(find.text('Print receipt'));
      await tester.pumpAndSettle();

      final saved = (await SaleRepository(db).todaysSales())
          .firstWhere((s) => s.kumbNo == formatKumbNo(7));
      final receipt = await buildReceipt(db, saved);
      expect(receipt.qrPayload, startsWith('KUMB:${formatKumbNo(7)}|'));
      expect(await SaleRepository(db).peekNextKumbNo(), formatKumbNo(8));
      await closeTestDb(tester, db);
    });

    testWidgets('Kumb. Na. stays automatic until a manual value is confirmed',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);

      final kumbLine =
          find.byKey(const ValueKey('style-preview-region-reference-1'));
      Future<void> tapKumbLine() async {
        await tester.ensureVisible(kumbLine);
        await tester.pumpAndSettle();
        await tester.tap(kumbLine);
        await tester.pumpAndSettle();
      }

      // Submitting the prefilled automatic suffix keeps automatic mode:
      // no confirmation and no manual marker.
      await tapKumbLine();
      await tester.tap(find.byKey(const ValueKey('kumb-suffix-continue')));
      await tester.pumpAndSettle();
      expect(find.text('Use this Kumb. Na. manually?'), findsNothing);
      expect(find.byKey(const ValueKey('kumb-use-automatic')), findsNothing);
      var preview = tester.widget<ThermalReceiptPreview>(
          find.byType(ThermalReceiptPreview));
      expect(preview.receipt.kumbNo, formatKumbNo(0));

      // Accept a manual value, then restore automatic explicitly.
      await tapKumbLine();
      await tester.enterText(
          find.byKey(const ValueKey('kumb-suffix-field')), '9');
      await tester.tap(find.byKey(const ValueKey('kumb-suffix-continue')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('kumb-manual-confirm')));
      await tester.pumpAndSettle();
      preview = tester.widget<ThermalReceiptPreview>(
          find.byType(ThermalReceiptPreview));
      expect(preview.receipt.kumbNo, formatKumbNo(9));

      await tapKumbLine();
      expect(find.byKey(const ValueKey('kumb-use-automatic')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('kumb-use-automatic')));
      await tester.pumpAndSettle();
      preview = tester.widget<ThermalReceiptPreview>(
          find.byType(ThermalReceiptPreview));
      expect(preview.receipt.kumbNo, formatKumbNo(0));
      expect(await db.select(db.counters).get(), isEmpty);
      expect(await SaleRepository(db).peekNextKumbNo(), formatKumbNo(0));
      await closeTestDb(tester, db);
    });

    testWidgets('editor draft: Save returns style; business unchanged',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);
      final before = (await db.getBusiness())!.receiptStyleJson;

      // Open the style editor in draft mode via the button.
      await _scrollTo(tester, find.text('Receipt appearance'));
      await tester.tap(find.text('Receipt appearance'));
      await tester.pumpAndSettle();
      expect(find.text('Receipt style'), findsOneWidget);
      // Change the separator count (default 38 → 39).
      await tester.scrollUntilVisible(
        find.text('Separator lines'),
        300,
        scrollable: _styleEditorScrollable,
      );
      await tester.tap(find.text('Separator lines'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add_circle_outline).first);
      await tester.pumpAndSettle();
      // Save (default: this receipt only).
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Back in the verify sheet; business default untouched.
      expect(find.text('Verify and print'), findsOneWidget);
      expect((await db.getBusiness())!.receiptStyleJson, before);
      await closeTestDb(tester, db);
    });

    testWidgets('tapping a preview region opens the draft editor on that section',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);

      // Tap the JUMLA region on the verify sheet's live preview.
      final totalRegion =
          find.byKey(const ValueKey('style-preview-region-total'));
      await _scrollTo(tester, totalRegion);
      await tester.ensureVisible(totalRegion);
      await tester.pumpAndSettle();
      await tester.tap(totalRegion);
      await tester.pumpAndSettle();

      // The draft editor opened already landed on the JUMLA line section.
      expect(find.text('Receipt style'), findsOneWidget);
      final totalTile = find.byKey(const ValueKey('style-section-total'));
      expect(
        tester.widget<ExpansionTile>(totalTile).controller!.isExpanded,
        isTrue,
      );
      final viewport =
          tester.getRect(find.byKey(const ValueKey('style-editor-scroll')));
      final header = tester.getRect(
        find.descendant(of: totalTile, matching: find.text('JUMLA line')),
      );
      expect(header.top, greaterThanOrEqualTo(viewport.top - 1));
      expect(header.bottom, lessThanOrEqualTo(viewport.bottom + 1));

      // Regions inside the draft editor's sticky preview jump as well.
      final footerRegion =
          find.byKey(const ValueKey('style-preview-region-footer'));
      await tester.ensureVisible(footerRegion);
      await tester.pumpAndSettle();
      await tester.tap(footerRegion);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ExpansionTile>(
                find.byKey(const ValueKey('style-section-footer')))
            .controller!
            .isExpanded,
        isTrue,
      );

      // Draft semantics unchanged: Save returns to the verify sheet and
      // the business default was never touched.
      final before = (await db.getBusiness())!.receiptStyleJson;
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Verify and print'), findsOneWidget);
      expect((await db.getBusiness())!.receiptStyleJson, before);
      await closeTestDb(tester, db);
    });

    testWidgets('verify preview heading opens draft editor with title focused',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);

      final heading = find.byKey(const ValueKey('style-preview-region-title'));
      await tester.ensureVisible(heading);
      await tester.pumpAndSettle();
      await tester.tap(heading);
      await tester.pumpAndSettle();

      expect(find.text('Receipt style'), findsOneWidget);
      final titleTile = find.byKey(const ValueKey('style-section-title'));
      expect(
        tester.widget<ExpansionTile>(titleTile).controller!.isExpanded,
        isTrue,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('style-title-field')))
            .focusNode!
            .hasFocus,
        isTrue,
        reason: 'tapping the verify heading must focus the title input',
      );
      await closeTestDb(tester, db);
    });

    testWidgets('editor text fields update preview live and sync the verify sheet',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);

      // Verify sheet -> editor: fill the parties and item name first, then
      // confirm the editor's controls are bound to those same draft values.
      await tester.enterText(
          find.byKey(const ValueKey('fast-name-0')), 'Mahindi Mbichi');
      await tester.enterText(
          find.byKey(const ValueKey('fast-receiver')), 'Juma Khamis');
      await tester.enterText(
          find.byKey(const ValueKey('fast-payer')), 'Amina Juma');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ThermalReceiptPreview),
          matching: find.text('Mahindi Mbichi'),
        ),
        findsOneWidget,
      );

      await _openDraftEditor(tester);
      expect(find.text('Receipt style'), findsOneWidget);
      final preview = find.byType(ThermalReceiptPreview);

      await _tapEditorRegion(tester, 'businessName');
      expect(
          find.byKey(const ValueKey('style-business-name-field')),
          findsOneWidget);
      await tester.enterText(
          find.byKey(const ValueKey('style-business-name-field')),
          'Biashara Mpya');
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: preview, matching: find.text('BIASHARA MPYA')),
        findsOneWidget,
      );

      await _tapEditorRegion(tester, 'title');
      await tester.enterText(
          find.byKey(const ValueKey('style-title-field')), 'RISITI MAALUM');
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: preview, matching: find.text('RISITI MAALUM')),
        findsOneWidget,
      );

      await _tapEditorRegion(tester, 'itemRows');
      expect(_fieldText(tester, 'style-item-name-0'), 'Mahindi Mbichi');
      await tester.enterText(
          find.byKey(const ValueKey('style-item-name-0')), 'Karanga');
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: preview, matching: find.text('Karanga')),
        findsOneWidget,
      );

      await _tapEditorRegion(tester, 'parties');
      expect(_fieldText(tester, 'style-receiver-field'), 'Juma Khamis');
      expect(_fieldText(tester, 'style-payer-field'), 'Amina Juma');
      await tester.enterText(
          find.byKey(const ValueKey('style-receiver-field')), 'Neema Juma');
      await tester.enterText(
          find.byKey(const ValueKey('style-payer-field')), 'Baraka Juma');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: preview,
          matching: find.text('Mpokea Fedha: Neema Juma'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: preview, matching: find.text('Mlipaji: Baraka Juma')),
        findsOneWidget,
      );

      // Editor -> verify sheet: the same draft controllers now show the
      // edited text there too.
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Verify and print'), findsOneWidget);
      expect(_fieldText(tester, 'fast-name-0'), 'Karanga');
      expect(_fieldText(tester, 'fast-receiver'), 'Neema Juma');
      expect(_fieldText(tester, 'fast-payer'), 'Baraka Juma');
      final verifyPreview = find.byType(ThermalReceiptPreview);
      expect(
        find.descendant(of: verifyPreview, matching: find.text('BIASHARA MPYA')),
        findsOneWidget,
      );
      expect(
        find.descendant(
            of: verifyPreview, matching: find.text('RISITI MAALUM')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: verifyPreview, matching: find.text('Karanga')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: verifyPreview,
          matching: find.text('Mpokea Fedha: Neema Juma'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
            of: verifyPreview, matching: find.text('Mlipaji: Baraka Juma')),
        findsOneWidget,
      );

      // Draft semantics unchanged: the business default stays untouched.
      final business = await db.getBusiness();
      final businessStyle = ReceiptStyle.decode(business!.receiptStyleJson);
      expect(businessStyle.businessNameText, isNull);
      expect(businessStyle.titleText, isNull);

      // Reopening the editor keeps the saved draft style instead of
      // silently reverting to the business default.
      await _openDraftEditor(tester);
      await _tapEditorRegion(tester, 'businessName');
      expect(_fieldText(tester, 'style-business-name-field'), 'Biashara Mpya');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Verify and print'), findsOneWidget);

      // Print: the edited values are saved on the sale and frozen in style.
      await tester.tap(find.text('Print receipt'));
      await tester.pumpAndSettle();
      final sale = (await SaleRepository(db).todaysSales()).single;
      expect(sale.receivedBy, 'Neema Juma');
      expect(sale.paidBy, 'Baraka Juma');
      final items = await SaleRepository(db).itemsForSale(sale.id);
      expect(items.single.name, 'Karanga');
      final frozen = ReceiptStyle.decode(sale.receiptStyleJson);
      expect(frozen.businessNameText, 'Biashara Mpya');
      expect(frozen.titleText, 'RISITI MAALUM');
      final receipt = await buildReceipt(db, sale);
      expect(receipt.businessName, 'Biashara Mpya');
      expect(receipt.style.resolvedTitle, 'RISITI MAALUM');
      await closeTestDb(tester, db);
    });

    testWidgets('editor numeric fields recompute JUMLA live and sync the verify sheet',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);
      await _openDraftEditor(tester);

      final preview = find.byType(ThermalReceiptPreview);
      await _tapEditorRegion(tester, 'numbers');
      expect(_fieldText(tester, 'style-qty-0'), '1');
      expect(_fieldText(tester, 'style-rate-0'), '2000');
      expect(_fieldText(tester, 'style-amount-0'), '2000');

      // Rate 5,000 -> Kiasi and JUMLA recompute live.
      await tester.enterText(
          find.byKey(const ValueKey('style-rate-0')), '5000');
      await tester.pumpAndSettle();
      expect(_fieldText(tester, 'style-amount-0'), '5000');
      expect(tester.widget<ThermalReceiptPreview>(preview).receipt.total.minor,
          500000);
      expect(
        find.descendant(of: preview, matching: find.text('JUMLA: 5,000')),
        findsOneWidget,
      );

      // Idadi 3 -> Kiasi 15,000 and JUMLA recompute live.
      await tester.enterText(
          find.byKey(const ValueKey('style-qty-0')), '3');
      await tester.pumpAndSettle();
      expect(_fieldText(tester, 'style-amount-0'), '15000');
      expect(tester.widget<ThermalReceiptPreview>(preview).receipt.total.minor,
          1500000);
      expect(
        find.descendant(of: preview, matching: find.text('JUMLA: 15,000')),
        findsOneWidget,
      );

      // Kiasi override 12,345 -> JUMLA follows the edited Kiasi.
      await tester.enterText(
          find.byKey(const ValueKey('style-amount-0')), '12345');
      await tester.pumpAndSettle();
      final edited = tester.widget<ThermalReceiptPreview>(preview).receipt;
      expect(edited.lines.single.lineTotal.minor, 1234500);
      expect(edited.total.minor, 1234500);
      expect(
        find.descendant(of: preview, matching: find.text('JUMLA: 12,345')),
        findsOneWidget,
      );

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Verify and print'), findsOneWidget);
      expect(_fieldText(tester, 'fast-qty-0'), '3');
      expect(_fieldText(tester, 'fast-price-0'), '5000');
      expect(_fieldText(tester, 'fast-amount-0'), '12345');
      expect(
        find.descendant(
          of: find.byType(ThermalReceiptPreview),
          matching: find.text('JUMLA: 12,345'),
        ),
        findsOneWidget,
      );

      await tester.enterText(
          find.byKey(const ValueKey('fast-receiver')), 'Juma Khamis');
      await tester.enterText(
          find.byKey(const ValueKey('fast-payer')), 'Amina Juma');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Print receipt'));
      await tester.pumpAndSettle();

      final sale = (await SaleRepository(db).todaysSales()).single;
      expect(sale.subtotalMinor, 1234500);
      expect(sale.totalMinor, 1234500);
      final item = (await SaleRepository(db).itemsForSale(sale.id)).single;
      expect(item.qty, 3);
      expect(item.unitPriceMinor, 500000);
      expect(item.lineTotalMinor, 1234500);
      await closeTestDb(tester, db);
    });

    testWidgets(
        'editor Kumb. Na. field blocks used suffixes and saves a confirmed manual value',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      final product = (await ProductRepository(db).getById(pid))!;
      final repo = SaleRepository(db);

      Future<Sale> seedSale() {
        final totals = Pricing.totals(
          subtotal: Money(product.priceMinor),
          discountEnabled: false,
          discountType: 'percent',
          discountValue: 0,
          taxRatePercent: 0,
          taxInclusive: false,
        );
        return repo.recordSale(
          customerId: null,
          lines: [
            SaleLineInput(
              productId: pid,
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
          receivedBy: 'Seed',
          paidBy: 'Seed',
        );
      }

      // Suffix 0 is issued then voided; suffix 1 is issued. Next auto = 2.
      final voided = await seedSale();
      await repo.voidSale(voided.id, 'test');
      final issued = await seedSale();
      expect(voided.kumbNo, formatKumbNo(0));
      expect(issued.kumbNo, formatKumbNo(1));
      expect(await repo.peekNextKumbNo(), formatKumbNo(2));

      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);
      await tester.enterText(
          find.byKey(const ValueKey('fast-receiver')), 'Juma Khamis');
      await tester.enterText(
          find.byKey(const ValueKey('fast-payer')), 'Amina Juma');
      await tester.pumpAndSettle();

      await _openDraftEditor(tester);
      await _tapEditorRegion(tester, 'reference');
      final kumbField = find.byKey(const ValueKey('style-kumb-suffix-field'));
      expect(kumbField, findsOneWidget);
      final kumbWidget = tester.widget<TextField>(kumbField);
      expect(
        kumbWidget.readOnly,
        isTrue,
        reason: 'Kumb. Na. has no free-text bypass; only the guarded dialog edits it',
      );
      expect(kumbWidget.controller!.text, '2');
      // Typing straight into the read-only field does nothing.
      await tester.enterText(kumbField, '7');
      await tester.pumpAndSettle();
      expect(kumbWidget.controller!.text, '2');
      expect(find.text('Edit Kumb. Na.'), findsNothing);

      await tester.ensureVisible(kumbField);
      await tester.pumpAndSettle();
      await tester.tap(kumbField);
      await tester.pumpAndSettle();
      expect(find.text('Edit Kumb. Na.'), findsOneWidget);
      expect(find.text(kumbNoPrefix), findsOneWidget);
      final suffixField = find.byKey(const ValueKey('kumb-suffix-field'));

      // Voided suffix 0 is rejected (unused across issued + voided).
      await tester.enterText(suffixField, '0');
      await tester.tap(find.byKey(const ValueKey('kumb-suffix-continue')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This Kumb. Na. number is already used. Enter a different number.',
        ),
        findsOneWidget,
      );
      expect(find.text('Use this Kumb. Na. manually?'), findsNothing);

      // Issued suffix 1 is rejected too.
      await tester.enterText(suffixField, '1');
      await tester.tap(find.byKey(const ValueKey('kumb-suffix-continue')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This Kumb. Na. number is already used. Enter a different number.',
        ),
        findsOneWidget,
      );

      // Free suffix 5 requires confirmation, then updates the preview.
      await tester.enterText(suffixField, '5');
      await tester.tap(find.byKey(const ValueKey('kumb-suffix-continue')));
      await tester.pumpAndSettle();
      expect(find.text('Use this Kumb. Na. manually?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('kumb-manual-confirm')));
      await tester.pumpAndSettle();

      expect(kumbWidget.controller!.text, '5');
      final editorPreview =
          tester.widget<ThermalReceiptPreview>(find.byType(ThermalReceiptPreview));
      expect(editorPreview.receipt.kumbNo, formatKumbNo(5));
      expect(
        editorPreview.receipt.qrPayload,
        startsWith('KUMB:${formatKumbNo(5)}|'),
      );
      expect(find.text('Kumb. Na. ${formatKumbNo(5)}'), findsWidgets);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Verify and print'), findsOneWidget);
      final verifyPreview =
          tester.widget<ThermalReceiptPreview>(find.byType(ThermalReceiptPreview));
      expect(verifyPreview.receipt.kumbNo, formatKumbNo(5));
      expect(
        verifyPreview.receipt.qrPayload,
        startsWith('KUMB:${formatKumbNo(5)}|'),
      );

      await tester.tap(find.text('Print receipt'));
      await tester.pumpAndSettle();
      final saved = (await repo.todaysSales())
          .firstWhere((s) => s.kumbNo == formatKumbNo(5));
      final receipt = await buildReceipt(db, saved);
      expect(receipt.qrPayload, startsWith('KUMB:${formatKumbNo(5)}|'));
      // Manual 5 > counter 2 -> the counter advances past it in recordSale.
      expect(await repo.peekNextKumbNo(), formatKumbNo(6));
      await closeTestDb(tester, db);
    });

    testWidgets('editor JUMLA words override updates preview and verify sheet',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);
      await _openDraftEditor(tester);

      final preview = find.byType(ThermalReceiptPreview);
      await _tapEditorRegion(tester, 'total');
      final amountWords = find.text('Amount in words');
      await tester.scrollUntilVisible(
        amountWords,
        200,
        scrollable: _styleEditorScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(amountWords);
      await tester.pumpAndSettle();
      final wordsField = find.byKey(const ValueKey('style-words-field'));
      await tester.scrollUntilVisible(
        wordsField,
        200,
        scrollable: _styleEditorScrollable,
      );
      await tester.pumpAndSettle();
      expect(wordsField, findsOneWidget);
      await tester.enterText(wordsField, 'ELFU MBILI');
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: preview, matching: find.textContaining('ELFU MBILI')),
        findsOneWidget,
      );

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Verify and print'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ThermalReceiptPreview),
          matching: find.textContaining('ELFU MBILI'),
        ),
        findsOneWidget,
      );
      // Draft: the business default style stays untouched.
      final business = await db.getBusiness();
      expect(
        ReceiptStyle.decode(business!.receiptStyleJson).wordsOverride,
        isNull,
      );
      await closeTestDb(tester, db);
    });

    testWidgets('draft style override is frozen on the sale only',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);

      await _scrollTo(tester, find.text('Receipt appearance'));
      await tester.tap(find.text('Receipt appearance'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Separator lines'),
        300,
        scrollable: _styleEditorScrollable,
      );
      await tester.tap(find.text('Separator lines'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add_circle_outline).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Back in the verify sheet; the list kept its scroll position, so
      // scroll to the top to bring the receiver/payer fields back.
      await tester.drag(find.byKey(const ValueKey('fast-print-scroll')),
          const Offset(0, 2000));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('fast-receiver')), 'Juma Khamis');
      await tester.enterText(
          find.byKey(const ValueKey('fast-payer')), 'Amina Juma');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Print receipt'));
      await tester.pumpAndSettle();

      final sale = (await SaleRepository(db).todaysSales()).single;
      final frozen = ReceiptStyle.decode(sale.receiptStyleJson);
      expect(frozen.separator.count, 39);
      final business = await db.getBusiness();
      expect(ReceiptStyle.decode(business!.receiptStyleJson).separator.count,
          38, reason: 'business default stays untouched');
      await closeTestDb(tester, db);
    });

    testWidgets('use-as-default ON writes the business style on editor save',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);

      await _scrollTo(tester, find.text('Receipt appearance'));
      await tester.tap(find.text('Receipt appearance'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('This and future receipts'),
        300,
        scrollable: _styleEditorScrollable,
      );
      await tester.tap(find.text('This and future receipts'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Separator lines'),
        300,
        scrollable: _styleEditorScrollable,
      );
      await tester.tap(find.text('Separator lines'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add_circle_outline).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final business = await db.getBusiness();
      expect(ReceiptStyle.decode(business!.receiptStyleJson).separator.count,
          39, reason: 'use-as-default writes the business style on save');
      await closeTestDb(tester, db);
    });

    testWidgets('printer row shows "No printer" when none is connected',
        (tester) async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      await _pumpHal(tester, db);
      await _openFastPrint(tester, db, pid);
      await _scrollTo(tester, find.text('Printer'));
      expect(find.text('Printer'), findsOneWidget);
      expect(find.text('No printer'), findsOneWidget);
      await closeTestDb(tester, db);
    });

    test('recordSale styleOverride freezes only that sale', () async {
      final db = await _halDb();
      final pid =
          await insertTestProduct(db, name: 'Mahindi', priceMinor: 200000);
      final product = (await ProductRepository(db).getById(pid))!;
      final totals = Pricing.totals(
        subtotal: Money(product.priceMinor),
        discountEnabled: false,
        discountType: 'percent',
        discountValue: 0,
        taxRatePercent: 0,
        taxInclusive: false,
      );
      final custom = ReceiptStyle.halmashauriDefault()
          .copyWith(separator: const SeparatorStyle(count: 41));
      final sale = await SaleRepository(db).recordSale(
        customerId: null,
        lines: [
          SaleLineInput(
            productId: pid,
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
        receivedBy: 'R',
        paidBy: 'P',
        styleOverride: custom.encode(),
      );
      expect(ReceiptStyle.decode(sale.receiptStyleJson).separator.count, 41);
      final business = await db.getBusiness();
      expect(ReceiptStyle.decode(business!.receiptStyleJson).separator.count,
          38, reason: 'no override => business default unchanged');
      await db.close();
    });
  });
}
