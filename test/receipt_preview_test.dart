// Issue 2 — thermal receipt preview scaling on a phone-sized screen.
//
// Without a maxPageWidth, PdfPreview renders the page at the full screen
// width: a 58mm thermal page (148pt) is blown up to ~344px on a 360px
// phone, a 2.3x scale, so 9pt text appears ~21pt and the receipt is far
// taller than the screen. The fix caps the on-screen width per layout
// (thermal58 = 244, thermal80 = 336, A4 = uncapped) while the PDF page
// dimensions themselves are untouched.
//
// Note: in a widget test the `printing` plugin cannot raster the PDF (no
// platform channel), so the preview shows its error/loading state instead
// of the rastered page. That is fine here: the test asserts the layout
// constraint (maxPageWidth) and that no overflow exception escapes —
// not the rastered image.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import 'widget_test.dart' show closeTestDb, testAppDb;

Future<AppDatabase> _openPreview(WidgetTester tester) async {
  final (db, business) = await testAppDb(setupComplete: true, demoData: true);
  await tester.pumpWidget(buildApp(db: db, business: business));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Receipts'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('0005'));
  await tester.pumpAndSettle();
  // Share and Download both open the PDF preview screen. Do NOT use
  // pumpAndSettle here: PdfPreview shows a loading spinner while it
  // rasterises, and in a widget test the `printing` plugin has no platform
  // channel, so the spinner never settles. Bounded pumps are enough: the
  // PdfPreview widget (and its maxPageWidth) is in the tree either way.
  await tester.tap(find.text('Download'));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  expect(find.byType(PdfPreview), findsOneWidget);
  return db;
}

void main() {
  testWidgets('thermal previews are capped to a realistic width on a phone',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _openPreview(tester);
    expect(tester.takeException(), isNull);

    // Default layout is A4: no cap (a full-width page).
    expect(
      tester.widget<PdfPreview>(find.byType(PdfPreview)).maxPageWidth,
      isNull,
    );

    // 58mm thermal: capped at 300 (58mm at ~5.2 logical px per mm).
    await tester.tap(find.text('58 mm'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<PdfPreview>(find.byType(PdfPreview)).maxPageWidth,
      300,
    );

    // 80mm thermal: the design cap is 414, but on a 360px phone the
    // screen-width clamp (360 − 32 = 328) applies first. On a wide enough
    // screen the full 414/300 = 1.38 paper ratio is preserved.
    await tester.tap(find.text('80 mm'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<PdfPreview>(find.byType(PdfPreview)).maxPageWidth,
      328,
    );

    // The preview fits within the 360px screen in both thermal layouts.
    final previewBox = tester.getRect(find.byType(PdfPreview));
    expect(previewBox.width, lessThanOrEqualTo(360));

    await closeTestDb(tester, db);
  });

  testWidgets('wide screens use the full 300/414 thermal preview caps',
      (tester) async {
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _openPreview(tester);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('58 mm'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester.widget<PdfPreview>(find.byType(PdfPreview)).maxPageWidth,
      300,
    );

    await tester.tap(find.text('80 mm'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester.widget<PdfPreview>(find.byType(PdfPreview)).maxPageWidth,
      414,
    );

    await closeTestDb(tester, db);
  });
}
