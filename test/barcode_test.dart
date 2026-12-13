// Day 2 corrections §5: real Code 128 barcodes, stored on the product
// record, looked up by the scanner. §1: services need no barcode.
import 'package:barcode_widget/barcode_widget.dart';
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'database_test.dart' show insertTestProduct, openTestDb;

void main() {
  late AppDatabase db;

  setUp(() async {
    db = await openTestDb();
  });

  tearDown(() async {
    await db.close();
  });

  test('getByBarcode finds the product by its stored code', () async {
    final id = await insertTestProduct(db, barcode: 'BC123456789');
    final found = await ProductRepository(db).getByBarcode('BC123456789');
    expect(found, isNotNull);
    expect(found!.id, id);
    expect(found.name, 'Sukari 1kg');
  });

  test('getByBarcode returns null for an unknown code', () async {
    await insertTestProduct(db, barcode: 'BC123456789');
    expect(await ProductRepository(db).getByBarcode('BC000000000'), isNull);
  });

  test('a service can be stored with no barcode', () async {
    final id = await insertTestProduct(db, isService: true, stock: 0);
    final service = (await ProductRepository(db).getById(id))!;
    expect(service.isService, isTrue);
    expect(service.barcode, isNull);
    expect(service.stock, 0);
  });

  testWidgets('a Code 128 barcode widget renders for a receipt number',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BarcodeWidget(
            barcode: Barcode.code128(),
            data: '0008',
            width: 200,
            height: 56,
          ),
        ),
      ),
    );
    expect(find.byType(BarcodeWidget), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
