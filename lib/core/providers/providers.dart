import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:permission_handler/permission_handler.dart';

import '../data/app_database.dart';
import '../data/halmashauri.dart';
import '../data/receipt.dart';
import '../data/repositories.dart';
import '../services/backup_service.dart';
import '../services/biometric_service.dart';
import '../services/fiscal_service.dart';
import '../services/pdf_service.dart';
import '../services/printer_driver.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';

// ---------------------------------------------------------------------------
// Infrastructure
// ---------------------------------------------------------------------------

/// Overridden in main() with the opened database (and in tests with an
/// in-memory one).
final databaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('databaseProvider must be overridden in main()');
});

final businessRepositoryProvider =
    Provider((ref) => BusinessRepository(ref.watch(databaseProvider)));
final productRepositoryProvider =
    Provider((ref) => ProductRepository(ref.watch(databaseProvider)));
final customerRepositoryProvider =
    Provider((ref) => CustomerRepository(ref.watch(databaseProvider)));
final saleRepositoryProvider =
    Provider((ref) => SaleRepository(ref.watch(databaseProvider)));
final templateRepositoryProvider =
    Provider((ref) => TemplateRepository(ref.watch(databaseProvider)));
final categoryRepositoryProvider =
    Provider((ref) => CategoryRepository(ref.watch(databaseProvider)));
final paymentPartyRepositoryProvider = Provider(
  (ref) => PaymentPartyRepository(ref.watch(databaseProvider)),
);

/// The single business row, loaded once at startup and updated whenever a
/// settings screen writes to it.
final currentBusinessProvider = StateProvider<Business?>((ref) => null);

final biometricServiceProvider = Provider((ref) => BiometricService());
final backupServiceProvider = Provider<BackupService>(
  (ref) => LocalBackupService(ref.watch(databaseProvider)),
);
/// One NormalPrinter per business row: the paper width comes from the
/// business settings, so a new driver is built when it changes. That is
/// safe because the Bluetooth connection itself lives in the
/// `pos_universal_printer` singleton behind the adapter, not in the
/// driver object — a rebuilt driver still sees the live connection.
final printerDriverProvider = Provider<PrinterDriver>((ref) {
  final width = ref.watch(currentBusinessProvider)?.paperWidth ?? 80;
  return NormalPrinter(paperWidthMm: width);
});
final fiscalServiceProvider =
    Provider<FiscalService>((ref) => Phase2FiscalService());
final pdfServiceProvider =
    Provider<PdfService>((ref) => PdfReceiptService());

// ---------------------------------------------------------------------------
// Printer (Day 3 — Bluetooth discovery, connect, test print, reprint)
// ---------------------------------------------------------------------------

/// The single central Halmashauri gate. New Fast Mode code reads this
/// instead of calling isHalmashauriBusiness directly. Standard businesses
/// keep the full POS untouched.
final halmashauriModeProvider = Provider<bool>(
  (ref) => isHalmashauriBusiness(ref.watch(currentBusinessProvider)),
);

/// Outcome of a Fast Mode print attempt.
enum PrintAttempt { printed, needsPrinter, failed }

/// Connection state for the receipt printer. [errorCode] is an ARB key
/// suffix resolved to EN/SW text at the UI layer, never a raw exception.
enum PrinterStatus { idle, scanning, connecting, connected, error }

class PrinterState {
  final PrinterStatus status;
  final List<PrinterDevice> devices;
  final PrinterDevice? selected;
  final String? errorCode;

  const PrinterState({
    this.status = PrinterStatus.idle,
    this.devices = const [],
    this.selected,
    this.errorCode,
  });

  PrinterState copyWith({
    PrinterStatus? status,
    List<PrinterDevice>? devices,
    PrinterDevice? selected,
    bool clearSelected = false,
    String? errorCode,
    bool clearError = false,
  }) {
    return PrinterState(
      status: status ?? this.status,
      devices: devices ?? this.devices,
      selected: clearSelected ? null : (selected ?? this.selected),
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
    );
  }
}

class PrinterNotifier extends Notifier<PrinterState> {
  @override
  PrinterState build() => const PrinterState();

  PrinterDriver get _driver => ref.read(printerDriverProvider);

  /// The driver is rebuilt when the business row changes, so sync the
  /// paper width from the business before every print job.
  void _syncPaperWidth() {
    final business = ref.read(currentBusinessProvider);
    _driver.paperWidthMm = business?.paperWidth ?? 80;
  }

  /// Discovers nearby Bluetooth printers. Android 12+ needs the runtime
  /// BLUETOOTH_SCAN / BLUETOOTH_CONNECT permissions first; without them
  /// the scan reports nothing. The plugin swallows the native scan
  /// error, so "Bluetooth off" and "no printer found" share one honest
  /// message (see the `noPrintersFound` string). On iOS discovery always
  /// returns empty — iOS has no non-MFi Bluetooth SPP.
  Future<void> scan() async {
    state = state.copyWith(
      status: PrinterStatus.scanning,
      devices: const [],
      clearError: true,
    );
    if (Platform.isAndroid) {
      try {
        final statuses = await [
          Permission.bluetoothScan,
          Permission.bluetoothConnect,
        ].request();
        final denied = statuses.values.any(
          (s) => s.isDenied || s.isPermanentlyDenied || s.isRestricted,
        );
        if (denied) {
          state = state.copyWith(
            status: PrinterStatus.error,
            errorCode: 'bluetoothPermissionDenied',
          );
          return;
        }
      } catch (_) {
        // No permission implementation (e.g. flutter_test): fall through
        // — the scan below still fails gracefully with "no printers".
      }
    }
    try {
      final devices = await _driver.discoverPrinters();
      if (devices.isEmpty) {
        state = state.copyWith(
          status: PrinterStatus.error,
          errorCode: 'noPrintersFound',
        );
        return;
      }
      state = state.copyWith(status: PrinterStatus.idle, devices: devices);
    } catch (_) {
      state = state.copyWith(
        status: PrinterStatus.error,
        errorCode: 'noPrintersFound',
      );
    }
  }

  Future<void> connect(PrinterDevice device) async {
    state = state.copyWith(status: PrinterStatus.connecting, clearError: true);
    _syncPaperWidth();
    try {
      await _driver.connect(device);
      state = state.copyWith(
        status: PrinterStatus.connected,
        selected: device,
        clearError: true,
      );
      // v8: remember the last printer for Fast Mode auto-reconnect.
      try {
        final repo = ref.read(businessRepositoryProvider);
        await repo.setLastPrinter(device.name, device.address);
        ref.read(currentBusinessProvider.notifier).state =
            await repo.getBusiness();
      } catch (_) {
        // Remembering is a convenience; a failed write must not undo the
        // connection that just succeeded.
      }
    } catch (_) {
      state = state.copyWith(
        status: PrinterStatus.error,
        errorCode: 'printerConnectFailed',
      );
    }
  }

  /// Fast Mode print: use the live connection, else try the remembered
  /// printer address without a scan, then print. [PrintAttempt.needsPrinter]
  /// means the caller should offer the printer picker; [failed] means the
  /// printer was reachable but the job failed.
  Future<PrintAttempt> printWithReconnect(Receipt receipt) async {
    _syncPaperWidth();
    bool connected = false;
    try {
      connected = await _driver.isConnected;
    } catch (_) {
      connected = false;
    }
    if (!connected) {
      final business = ref.read(currentBusinessProvider);
      final address = business?.lastPrinterAddress;
      final name = business?.lastPrinterName;
      if (address == null || address.isEmpty) return PrintAttempt.needsPrinter;
      try {
        final device = PrinterDevice(
          name: (name == null || name.isEmpty) ? address : name,
          address: address,
          type: 'bluetooth',
        );
        await _driver.connect(device);
        state = state.copyWith(
          status: PrinterStatus.connected,
          selected: device,
          clearError: true,
        );
        connected = true;
      } catch (_) {
        state = state.copyWith(
          status: PrinterStatus.error,
          errorCode: 'printerConnectFailed',
        );
        return PrintAttempt.needsPrinter;
      }
    }
    if (!connected) return PrintAttempt.needsPrinter;
    try {
      await _driver.printReceipt(receipt);
      return PrintAttempt.printed;
    } catch (_) {
      state = state.copyWith(errorCode: 'printFailedDetail');
      return PrintAttempt.failed;
    }
  }

  Future<void> disconnect() async {
    try {
      await _driver.disconnect();
    } catch (_) {
      // Disconnecting a dead socket must never crash the settings screen.
    }
    state = state.copyWith(
      status: PrinterStatus.idle,
      clearSelected: true,
      clearError: true,
    );
  }

  /// Prints [receipt] on the connected printer. Returns false (and
  /// records the error) when there is no printer or the print fails —
  /// the caller shows the failure instead of pretending it printed.
  Future<bool> printReceipt(Receipt receipt) async {
    _syncPaperWidth();
    try {
      await _driver.printReceipt(receipt);
      return true;
    } catch (_) {
      state = state.copyWith(errorCode: 'printFailedDetail');
      return false;
    }
  }

  /// Sends the test page to the connected printer. Returns false when
  /// there is no printer or the test print fails.
  Future<bool> testPrint() async {
    _syncPaperWidth();
    try {
      await _driver.testPrint();
      return true;
    } catch (_) {
      state = state.copyWith(errorCode: 'printFailedDetail');
      return false;
    }
  }

  /// Prints the printer-font diagnostic (digits + sample amounts in font A
  /// then font B). Returns false when there is no printer.
  Future<bool> fontTestPrint() async {
    _syncPaperWidth();
    try {
      await _driver.fontTestPrint();
      return true;
    } catch (_) {
      state = state.copyWith(errorCode: 'printFailedDetail');
      return false;
    }
  }
}

final printerProvider =
    NotifierProvider<PrinterNotifier, PrinterState>(PrinterNotifier.new);

// ---------------------------------------------------------------------------
// Router refresh (PIN gate re-evaluation)
// ---------------------------------------------------------------------------

class RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final routerRefreshProvider =
    ChangeNotifierProvider<RouterRefreshNotifier>(
  (ref) => RouterRefreshNotifier(),
);

// ---------------------------------------------------------------------------
// Theme + locale (backed by the business row, changeable in Settings)
// ---------------------------------------------------------------------------

class ThemeSettings {
  final ThemeMode mode;
  final AccentPalette accent;
  final bool reduceAnimations;

  const ThemeSettings({
    required this.mode,
    required this.accent,
    required this.reduceAnimations,
  });

  /// Value equality: equal instances mean "nothing changed", so Riverpod
  /// does NOT rebuild the whole app when the business row is saved without
  /// any theme value changing. (Without this, every business write produced
  /// a new instance and a full rebuild — the storm that made the
  /// disposed-controller crash in the settings dialogs bite.)
  @override
  bool operator ==(Object other) =>
      other is ThemeSettings &&
      other.mode == mode &&
      other.accent == accent &&
      other.reduceAnimations == reduceAnimations;

  @override
  int get hashCode => Object.hash(mode, accent, reduceAnimations);
}

ThemeMode _modeFrom(String? value) => switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

class ThemeNotifier extends Notifier<ThemeSettings> {
  @override
  ThemeSettings build() {
    final business = ref.watch(currentBusinessProvider);
    return ThemeSettings(
      mode: _modeFrom(business?.themeMode),
      accent: AccentPalette.fromId(business?.accent),
      reduceAnimations: business?.reduceAnimations ?? false,
    );
  }

  Future<void> _persist({
    ThemeMode? mode,
    AccentPalette? accent,
    bool? reduceAnimations,
  }) async {
    final business = ref.read(currentBusinessProvider);
    if (business == null) return;
    await ref.read(businessRepositoryProvider).updateBusiness(
          BusinessesCompanion(
            themeMode: mode == null
                ? const Value.absent()
                : Value(switch (mode) {
                    ThemeMode.light => 'light',
                    ThemeMode.dark => 'dark',
                    ThemeMode.system => 'system',
                  }),
            accent: accent == null
                ? const Value.absent()
                : Value(accent.id),
            reduceAnimations: reduceAnimations == null
                ? const Value.absent()
                : Value(reduceAnimations),
          ),
        );
    ref.read(currentBusinessProvider.notifier).state =
        await ref.read(businessRepositoryProvider).getBusiness();
  }

  Future<void> setMode(ThemeMode mode) async {
    state = ThemeSettings(
      mode: mode,
      accent: state.accent,
      reduceAnimations: state.reduceAnimations,
    );
    await _persist(mode: mode);
  }

  Future<void> setAccent(AccentPalette accent) async {
    state = ThemeSettings(
      mode: state.mode,
      accent: accent,
      reduceAnimations: state.reduceAnimations,
    );
    await _persist(accent: accent);
  }

  Future<void> setReduceAnimations(bool value) async {
    state = ThemeSettings(
      mode: state.mode,
      accent: state.accent,
      reduceAnimations: value,
    );
    await _persist(reduceAnimations: value);
  }
}

final themeProvider =
    NotifierProvider<ThemeNotifier, ThemeSettings>(ThemeNotifier.new);

class LocaleNotifier extends Notifier<Locale> {
  @override
  Locale build() {
    final business = ref.watch(currentBusinessProvider);
    return Locale(business?.language ?? 'en');
  }

  Future<void> setLocale(Locale locale) async {
    state = locale;
    final business = ref.read(currentBusinessProvider);
    if (business == null) return;
    await ref.read(businessRepositoryProvider).updateBusiness(
          BusinessesCompanion(language: Value(locale.languageCode)),
        );
    ref.read(currentBusinessProvider.notifier).state =
        await ref.read(businessRepositoryProvider).getBusiness();
  }
}

final localeProvider =
    NotifierProvider<LocaleNotifier, Locale>(LocaleNotifier.new);

// ---------------------------------------------------------------------------
// Auth (PIN gate)
// ---------------------------------------------------------------------------

class AuthNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setAuthenticated(bool value) {
    state = value;
    ref.read(routerRefreshProvider).refresh();
  }
}

final authProvider = NotifierProvider<AuthNotifier, bool>(AuthNotifier.new);

// ---------------------------------------------------------------------------
// Products + customers
// ---------------------------------------------------------------------------

final productsSearchProvider = StateProvider<String>((ref) => '');

final productsProvider = StreamProvider<List<Product>>((ref) {
  final query = ref.watch(productsSearchProvider);
  return ref.watch(productRepositoryProvider).watchProducts(query: query);
});

final lowStockProductsProvider = StreamProvider<List<Product>>(
  (ref) => ref.watch(productRepositoryProvider).watchLowStock(),
);

/// How many times each product sold, excluding voided sales.
final productUsageProvider = StreamProvider<Map<int, int>>(
  (ref) => ref.watch(productRepositoryProvider).watchUsageCounts(),
);

/// Fast Mode bidhaa grid: most-used first (non-voided sales), then
/// alphabetical, filtered by the search query. Derived in memory — no
/// schema change.
final halmashauriProductsProvider = Provider<AsyncValue<List<Product>>>((ref) {
  final products = ref.watch(productsProvider);
  final usage = ref.watch(productUsageProvider);
  return products.whenData((list) {
    final counts = usage.valueOrNull ?? const <int, int>{};
    final sorted = [...list]..sort((a, b) {
        final byUse = (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0);
        if (byUse != 0) return byUse;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return sorted;
  });
});

/// Today's collected total (non-voided sales only) for the Halmashauri
/// Risiti header.
final todaysCollectedProvider = StreamProvider<Money>(
  (ref) => ref.watch(saleRepositoryProvider).watchTodaysCollected(),
);

final customersProvider = StreamProvider<List<Customer>>(
  (ref) => ref.watch(customerRepositoryProvider).watchCustomers(),
);

final categoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).watchCategories(),
);

final salesStreamProvider = StreamProvider.family<List<Sale>, String>(
  (ref, filter) => ref.watch(saleRepositoryProvider).watchSales(filter: filter),
);

final templatesProvider = StreamProvider<List<Template>>(
  (ref) => ref.watch(templateRepositoryProvider).watchTemplates(),
);

/// A receipt (sale + items + business + customer) for the success and
/// detail screens.
final receiptProvider = FutureProvider.family<Receipt?, int>(
  (ref, saleId) async {
    final db = ref.watch(databaseProvider);
    final sale = await SaleRepository(db).getById(saleId);
    if (sale == null) return null;
    return buildReceipt(db, sale);
  },
);

// ---------------------------------------------------------------------------
// Dashboard + reports (pure computation over the repositories)
// ---------------------------------------------------------------------------

class DashboardStats {
  final Money salesToday;
  final Money profitToday;
  final int transactionsToday;
  final Map<String, Money> byPayment;

  const DashboardStats({
    required this.salesToday,
    required this.profitToday,
    required this.transactionsToday,
    required this.byPayment,
  });
}

final dashboardStatsProvider = FutureProvider<DashboardStats>((ref) async {
  final db = ref.watch(databaseProvider);
  final repo = SaleRepository(db);
  final sales = await repo.todaysSales();
  var salesTotal = const Money.zero();
  final byPayment = <String, Money>{};
  for (final s in sales) {
    final total = Money(s.totalMinor);
    salesTotal += total;
    byPayment[s.paymentMethod] =
        (byPayment[s.paymentMethod] ?? const Money.zero()) + total;
  }
  // Estimated profit: (price - cost) per sold item, using current cost.
  var profit = const Money.zero();
  final productRepo = ProductRepository(db);
  for (final s in sales) {
    final items = await repo.itemsForSale(s.id);
    for (final item in items) {
      final cost = item.productId == null
          ? 0
          : (await productRepo.getById(item.productId!))?.costPriceMinor ?? 0;
      profit += Money(item.unitPriceMinor - cost) * item.qty;
    }
  }
  return DashboardStats(
    salesToday: salesTotal,
    profitToday: profit,
    transactionsToday: sales.length,
    byPayment: byPayment,
  );
});

class DailyTotal {
  final DateTime date;
  final Money total;
  const DailyTotal(this.date, this.total);
}

class TopProduct {
  final String name;
  final int qty;
  final Money total;
  const TopProduct(this.name, this.qty, this.total);
}

class ReportData {
  final Money totalSales;
  final Money totalProfit;
  final int transactions;
  final List<DailyTotal> daily;
  final List<TopProduct> topProducts;

  const ReportData({
    required this.totalSales,
    required this.totalProfit,
    required this.transactions,
    required this.daily,
    required this.topProducts,
  });
}

final reportsProvider = FutureProvider.family<ReportData, int>(
  (ref, days) async {
    final db = ref.watch(databaseProvider);
    final repo = SaleRepository(db);
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: days - 1));
    final sales = await repo.salesSince(from);
    var total = const Money.zero();
    var profit = const Money.zero();
    final dailyMap = <DateTime, int>{};
    final topMap = <String, (int, int)>{};
    final productRepo = ProductRepository(db);
    for (final s in sales) {
      total += Money(s.totalMinor);
      final day = DateTime(s.date.year, s.date.month, s.date.day);
      dailyMap[day] = (dailyMap[day] ?? 0) + s.totalMinor;
      final items = await repo.itemsForSale(s.id);
      for (final item in items) {
        final cost = item.productId == null
            ? 0
            : (await productRepo.getById(item.productId!))?.costPriceMinor ??
                0;
        profit += Money(item.unitPriceMinor - cost) * item.qty;
        final prev = topMap[item.name] ?? (0, 0);
        topMap[item.name] =
            (prev.$1 + item.qty, prev.$2 + item.lineTotalMinor);
      }
    }
    final daily = <DailyTotal>[];
    for (var i = days - 1; i >= 0; i--) {
      final day = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: i));
      daily.add(DailyTotal(day, Money(dailyMap[day] ?? 0)));
    }
    final top = topMap.entries
        .map((e) => TopProduct(e.key, e.value.$1, Money(e.value.$2)))
        .toList()
      ..sort((a, b) => b.qty.compareTo(a.qty));
    return ReportData(
      totalSales: total,
      totalProfit: profit,
      transactions: sales.length,
      daily: daily,
      topProducts: top.take(5).toList(),
    );
  },
);

// ---------------------------------------------------------------------------
// New Sale (the 8-state flow from new-sale-states.md)
// ---------------------------------------------------------------------------

enum SaleStep { cart, checkout, payment }

class CartLine {
  final Product product;
  final int qty;

  const CartLine({required this.product, required this.qty});

  Money get lineTotal => Money(product.priceMinor) * qty;

  CartLine copyWith({int? qty}) => CartLine(product: product, qty: qty ?? this.qty);
}

class SaleDraft {
  final List<CartLine> lines;
  final bool discountEnabled;
  final String discountType; // 'percent' | 'fixed'
  final int discountValue; // percent, or minor units when fixed
  final int? customerId;
  final String paymentMethod; // cash | mpesa | tigopesa | card
  final String? paymentReference;
  final int tenderedMinor;
  final SaleStep step;
  final String? error; // 'insufficient' when tendered < total,
  // 'halmashauriPartiesRequired' when a Halmashauri sale is missing
  // Mpokea Fedha or Mlipaji.
  final int taxRatePercent;
  final bool taxInclusive;
  /// Halmashauri payer/receiver names for this sale. Always start blank
  /// — the previous transaction's names are never auto-reused.
  final String receivedBy;
  final String paidBy;

  const SaleDraft({
    required this.lines,
    required this.discountEnabled,
    required this.discountType,
    required this.discountValue,
    required this.customerId,
    required this.paymentMethod,
    required this.paymentReference,
    required this.tenderedMinor,
    required this.step,
    required this.error,
    required this.taxRatePercent,
    required this.taxInclusive,
    this.receivedBy = '',
    this.paidBy = '',
  });

  SaleTotals get totals {
    final subtotal =
        lines.fold(const Money.zero(), (sum, l) => sum + l.lineTotal);
    return Pricing.totals(
      subtotal: subtotal,
      discountEnabled: discountEnabled,
      discountType: discountType,
      discountValue: discountValue,
      taxRatePercent: taxRatePercent,
      taxInclusive: taxInclusive,
    );
  }

  bool get isEmpty => lines.isEmpty;
  Money get shortfall => Pricing.shortfall(
        Money(tenderedMinor),
        totals.total,
      );

  SaleDraft copyWith({
    List<CartLine>? lines,
    bool? discountEnabled,
    String? discountType,
    int? discountValue,
    int? customerId,
    String? paymentMethod,
    String? paymentReference,
    int? tenderedMinor,
    SaleStep? step,
    String? error,
    bool clearError = false,
    int? taxRatePercent,
    bool? taxInclusive,
    String? receivedBy,
    String? paidBy,
  }) {
    return SaleDraft(
      lines: lines ?? this.lines,
      discountEnabled: discountEnabled ?? this.discountEnabled,
      discountType: discountType ?? this.discountType,
      discountValue: discountValue ?? this.discountValue,
      customerId: customerId ?? this.customerId,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentReference: paymentReference ?? this.paymentReference,
      tenderedMinor: tenderedMinor ?? this.tenderedMinor,
      step: step ?? this.step,
      error: clearError ? null : (error ?? this.error),
      taxRatePercent: taxRatePercent ?? this.taxRatePercent,
      taxInclusive: taxInclusive ?? this.taxInclusive,
      receivedBy: receivedBy ?? this.receivedBy,
      paidBy: paidBy ?? this.paidBy,
    );
  }
}

final lastSaleIdProvider = StateProvider<int?>((ref) => null);

class SaleNotifier extends Notifier<SaleDraft> {
  @override
  SaleDraft build() => _freshDraft();

  SaleDraft _freshDraft() {
    final business = ref.read(currentBusinessProvider);
    return SaleDraft(
      lines: const [],
      discountEnabled: business?.discountEnabled ?? true,
      discountType: business?.discountType ?? 'percent',
      discountValue: business?.discountValue ?? 5,
      customerId: null,
      paymentMethod: 'cash',
      paymentReference: null,
      tenderedMinor: 0,
      step: SaleStep.cart,
      error: null,
      taxRatePercent: business?.taxRatePercent ?? 18,
      taxInclusive: business?.taxInclusive ?? false,
    );
  }

  void addProduct(Product product) {
    final lines = List<CartLine>.from(state.lines);
    final i = lines.indexWhere((l) => l.product.id == product.id);
    if (i >= 0) {
      lines[i] = lines[i].copyWith(qty: lines[i].qty + 1);
    } else {
      lines.add(CartLine(product: product, qty: 1));
    }
    state = state.copyWith(lines: lines, clearError: true);
  }

  void setQty(int productId, int qty) {
    final lines = List<CartLine>.from(state.lines);
    final i = lines.indexWhere((l) => l.product.id == productId);
    if (i < 0) return;
    if (qty <= 0) {
      lines.removeAt(i);
    } else {
      lines[i] = lines[i].copyWith(qty: qty);
    }
    state = state.copyWith(lines: lines, clearError: true);
  }

  void setDiscount({bool? enabled, String? type, int? value}) {
    state = state.copyWith(
      discountEnabled: enabled,
      discountType: type,
      discountValue: value,
      clearError: true,
    );
  }

  void selectCustomer(int? customerId) {
    state = state.copyWith(customerId: customerId);
  }

  void setPaymentMethod(String method) {
    state = state.copyWith(paymentMethod: method, clearError: true);
  }

  void setPaymentReference(String? reference) {
    state = state.copyWith(paymentReference: reference);
  }

  void setTendered(int minor) {
    state = state.copyWith(tenderedMinor: minor, clearError: true);
  }

  void setReceivedBy(String value) {
    state = state.copyWith(receivedBy: value, clearError: true);
  }

  void setPaidBy(String value) {
    state = state.copyWith(paidBy: value, clearError: true);
  }

  void goToStep(SaleStep step) {
    state = state.copyWith(step: step, clearError: true);
  }

  /// Completes the sale. Returns null (and sets the 'insufficient' error)
  /// when the tendered amount does not cover the total — the sale must NOT
  /// complete in that case. For a Halmashauri sale it also returns null
  /// (error 'halmashauriPartiesRequired') when Mpokea Fedha or Mlipaji
  /// is blank — those names are mandatory on a Halmashauri receipt.
  Future<Sale?> completeSale() async {
    final draft = state;
    final totals = draft.totals;
    final tendered = Money(draft.tenderedMinor);
    if (tendered < totals.total) {
      state = draft.copyWith(error: 'insufficient');
      return null;
    }
    final business = ref.read(currentBusinessProvider);
    if (effectiveBusinessTemplate(business) ==
            ReceiptTemplate.halmashauri &&
        (draft.receivedBy.trim().isEmpty || draft.paidBy.trim().isEmpty)) {
      state = draft.copyWith(error: 'halmashauriPartiesRequired');
      return null;
    }
    final walkIn =
        await ref.read(customerRepositoryProvider).getWalkIn();
    final sale = await ref.read(saleRepositoryProvider).recordSale(
          customerId: draft.customerId ?? walkIn?.id,
          lines: draft.lines
              .map(
                (l) => SaleLineInput(
                  productId: l.product.id,
                  name: l.product.name,
                  qty: l.qty,
                  unitPriceMinor: l.product.priceMinor,
                ),
              )
              .toList(),
          totals: totals,
          discountType: draft.discountType,
          discountValue: draft.discountValue,
          taxRatePercent: draft.taxRatePercent,
          paymentMethod: draft.paymentMethod,
          paymentReference:
              draft.paymentReference?.isEmpty == true
                  ? null
                  : draft.paymentReference,
          tendered: tendered,
          receivedBy: draft.receivedBy.trim().isEmpty
              ? null
              : draft.receivedBy.trim(),
          paidBy:
              draft.paidBy.trim().isEmpty ? null : draft.paidBy.trim(),
        );
    ref.read(lastSaleIdProvider.notifier).state = sale.id;
    ref.invalidate(dashboardStatsProvider);
    state = _freshDraft();
    return sale;
  }

  void reset() {
    state = _freshDraft();
  }
}

final saleProvider = NotifierProvider<SaleNotifier, SaleDraft>(SaleNotifier.new);
