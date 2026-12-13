// Day 3: printer service behaviour with a fake Bluetooth adapter.
//
// Hardware is NOT tested here — no real printer or phone exists in this
// VM. These tests prove the driver/notifier logic: connect, disconnect,
// test print, reprint, and every graceful error state, against a fake
// that records exactly what was sent.
import 'package:biashara_pos/core/data/app_database.dart';
import 'package:biashara_pos/core/data/receipt.dart';
import 'package:biashara_pos/core/data/repositories.dart';
import 'package:biashara_pos/core/providers/providers.dart';
import 'package:biashara_pos/core/services/pos_printer_adapter.dart';
import 'package:biashara_pos/core/services/printer_driver.dart';
import 'package:biashara_pos/core/utils/money.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_universal_printer/pos_universal_printer.dart' as pos;

import 'database_test.dart' show insertTestProduct, openTestDb;

class FakePosPrinterAdapter implements PosPrinterAdapter {
  var connected = false;
  var failConnect = false;
  var failPrint = false;
  List<pos.PrinterDevice> scanned = [];
  pos.PrinterDevice? registered;
  final sentBuilders = <pos.EscPosBuilder>[];

  @override
  Future<List<pos.PrinterDevice>> scanBluetooth({
    Duration timeout = const Duration(seconds: 12),
  }) async =>
      scanned;

  @override
  Future<void> registerDevice(pos.PrinterDevice device) async {
    if (failConnect) {
      throw StateError('Could not connect to ${device.name}');
    }
    registered = device;
    connected = true;
  }

  @override
  Future<void> printEscPos(pos.EscPosBuilder builder) async {
    if (failPrint || !connected) {
      throw StateError('Printer not connected');
    }
    sentBuilders.add(builder);
  }

  @override
  bool get isConnected => connected;

  @override
  Future<void> disconnect() async {
    connected = false;
    registered = null;
  }
}

Future<Receipt> _recordedReceipt(AppDatabase db) async {
  final productId = await insertTestProduct(db, stock: 10);
  final product = (await ProductRepository(db).getById(productId))!;
  final totals = Pricing.totals(
    subtotal: Money(product.priceMinor),
    discountEnabled: true,
    discountType: 'percent',
    discountValue: 5,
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
    discountValue: 5,
    taxRatePercent: 18,
    paymentMethod: 'cash',
    tendered: totals.total,
  );
  return buildReceipt(db, sale);
}

String _printable(List<int> bytes) {
  final buf = StringBuffer();
  for (final unit in bytes) {
    if (unit >= 32 && unit < 127) buf.writeCharCode(unit);
  }
  return buf.toString();
}

void main() {
  group('NormalPrinter with a fake adapter', () {
    late FakePosPrinterAdapter fake;
    late NormalPrinter driver;

    setUp(() {
      fake = FakePosPrinterAdapter();
      driver = NormalPrinter(adapter: fake, paperWidthMm: 80);
    });

    test('printReceipt without a connection throws, never fakes a print',
        () async {
      final db = await openTestDb();
      final receipt = await _recordedReceipt(db);
      await expectLater(driver.printReceipt(receipt), throwsStateError);
      expect(fake.sentBuilders, isEmpty);
      await db.close();
    });

    test('connect then printReceipt sends the recorded sale', () async {
      final db = await openTestDb();
      final receipt = await _recordedReceipt(db);
      await driver.connect(
        const PrinterDevice(
          name: 'XPrinter XP-58',
          address: 'AA:BB:CC:DD:EE:FF',
          type: 'bluetooth',
        ),
      );
      expect(await driver.isConnected, isTrue);
      expect(fake.registered?.address, 'AA:BB:CC:DD:EE:FF');
      await driver.printReceipt(receipt);
      expect(fake.sentBuilders, hasLength(1));
      final text = _printable(fake.sentBuilders.single.build());
      expect(text, contains('Sukari 1kg'));
      expect(text, contains('TSH 3,139'));
      expect(text, contains('ASANTE - THANK YOU'));
      await db.close();
    });

    test('reprint sends the same receipt again', () async {
      final db = await openTestDb();
      final receipt = await _recordedReceipt(db);
      await driver.connect(
        const PrinterDevice(
          name: 'XPrinter XP-58',
          address: 'AA:BB:CC:DD:EE:FF',
          type: 'bluetooth',
        ),
      );
      await driver.printReceipt(receipt);
      await driver.printReceipt(receipt);
      expect(fake.sentBuilders, hasLength(2));
      await db.close();
    });

    test('testPrint sends the test page, not a sale', () async {
      await driver.connect(
        const PrinterDevice(
          name: 'XPrinter XP-58',
          address: 'AA:BB:CC:DD:EE:FF',
          type: 'bluetooth',
        ),
      );
      await driver.testPrint();
      expect(fake.sentBuilders, hasLength(1));
      final text = _printable(fake.sentBuilders.single.build());
      expect(text, contains('Test print'));
      expect(text, contains('BIASHARA POS'));
    });

    test('disconnect clears the connection; printing then throws', () async {
      await driver.connect(
        const PrinterDevice(
          name: 'XPrinter XP-58',
          address: 'AA:BB:CC:DD:EE:FF',
          type: 'bluetooth',
        ),
      );
      await driver.disconnect();
      expect(await driver.isConnected, isFalse);
      expect(driver.connectedDevice, isNull);
      final db = await openTestDb();
      final receipt = await _recordedReceipt(db);
      await expectLater(driver.printReceipt(receipt), throwsStateError);
      await db.close();
    });

    test('failed connect does not claim a connection', () async {
      fake.failConnect = true;
      await expectLater(
        driver.connect(
          const PrinterDevice(
            name: 'Dead Printer',
            address: '00:00:00:00:00:00',
            type: 'bluetooth',
          ),
        ),
        throwsStateError,
      );
      expect(await driver.isConnected, isFalse);
    });

    test('discoverPrinters maps plugin devices to app devices', () async {
      fake.scanned = [
        pos.PrinterDevice(
          id: 'AA:BB:CC:DD:EE:FF',
          name: 'XPrinter XP-58',
          type: pos.PrinterType.bluetooth,
          address: 'AA:BB:CC:DD:EE:FF',
        ),
      ];
      final found = await driver.discoverPrinters();
      expect(found, hasLength(1));
      expect(found.single.name, 'XPrinter XP-58');
      expect(found.single.address, 'AA:BB:CC:DD:EE:FF');
      expect(found.single.type, 'bluetooth');
    });

    test('58mm paper width is honoured by the driver', () async {
      driver.paperWidthMm = 58;
      final db = await openTestDb();
      final receipt = await _recordedReceipt(db);
      await driver.connect(
        const PrinterDevice(
          name: 'XPrinter XP-58',
          address: 'AA:BB:CC:DD:EE:FF',
          type: 'bluetooth',
        ),
      );
      await driver.printReceipt(receipt);
      final bytes = fake.sentBuilders.single.build();
      // The 58mm layout uses the 32-char column width (see
      // escpos_receipt_test for the line-length assertions).
      expect(bytes, isNotEmpty);
      await db.close();
    });
  });

  group('FiscalPrinter stays a phase-2 stub', () {
    test('every method throws the Phase 2 message', () async {
      final fiscal = FiscalPrinter();
      expect(await fiscal.isConnected, isFalse);
      try {
        await fiscal.connect(
          const PrinterDevice(name: 'x', address: 'y', type: 'bluetooth'),
        );
        fail('connect should throw');
      } on UnimplementedError catch (e) {
        expect(e.message, contains('Phase 2'));
      }
      final db = await openTestDb();
      final receipt = await _recordedReceipt(db);
      // printReceipt/testPrint throw synchronously (no Future is ever
      // returned), so they need the closure form of expect.
      expect(() => fiscal.printReceipt(receipt), throwsUnimplementedError);
      expect(() => fiscal.testPrint(), throwsUnimplementedError);
      await db.close();
    });
  });

  group('PrinterNotifier state machine (fake driver)', () {
    late AppDatabase db;
    late FakePosPrinterAdapter fake;
    late ProviderContainer container;

    setUp(() async {
      db = await openTestDb();
      fake = FakePosPrinterAdapter();
      final business = await db.getBusiness();
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          currentBusinessProvider.overrideWith((ref) => business),
          printerDriverProvider.overrideWithValue(
            NormalPrinter(adapter: fake, paperWidthMm: 80),
          ),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    PrinterNotifier notifier() => container.read(printerProvider.notifier);
    PrinterState state() => container.read(printerProvider);

    test('scan with printers found lists them', () async {
      fake.scanned = [
        pos.PrinterDevice(
          id: 'AA:BB:CC:DD:EE:FF',
          name: 'XPrinter XP-58',
          type: pos.PrinterType.bluetooth,
          address: 'AA:BB:CC:DD:EE:FF',
        ),
      ];
      await notifier().scan();
      expect(state().status, PrinterStatus.idle);
      expect(state().devices, hasLength(1));
      expect(state().errorCode, isNull);
    });

    test('scan with nothing found reports noPrintersFound', () async {
      fake.scanned = [];
      await notifier().scan();
      expect(state().status, PrinterStatus.error);
      expect(state().errorCode, 'noPrintersFound');
      expect(state().devices, isEmpty);
    });

    test('connect success marks the printer connected', () async {
      const device = PrinterDevice(
        name: 'XPrinter XP-58',
        address: 'AA:BB:CC:DD:EE:FF',
        type: 'bluetooth',
      );
      await notifier().connect(device);
      expect(state().status, PrinterStatus.connected);
      expect(state().selected, device);
    });

    test('connect failure reports printerConnectFailed', () async {
      fake.failConnect = true;
      await notifier().connect(
        const PrinterDevice(
          name: 'Dead Printer',
          address: '00:00:00:00:00:00',
          type: 'bluetooth',
        ),
      );
      expect(state().status, PrinterStatus.error);
      expect(state().errorCode, 'printerConnectFailed');
      expect(state().selected, isNull);
    });

    test('testPrint returns true when connected', () async {
      await notifier().connect(
        const PrinterDevice(
          name: 'XPrinter XP-58',
          address: 'AA:BB:CC:DD:EE:FF',
          type: 'bluetooth',
        ),
      );
      expect(await notifier().testPrint(), isTrue);
      expect(fake.sentBuilders, hasLength(1));
    });

    test('printReceipt without a printer returns false + error code',
        () async {
      final receipt = await _recordedReceipt(db);
      expect(await notifier().printReceipt(receipt), isFalse);
      expect(state().errorCode, 'printFailedDetail');
      expect(fake.sentBuilders, isEmpty);
    });

    test('printReceipt after a mid-session drop fails gracefully', () async {
      final receipt = await _recordedReceipt(db);
      await notifier().connect(
        const PrinterDevice(
          name: 'XPrinter XP-58',
          address: 'AA:BB:CC:DD:EE:FF',
          type: 'bluetooth',
        ),
      );
      // The printer drops away after connecting.
      fake.connected = false;
      expect(await notifier().printReceipt(receipt), isFalse);
      expect(state().errorCode, 'printFailedDetail');
    });

    test('disconnect clears the selection', () async {
      await notifier().connect(
        const PrinterDevice(
          name: 'XPrinter XP-58',
          address: 'AA:BB:CC:DD:EE:FF',
          type: 'bluetooth',
        ),
      );
      await notifier().disconnect();
      expect(state().status, PrinterStatus.idle);
      expect(state().selected, isNull);
    });
  });
}
