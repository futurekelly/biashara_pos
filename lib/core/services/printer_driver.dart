import 'package:pos_universal_printer/pos_universal_printer.dart' as pos;

import '../data/receipt.dart';
import 'escpos_receipt.dart';
import 'pos_printer_adapter.dart';

/// A printer the app can connect to.
class PrinterDevice {
  final String name;
  final String address;
  final String type; // 'bluetooth' | 'usb' | 'network'

  const PrinterDevice({
    required this.name,
    required this.address,
    required this.type,
  });

  @override
  bool operator ==(Object other) =>
      other is PrinterDevice &&
      other.name == name &&
      other.address == address &&
      other.type == type;

  @override
  int get hashCode => Object.hash(name, address, type);
}

/// The client's core ask: one interface, two drivers.
/// Day 3 implements the real NormalPrinter (Bluetooth thermal via
/// `pos_universal_printer`); the fiscal driver stays a phase-2 stub.
abstract class PrinterDriver {
  Future<bool> get isConnected;
  Future<void> connect(PrinterDevice device);
  Future<void> printReceipt(Receipt receipt);
  Future<void> testPrint();
  Future<void> disconnect();

  /// Paper width in mm (58 | 80) from the business settings; the driver
  /// lays the ESC/POS receipt out for it. Synced from the business row
  /// by the printer state (see providers.dart).
  int paperWidthMm = 80;

  /// Discovers nearby printers. The default is "none found" (the fiscal
  /// stub keeps it); [NormalPrinter] overrides it with a real scan.
  Future<List<PrinterDevice>> discoverPrinters() async => const [];

  /// Prints the font diagnostic (digits + sample amounts, font A then B).
  /// Default: unsupported, so a stub driver fails honestly.
  Future<void> fontTestPrint() async {
    throw UnimplementedError('Font test not supported by this driver');
  }
}

/// Normal (non-fiscal) printer: Bluetooth thermal via `pos_universal_printer`
/// (Android Bluetooth Classic SPP) + PDF fallback at the UI level.
///
/// Android-only for Bluetooth: iOS does not support non-MFi Bluetooth SPP,
/// so on iOS discovery returns nothing and printing reports "no printer".
/// Nothing here is ever faked: a failed connect/print throws, and the UI
/// shows the failure instead of pretending the receipt printed.
class NormalPrinter implements PrinterDriver {
  NormalPrinter({PosPrinterAdapter? adapter, int paperWidthMm = 80})
      : _adapter = adapter ?? PosUniversalPrinterAdapter(),
        _paperWidthMm = paperWidthMm;

  final PosPrinterAdapter _adapter;

  int _paperWidthMm;
  PrinterDevice? _connectedDevice;

  /// The printer this driver last connected to (null when disconnected).
  PrinterDevice? get connectedDevice => _connectedDevice;

  @override
  int get paperWidthMm => _paperWidthMm;

  @override
  set paperWidthMm(int value) {
    _paperWidthMm = value;
  }

  @override
  Future<bool> get isConnected async => _adapter.isConnected;

  @override
  Future<List<PrinterDevice>> discoverPrinters() async {
    final found = await _adapter.scanBluetooth();
    return found
        .map(
          (d) => PrinterDevice(
            name: d.name,
            address: d.address ?? d.id,
            type: 'bluetooth',
          ),
        )
        .toList();
  }

  @override
  Future<void> connect(PrinterDevice device) async {
    if (device.address.isEmpty) {
      throw StateError('Printer has no Bluetooth address');
    }
    await _adapter.registerDevice(
      pos.PrinterDevice(
        id: device.address,
        name: device.name,
        type: pos.PrinterType.bluetooth,
        address: device.address,
      ),
    );
    _connectedDevice = device;
  }

  @override
  Future<void> printReceipt(Receipt receipt) async {
    if (!await isConnected) {
      throw StateError('Printer not connected');
    }
    final builder =
        buildEscPosReceipt(receipt, paperWidthMm: _paperWidthMm);
    await _adapter.printEscPos(builder);
  }

  @override
  Future<void> testPrint() async {
    if (!await isConnected) {
      throw StateError('Printer not connected');
    }
    await _adapter.printEscPos(buildEscPosTestPrint());
  }

  @override
  Future<void> fontTestPrint() async {
    if (!await isConnected) {
      throw StateError('Printer not connected');
    }
    await _adapter.printEscPos(buildEscPosFontTest());
  }

  @override
  Future<void> disconnect() async {
    await _adapter.disconnect();
    _connectedDevice = null;
  }
}

/// Phase-2 fiscal printer (TRA VFD / KRA eTIMS / URA EFRIS).
/// Must NEVER produce fiscal data — every method throws until an approved
/// integration supplies real verification data.
class FiscalPrinter implements PrinterDriver {
  @override
  int paperWidthMm = 80;

  @override
  Future<List<PrinterDevice>> discoverPrinters() async => const [];

  @override
  Future<bool> get isConnected async => false;

  @override
  Future<void> connect(PrinterDevice device) {
    throw UnimplementedError('Phase 2 — TRA integration required');
  }

  @override
  Future<void> printReceipt(Receipt receipt) {
    throw UnimplementedError('Phase 2 — TRA integration required');
  }

  @override
  Future<void> testPrint() {
    throw UnimplementedError('Phase 2 — TRA integration required');
  }

  @override
  Future<void> fontTestPrint() {
    throw UnimplementedError('Phase 2 — TRA integration required');
  }

  @override
  Future<void> disconnect() async {}
}
