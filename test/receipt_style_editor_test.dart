// Receipt style editor: saving, canceling, per-sale freezing and the
// "use as default" toggle. These exercise the real screen through GoRouter.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/receipt_style.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:biashara_pos/features/receipts/thermal_receipt_preview.dart'
    show ThermalReceiptPreview;
import 'package:biashara_pos/main.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'database_test.dart' show insertTestProduct, openTestDb;
import 'widget_test.dart' show closeTestDb;

Future<AppDatabase> _business(AppDatabase db) async {
  await (db.update(db.businesses)..where((t) => t.id.equals(1))).write(
    const BusinessesCompanion(
      name: Value('Halmashauri ya Juma'),
      businessType: Value('halmashauri'),
      setupComplete: Value(true),
      isSample: Value(false),
      taxRatePercent: Value(0),
      discountEnabled: Value(false),
    ),
  );
  return db;
}

Future<int> _recordSale(AppDatabase db) async {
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
  return sale.id;
}

Future<void> _openEditor(
  WidgetTester tester,
  AppDatabase db, {
  int? saleId,
}) async {
  final business = await db.getBusiness();
  await tester.pumpWidget(buildApp(db: db, business: business));
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(NavigationBar));
  final path = saleId == null
      ? '/settings/receipt-style'
      : '/receipts/$saleId/style';
  // push, not go: the editor must sit on top of the shell so Save can pop
  // back and an unsaved edit can be discarded with the back button.
  GoRouter.of(context).push(path);
  await tester.pumpAndSettle();
}

/// The editor's scrolling section list. The sticky preview has its own
/// inner scroll view above it, so tests target the section list by key.
final Finder _editorScrollable = find.descendant(
  of: find.byKey(const ValueKey('style-editor-scroll')),
  matching: find.byType(Scrollable),
).first;

Finder _region(String name) =>
    find.byKey(ValueKey('style-preview-region-$name'));

Finder _section(String name) => find.byKey(ValueKey('style-section-$name'));

bool _isExpanded(WidgetTester tester, String name) =>
    tester.widget<ExpansionTile>(_section(name)).controller!.isExpanded;

/// Scrolls the editor's section list until [finder] is visible.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: _editorScrollable,
  );
  await tester.pumpAndSettle();
}

/// Scrolls the sticky preview to the region, taps it, and lets the jump
/// (expand + scroll + highlight fade) settle.
Future<void> _tapPreviewRegion(WidgetTester tester, String name) async {
  final region = _region(name);
  await tester.ensureVisible(region);
  await tester.pumpAndSettle();
  await tester.tap(region);
  await tester.pumpAndSettle();
}

/// Expands the separator section and increments its character count once.
Future<void> _bumpSeparator(WidgetTester tester) async {
  await _scrollTo(tester, find.text('Separator lines'));
  await tester.tap(find.text('Separator lines'));
  await tester.pumpAndSettle();
  final add = find.byIcon(Icons.add_circle_outline).first;
  await _scrollTo(tester, add);
  await tester.tap(add);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('saving from Settings persists the business default',
      (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);
    expect(tester.takeException(), isNull);
    // The live preview is at the top, before any scrolling disposes it.
    expect(find.byType(ThermalReceiptPreview), findsOneWidget);

    await _bumpSeparator(tester);
    await _save(tester);

    final saved = await db.getBusiness();
    expect(
      ReceiptStyle.decode(saved!.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count + 1,
    );
    await closeTestDb(tester, db);
  });

  testWidgets('Cancel/back discards an unsaved edit', (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);
    await _bumpSeparator(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();

    final business = await db.getBusiness();
    expect(
      ReceiptStyle.decode(business!.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count,
    );
    await closeTestDb(tester, db);
  });

  testWidgets('per-sale save freezes the sale and leaves the business alone',
      (tester) async {
    final db = await _business(await openTestDb());
    final saleId = await _recordSale(db);
    await _openEditor(tester, db, saleId: saleId);
    expect(tester.takeException(), isNull);

    await _bumpSeparator(tester);
    await _save(tester);

    final sale = await SaleRepository(db).getById(saleId);
    expect(sale!.receiptStyleJson, isNotNull);
    expect(
      ReceiptStyle.decode(sale.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count + 1,
    );

    final business = await db.getBusiness();
    expect(
      ReceiptStyle.decode(business!.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count,
      reason: 'the business default stays untouched',
    );

    await closeTestDb(tester, db);
  });

  testWidgets('"Use as default" also updates the business on a sale save',
      (tester) async {
    final db = await _business(await openTestDb());
    final saleId = await _recordSale(db);
    await _openEditor(tester, db, saleId: saleId);

    await _scrollTo(tester, find.text('This and future receipts'));
    await tester.tap(find.text('This and future receipts'));
    await tester.pumpAndSettle();
    await _bumpSeparator(tester);
    await _save(tester);

    final sale = await SaleRepository(db).getById(saleId);
    expect(
      ReceiptStyle.decode(sale!.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count + 1,
    );
    final business = await db.getBusiness();
    expect(
      ReceiptStyle.decode(business!.receiptStyleJson).separator.count,
      ReceiptStyle.halmashauriDefault().separator.count + 1,
      reason: 'use-as-default writes the business style too',
    );

    await closeTestDb(tester, db);
  });

  testWidgets('Reset to default restores the shipped style', (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);
    await _bumpSeparator(tester);
    await _scrollTo(tester, find.text('Reset to default'));
    await tester.tap(find.text('Reset to default'));
    await tester.pumpAndSettle();
    // Reset now asks for confirmation before wiping customizations.
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    await _save(tester);

    final business = await db.getBusiness();
    expect(ReceiptStyle.decode(business!.receiptStyleJson),
        ReceiptStyle.halmashauriDefault());
    await closeTestDb(tester, db);
  });

  testWidgets('sticky preview stays pinned and updates live', (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);
    expect(tester.takeException(), isNull);
    final preview = find.byType(ThermalReceiptPreview);
    final panel = find.byKey(const ValueKey('style-preview-panel'));
    expect(preview, findsOneWidget);
    expect(panel, findsOneWidget);
    final pinnedPanel = tester.getRect(panel);
    final pinnedCard = tester.getRect(preview);
    double listOffset() =>
        tester.state<ScrollableState>(_editorScrollable).position.pixels;

    // Scroll the section list down: the list actually moves while the
    // sticky panel and the preview card inside it stay exactly where they
    // were (the pinned thing is the panel, not the scrollable card content).
    await tester.drag(_editorScrollable, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(listOffset(), greaterThan(0));
    expect(preview, findsOneWidget);
    expect(tester.getRect(panel), pinnedPanel);
    expect(tester.getRect(preview), pinnedCard);

    // Back to the top: tap the separator region, expand and bump the
    // count once. The tap helper scrolls the preview's own height-capped
    // viewport so the region is reachable (that legitimately shifts the
    // card content inside the viewport); the pinned panel must not move.
    await tester.drag(_editorScrollable, const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(listOffset(), 0);
    await _tapPreviewRegion(tester, 'separator');
    expect(_isExpanded(tester, 'separator'), isTrue);
    expect(tester.getRect(panel), pinnedPanel);
    final jumpedCardTop = tester.getRect(preview).top;

    // Bump the separator count once: the preview reflects the draft live,
    // and neither the jump nor the rebuild moves the preview card.
    final add = find.byIcon(Icons.add_circle_outline).first;
    await _scrollTo(tester, add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(listOffset(), greaterThan(0));
    // The thermal grid prints the separator rule at four places.
    expect(
      find.descendant(of: preview, matching: find.text('*' * 39)),
      findsNWidgets(4),
    );
    expect(tester.getRect(panel), pinnedPanel);
    expect(tester.getRect(preview).top, jumpedCardTop);
    await closeTestDb(tester, db);
  });

  testWidgets('tapping a preview region jumps to and highlights its section',
      (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);

    final region = _region('qr');
    await tester.ensureVisible(region);
    await tester.pumpAndSettle();
    await tester.tap(region);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    // Expanded and highlighted right away.
    expect(_isExpanded(tester, 'qr'), isTrue);
    expect(find.byKey(const ValueKey('style-highlight-qr')), findsOneWidget);

    await tester.pumpAndSettle();
    // The highlight is brief and then removed.
    expect(find.byKey(const ValueKey('style-highlight-qr')), findsNothing);
    // The section landed inside the scrolling list viewport.
    final viewport =
        tester.getRect(find.byKey(const ValueKey('style-editor-scroll')));
    final header = tester.getRect(
      find.descendant(of: _section('qr'), matching: find.text('QR code')),
    );
    expect(header.top, greaterThanOrEqualTo(viewport.top - 1));
    expect(header.bottom, lessThanOrEqualTo(viewport.bottom + 1));

    // Tapping the same preview region again flashes the highlight again.
    await tester.tap(_region('qr'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byKey(const ValueKey('style-highlight-qr')), findsOneWidget);
    await tester.pumpAndSettle();
    await closeTestDb(tester, db);
  });

  testWidgets('tapping the preview heading expands Title and focuses its field',
      (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);

    await _tapPreviewRegion(tester, 'title');
    expect(_isExpanded(tester, 'title'), isTrue);
    final titleField = find.byKey(const ValueKey('style-title-field'));
    expect(titleField, findsOneWidget);
    expect(
      tester.widget<TextField>(titleField).focusNode!.hasFocus,
      isTrue,
      reason: 'tapping the preview heading must focus the title field',
    );

    await tester.enterText(titleField, 'RISITI MAALUM');
    await tester.pumpAndSettle();
    expect(find.text('RISITI MAALUM'), findsWidgets);
    await closeTestDb(tester, db);
  });

  testWidgets(
      'business-name field updates preview and persists; sale-only fields stay out',
      (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);

    await _tapPreviewRegion(tester, 'businessName');
    expect(_isExpanded(tester, 'businessName'), isTrue);
    final businessField =
        find.byKey(const ValueKey('style-business-name-field'));
    expect(businessField, findsOneWidget);
    await tester.enterText(businessField, 'JINA LA RISITI');
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ThermalReceiptPreview),
        matching: find.text('JINA LA RISITI'),
      ),
      findsOneWidget,
    );

    // Sale-only draft fields do not appear without a verify-sheet draft.
    await _tapPreviewRegion(tester, 'reference');
    expect(find.byKey(const ValueKey('style-kumb-suffix-field')), findsNothing);
    await _tapPreviewRegion(tester, 'itemRows');
    expect(find.byKey(const ValueKey('style-item-name-0')), findsNothing);
    await _tapPreviewRegion(tester, 'parties');
    expect(find.byKey(const ValueKey('style-receiver-field')), findsNothing);

    // Sections with no text value get no fake placeholder field.
    await _tapPreviewRegion(tester, 'separator');
    expect(
      find.descendant(
        of: _section('separator'),
        matching: find.byType(TextField),
      ),
      findsNothing,
      reason: 'separator has no text value to type',
    );
    // The default style has no Maelezo divider line in the preview, so
    // open that section from the list.
    await _scrollTo(tester, find.text('Divider under Maelezo'));
    await tester.tap(find.text('Divider under Maelezo'));
    await tester.pumpAndSettle();
    expect(_isExpanded(tester, 'divider'), isTrue);
    expect(
      find.descendant(
        of: _section('divider'),
        matching: find.byType(TextField),
      ),
      findsNothing,
      reason: 'divider has no text value to type',
    );
    await _tapPreviewRegion(tester, 'qr');
    expect(
      find.descendant(
        of: _section('qr'),
        matching: find.byType(TextField),
      ),
      findsNothing,
      reason: 'QR has no text value to type',
    );

    await _save(tester);
    final business = await db.getBusiness();
    expect(
      ReceiptStyle.decode(business!.receiptStyleJson).businessNameText,
      'JINA LA RISITI',
    );
    await closeTestDb(tester, db);
  });

  testWidgets('the sticky preview can be collapsed and shown again',
      (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);
    expect(find.byType(ThermalReceiptPreview), findsOneWidget);

    await tester.tap(find.text('Hide preview'));
    await tester.pumpAndSettle();
    expect(find.byType(ThermalReceiptPreview), findsNothing);

    await tester.tap(find.text('Show preview'));
    await tester.pumpAndSettle();
    expect(find.byType(ThermalReceiptPreview), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('per-sale editor: preview taps jump, per-sale save still freezes',
      (tester) async {
    final db = await _business(await openTestDb());
    final saleId = await _recordSale(db);
    await _openEditor(tester, db, saleId: saleId);
    expect(tester.takeException(), isNull);

    await _tapPreviewRegion(tester, 'numbers');
    expect(_isExpanded(tester, 'numbers'), isTrue);
    // Jumping did not change the data or semantics: Save still writes this
    // sale only, and the business default stays untouched.
    await _save(tester);
    final sale = await SaleRepository(db).getById(saleId);
    expect(ReceiptStyle.decode(sale!.receiptStyleJson),
        ReceiptStyle.halmashauriDefault());
    final business = await db.getBusiness();
    expect(ReceiptStyle.decode(business!.receiptStyleJson),
        ReceiptStyle.halmashauriDefault());
    await closeTestDb(tester, db);
  });

  testWidgets('per-sale editor preview loads the actual sale', (tester) async {
    final db = await _business(await openTestDb());
    final saleId = await _recordSale(db);
    final sale = (await SaleRepository(db).getById(saleId))!;
    await _openEditor(tester, db, saleId: saleId);
    expect(tester.takeException(), isNull);

    final preview = find.byType(ThermalReceiptPreview);
    // Real sale data, not the canned 'Mahindi' sample: the recorded sale is
    // Sukari 1kg at 2,800 with its own Kumb. Na. and Na.
    expect(find.descendant(of: preview, matching: find.text('Sukari 1kg')),
        findsOneWidget);
    expect(find.descendant(of: preview, matching: find.text('Mahindi')),
        findsNothing);
    expect(
      find.descendant(of: preview, matching: find.text('Na. ${sale.naRef!}')),
      findsOneWidget,
    );
    expect(
      find.descendant(
          of: preview, matching: find.text('Kumb. Na. ${sale.kumbNo!}')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: preview,
        matching: find.textContaining('72C87034-2F1F-40E5-A9B8-6E0FCF4816D3'),
      ),
      findsNothing,
      reason: 'the sample Na. must not appear on a real sale preview',
    );
    expect(
      find.descendant(of: preview, matching: find.textContaining('2,800')),
      findsWidgets,
    );

    // The draft style still applies live on top of the real sale receipt.
    await _bumpSeparator(tester);
    expect(
      find.descendant(of: preview, matching: find.text('*' * 39)),
      findsNWidgets(4),
    );
    await closeTestDb(tester, db);
  });

  testWidgets('editor sections follow the printed receipt order',
      (tester) async {
    final db = await _business(await openTestDb());
    await _openEditor(tester, db);

    // The enum itself is the printed top-to-bottom order.
    expect(
      ReceiptStyleSection.values.map((s) => s.name).toList(),
      const [
        'header',
        'businessName',
        'separator',
        'title',
        'reference',
        'date',
        'voided',
        'itemsHeader',
        'divider',
        'itemRows',
        'numbers',
        'total',
        'parties',
        'qr',
        'footer',
      ],
    );
    // The editor lists its tiles in exactly that order.
    var previousTop = double.negativeInfinity;
    for (final section in ReceiptStyleSection.values) {
      final top = tester.getRect(_section(section.name)).top;
      expect(top, greaterThan(previousTop),
          reason: '${section.name} should appear after the previous section');
      previousTop = top;
    }
    await closeTestDb(tester, db);
  });
}
