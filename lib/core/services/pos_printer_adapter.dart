import 'dart:async';

import 'package:pos_universal_printer/pos_universal_printer.dart' as pos;

import 'escpos_receipt.dart';

/// Injectable seam between [NormalPrinter] and the `pos_universal_printer`
/// plugin, so unit tests can drive the printer logic with a fake instead
/// of real Bluetooth hardware.
///
/// The real adapter is deliberately lazy about `pos.PosUniversalPrinter
/// .instance`: the singleton starts an event-channel listener and a
/// periodic timer on first access, so it is only touched inside a method
/// body — never in a constructor. Constructing the adapter (and therefore
/// `NormalPrinter`) is pure Dart and safe in widget tests.
abstract class PosPrinterAdapter {
  /// Discovers nearby Bluetooth printers. Returns the devices found
  /// within [timeout]; an empty list means nothing was found (or
  /// Bluetooth is off — the plugin swallows the native error, so the two
  /// cases are indistinguishable and share one honest message upstream).
  /// On iOS this always returns empty: iOS does not support non-MFi
  /// Bluetooth SPP printing.
  Future<List<pos.PrinterDevice>> scanBluetooth({
    Duration timeout = const Duration(seconds: 12),
  });

  /// Connects to [device] as the cashier (receipt) printer. Throws
  /// [StateError] when the connection could not be established — the
  /// plugin's `registerDevice` does NOT throw on a failed Bluetooth
  /// connect, it only logs, so the adapter verifies with
  /// `isRoleConnected` and reports the failure itself.
  Future<void> registerDevice(pos.PrinterDevice device);

  /// Sends an ESC/POS job and completes once it is delivered. Throws
  /// when there is no printer registered or delivery fails.
  Future<void> printEscPos(pos.EscPosBuilder builder);

  /// Whether the cashier printer is currently connected.
  bool get isConnected;

  /// Disconnects the cashier printer (no-op when nothing is connected).
  Future<void> disconnect();
}

class PosUniversalPrinterAdapter implements PosPrinterAdapter {
  // One role in this app: the receipt (cashier) printer.
  static const _role = pos.PosPrinterRole.cashier;

  @override
  Future<List<pos.PrinterDevice>> scanBluetooth({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    try {
      final devices = await pos.PosUniversalPrinter.instance
          .scanBluetooth()
          .toList()
          .timeout(timeout);
      // De-duplicate by address (the native scan can report a printer
      // twice); keep the first name seen for each address.
      final seen = <String>{};
      return devices.where((d) => seen.add(d.address ?? d.id)).toList();
    } on TimeoutException {
      // The native scan never answered (no Bluetooth / no adapter):
      // treat as "nothing found" rather than hanging the UI.
      return const [];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> registerDevice(pos.PrinterDevice device) async {
    final printer = pos.PosUniversalPrinter.instance;
    await printer.registerDevice(_role, device);
    if (!printer.isRoleConnected(_role)) {
      throw StateError(
        'Could not connect to ${device.name} (${device.address ?? device.id})',
      );
    }
  }

  @override
  Future<void> printEscPos(pos.EscPosBuilder builder) {
    return pos.PosUniversalPrinter.instance.printEscPosAndWait(_role, builder);
  }

  @override
  bool get isConnected =>
      pos.PosUniversalPrinter.instance.isRoleConnected(_role);

  @override
  Future<void> disconnect() {
    return pos.PosUniversalPrinter.instance.unregisterDevice(_role);
  }
}

/// The test-print body, shared by the real driver and the fake in tests.
pos.EscPosBuilder testPrintBuilder() => buildEscPosTestPrint();
