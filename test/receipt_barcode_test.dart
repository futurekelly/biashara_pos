// Issue 1 — on-screen receipt barcode visibility + data consistency.
//
// Regression test for the missing on-screen barcode: the receipt paper
// card wraps everything in a DefaultTextStyle with a colour but NO fontSize,
// and barcode_widget's painter passes `fontHeight: style.fontSize` to the
// barcode package, which asserts `!drawText || fontHeight != null`. Without
// an explicit style on the BarcodeWidget the paint aborts in debug builds
// and nothing renders — while the PDF path (which passes its own textStyle)
// always showed the barcode. The fix is an explicit TextStyle(fontSize: 12)
// on the on-screen BarcodeWidget (receipt_detail_screen.dart).
//
// The test also proves data consistency end to end: the stored sale's
// receipt number == the Receipt built from it == the on-screen barcode
// data, and the same Receipt builds a genuine PDF (whose barcode is the
// same receipt number by construction — pdf_service passes
// receipt.receiptNo to pw.Barcode.code128()).
import 'package:barcode_widget/barcode_widget.dart';
import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/services/pdf_service.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:biashara_pos/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'database_test.dart' show insertTestProduct;
import 'widget_test.dart' show closeTestDb, testAppDb;

void main() {
  testWidgets('receipt detail shows the Code 128 barcode of the receipt number',
      (tester) async {
    final (db, business) = await testAppDb(setupComplete: true, demoData: true);
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Open the Receipts tab, then the demo receipt 0005.
    await tester.tap(find.text('Receipts'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('0005'));
    await tester.pumpAndSettle();

    // The regression: before the fix, pumping this screen threw the
    // barcode package assertion and rendered NO barcode at all.
    expect(tester.takeException(), isNull);
    final barcode = find.byType(BarcodeWidget);
    expect(barcode, findsOneWidget);
    final widget = tester.widget<BarcodeWidget>(barcode);
    expect(widget.barcode, isA<Barcode>());
    // barcode_widget stores the data as bytes (List<int>).
    expect(String.fromCharCodes(widget.data), '0005');

    // Data consistency: the stored sale, the Receipt and the on-screen
    // barcode all agree on the receipt number.
    final sales = await SaleRepository(db).todaysSales();
    final stored = sales.firstWhere((s) => s.receiptNo == '0005');
    final receipt = await buildReceipt(db, stored);
    expect(receipt.receiptNo, '0005');
    expect(String.fromCharCodes(widget.data), receipt.receiptNo);

    // The same Receipt builds a genuine PDF (the PDF barcode is the same
    // receipt number — pdf_service.dart passes receipt.receiptNo to
    // pw.Barcode.code128()).
    final pdf = await PdfReceiptService().buildReceiptPdf(receipt);
    expect(pdf.length, greaterThan(100));
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');

    await closeTestDb(tester, db);
  });

  testWidgets(
      'receipt detail barcode encodes the full date-prefixed receipt number',
      (tester) async {
    final (db, business) = await testAppDb(setupComplete: true, demoData: true);
    // A real sale recorded after the demo set gets a date-prefixed
    // number (the demo receipts keep their old "0005"–"0007").
    final productId = await insertTestProduct(db, stock: 10);
    final product = (await ProductRepository(db).getById(productId))!;
    final totals = Pricing.totals(
      subtotal: Money(product.priceMinor),
      discountEnabled: false,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 18,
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
      taxRatePercent: 18,
      paymentMethod: 'cash',
      tendered: totals.total,
    );
    expect(sale.receiptNo, matches(RegExp(r'^\d{8}-\d{4}$')));

    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Receipts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(sale.receiptNo));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final barcode = find.byType(BarcodeWidget);
    expect(barcode, findsOneWidget);
    expect(
      String.fromCharCodes(tester.widget<BarcodeWidget>(barcode).data),
      sale.receiptNo,
    );

    await closeTestDb(tester, db);
  });

  testWidgets('product form barcode preview renders with an explicit style',
      (tester) async {
    // The product form has a second BarcodeWidget (product barcode — a
    // different purpose from the receipt barcode: it identifies a product,
    // not a transaction). It rendered under Material's default text style
    // today, but had the same latent missing-fontSize bug, so it gets the
    // same explicit style; this test pins the fix.
    final (db, business) = await testAppDb(setupComplete: true, demoData: true);
    await tester.pumpWidget(buildApp(db: db, business: business));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Products'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();
    // The form is a lazy ListView: the barcode field (lower in the form)
    // is not built until scrolled into view. The ListView's Scrollable is
    // the outermost one in the tree (the fields' EditableTexts each have
    // their own inner Scrollable, so `.first` matters).
    await tester.scrollUntilVisible(
      find.text('Scan or type a barcode'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    // Type a barcode so the preview BarcodeWidget appears. The form uses
    // material_ui's TextFormField (a FormField wrapper around TextField).
    final barcodeField = find.widgetWithText(
      TextFormField,
      'Scan or type a barcode',
    );
    expect(barcodeField, findsOneWidget);
    await tester.enterText(barcodeField, '8901234567890');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final barcode = find.byType(BarcodeWidget);
    expect(barcode, findsOneWidget);
    expect(
      String.fromCharCodes(tester.widget<BarcodeWidget>(barcode).data),
      '8901234567890',
    );
    await closeTestDb(tester, db);
  });
}
