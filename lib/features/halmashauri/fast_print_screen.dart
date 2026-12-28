import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/app_database.dart';
import '../../core/data/halmashauri.dart';
import '../../core/data/receipt.dart';
import '../../core/data/receipt_style.dart';
import '../../core/data/repositories.dart' show PaymentPartyRole, SaleLineInput;
import '../../core/providers/providers.dart';
import '../../core/utils/money.dart';
import '../../core/utils/receipt_format.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';
import '../receipts/thermal_receipt_preview.dart'
    show PreviewPaperWidthToggle, ThermalReceiptPreview;
import '../settings/receipt_style_screen.dart'
    show ReceiptStyleEditResult, ReceiptStyleScreen;

/// One editable line in the verify sheet.
class _FastLine {
  final Product? product;
  final TextEditingController priceCtrl;
  final TextEditingController amountCtrl;
  int qty;
  bool amountOverridden;

  _FastLine({
    required Product this.product,
    required int priceMinor,
    required int amountMinor,
  })  : priceCtrl = TextEditingController(text: '${priceMinor ~/ 100}'),
        amountCtrl = TextEditingController(text: '${amountMinor ~/ 100}'),
        qty = 1,
        amountOverridden = false;

  String get name => product?.name ?? '';

  int get priceMinor => (int.tryParse(priceCtrl.text.trim()) ?? 0) * 100;
  int get amountMinor => (int.tryParse(amountCtrl.text.trim()) ?? 0) * 100;

  void syncComputed() {
    if (amountOverridden) return;
    amountCtrl.text = '${(priceMinor * qty) ~/ 100}';
  }

  void dispose() {
    priceCtrl.dispose();
    amountCtrl.dispose();
  }
}

/// Halmashauri Fast Mode verify-and-print sheet (Phase 2.5).
///
/// Live receipt preview (the real next Kumb. Na. + receipt serial peeked
/// read-only, the sale's own Na. generated at sheet open, greyed QR,
/// "Preview — not a receipt" / "HAKIKI — si risiti" label), "Muonekano wa
/// risiti" opening the 14-section style editor in draft mode, a printer
/// row, and a sticky Chapisha button. The sale is saved FIRST, then
/// printed; one [_busy] flag makes double-tap safe.
class FastPrintScreen extends ConsumerStatefulWidget {
  final int productId;

  const FastPrintScreen({required this.productId, super.key});

  @override
  ConsumerState<FastPrintScreen> createState() => _FastPrintScreenState();
}

class _FastPrintScreenState extends ConsumerState<FastPrintScreen> {
  bool _loading = true;
  bool _busy = false;

  Product? _product;
  final _lines = <_FastLine>[];
  ReceiptStyle _draftStyle = ReceiptStyle.halmashauriDefault();

  /// The Na. reference for THIS sale, generated once when the sheet opens
  /// and passed to recordSale so the previewed Na. equals the saved Na.
  final String _naRef = generateNaRef();

  /// Read-only peek values for the preview (never advance any counter and
  /// never change numbering). Set in [_load].
  String _previewKumbNo = '';
  String _previewReceiptNo = '';

  /// Preview-only paper width (58 | 80), defaulting to the business paper
  /// width. Toggling it changes ONLY the thermal-grid preview — it never
  /// writes businesses.paperWidth or the saved style.
  int _previewWidth = 80;

  final _receiverCtrl = TextEditingController();
  final _payerCtrl = TextEditingController();
  List<String> _recentPayers = const [];
  List<String> _payerSuggestions = const [];
  bool _receiverPrefilled = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    _receiverCtrl.dispose();
    _payerCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final product =
        await ref.read(productRepositoryProvider).getById(widget.productId);
    final saleRepo = ref.read(saleRepositoryProvider);
    final lastReceiver = await saleRepo.lastReceiver();
    // Read-only peeks: the real next Kumb. Na. and receipt serial, never
    // consuming either counter.
    final previewKumbNo = await saleRepo.peekNextKumbNo();
    final previewReceiptNo = await saleRepo.nextReceiptNo();
    final recent = await ref
        .read(paymentPartyRepositoryProvider)
        .recent(role: PaymentPartyRole.payer);
    final business = ref.read(currentBusinessProvider);
    if (!mounted) return;
    setState(() {
      _product = product;
      _loading = false;
      _previewKumbNo = previewKumbNo;
      _previewReceiptNo = previewReceiptNo;
      _previewWidth = (business?.paperWidth ?? 80) <= 58 ? 58 : 80;
      _draftStyle = ReceiptStyle.decode(business?.receiptStyleJson);
      if (product != null) {
        _lines.add(_FastLine(
          product: product,
          priceMinor: product.priceMinor,
          amountMinor: product.priceMinor,
        ));
      }
      _receiverCtrl.text = lastReceiver ?? '';
      _receiverPrefilled = lastReceiver != null;
      _recentPayers = recent;
    });
  }

  int get _subtotalMinor =>
      _lines.fold<int>(0, (sum, l) => sum + l.amountMinor);

  /// Builds the preview receipt from the current draft values and [style].
  ///
  /// The preview shows the REAL identifiers the sale will carry: the next
  /// Kumb. Na. and receipt serial peeked read-only (never incrementing a
  /// counter) and [_naRef], the Na. generated when this sheet opened and
  /// passed to recordSale on save — so previewed Na. == saved Na. The QR
  /// is still greyed by the thermal-grid preview and the card is still
  /// labelled "Preview — not a receipt" / "HAKIKI — si risiti".
  Receipt _previewReceipt(ReceiptStyle style, AppLocalizations l10n) {
    final business = ref.read(currentBusinessProvider);
    final total = Money(_subtotalMinor);
    return Receipt(
      saleId: 0,
      receiptNo: _previewReceiptNo,
      status: 'paid',
      date: DateTime.now(),
      businessName: business?.name.isNotEmpty == true
          ? business!.name
          : l10n.businessNameHint,
      businessAddress: business?.address,
      businessPhone: business?.phone,
      businessEmail: business?.email,
      tin: business?.tin,
      customerName: l10n.walkIn,
      lines: [
        for (final l in _lines)
          ReceiptLine(
            name: l.name,
            qty: l.qty,
            unitPrice: Money(l.priceMinor),
            lineTotal: Money(l.amountMinor),
          ),
      ],
      subtotal: total,
      discountAmount: const Money(0),
      discountLabel: null,
      taxRatePercent: 0,
      taxAmount: const Money(0),
      total: total,
      paymentMethod: 'cash',
      paymentReference: null,
      tendered: total,
      changeDue: const Money(0),
      currency: business?.currency ?? 'TSH',
      kumbNo: _previewKumbNo,
      naRef: _naRef,
      receivedBy: _receiverCtrl.text.trim(),
      paidBy: _payerCtrl.text.trim(),
      template: ReceiptTemplate.halmashauri,
      style: style,
    );
  }

  Future<void> _openStyleEditor([ReceiptStyleSection? initialSection]) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await Navigator.of(context).push<ReceiptStyleEditResult>(
      MaterialPageRoute(
        builder: (context) => ReceiptStyleScreen(
          draftMode: true,
          previewBuilder: (style) => _previewReceipt(style, l10n),
          initialSection: initialSection,
        ),
      ),
    );
    if (result == null || !mounted) return;
    // Save in the editor already wrote the business default if "this and
    // future receipts" was chosen. Here we only keep the style for THIS
    // sale; nothing is persisted by the sheet.
    setState(() => _draftStyle = result.saved);
  }

  Future<void> _addExtra() async {
    final list = ref.read(halmashauriProductsProvider).valueOrNull ?? const [];
    final picked = await showModalBottomSheet<Product>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: list
              .map(
                (p) => ListTile(
                  title: Text(p.name),
                  subtitle: Text(Money(p.priceMinor).formatPlain()),
                  onTap: () => Navigator.of(context).pop(p),
                ),
              )
              .toList(),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _lines.add(_FastLine(
        product: picked,
        priceMinor: picked.priceMinor,
        amountMinor: picked.priceMinor,
      ));
    });
  }

  Future<void> _onPayerChanged(String value) async {
    final q = value.trim();
    if (q.isEmpty) {
      if (_payerSuggestions.isNotEmpty) {
        setState(() => _payerSuggestions = const []);
      }
      return;
    }
    final found = await ref.read(paymentPartyRepositoryProvider).suggest(
          role: PaymentPartyRole.payer,
          query: q,
        );
    if (mounted) setState(() => _payerSuggestions = found);
  }

  void _pickPayer(String name) {
    _payerCtrl.text = name;
    _payerCtrl.selection =
        TextSelection.fromPosition(TextPosition(offset: name.length));
    setState(() => _payerSuggestions = const []);
  }

  Future<void> _fontTest() async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await ref.read(printerProvider.notifier).fontTestPrint();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? l10n.fontTestSent : l10n.fontTestFailed),
      ),
    );
  }

  /// Save first, then print. [_busy] makes this idempotent against a
  /// double-tap: the second tap returns immediately.
  Future<void> _print() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    if (_lines.isEmpty) return;

    final receivedBy = _receiverCtrl.text.trim();
    final paidBy = _payerCtrl.text.trim();
    if (receivedBy.isEmpty) {
      setState(() => _error = l10n.receivedByRequired);
      return;
    }
    if (paidBy.isEmpty) {
      setState(() => _error = l10n.payerRequired);
      return;
    }
    if (_lines.any((l) => l.priceMinor <= 0 || l.amountMinor <= 0)) {
      setState(() => _error = l10n.invalidAmount);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final totals = Pricing.totals(
      subtotal: Money(_subtotalMinor),
      discountEnabled: false,
      discountType: 'percent',
      discountValue: 0,
      taxRatePercent: 0,
      taxInclusive: false,
    );
    final Sale sale;
    try {
      sale = await ref.read(saleRepositoryProvider).recordSale(
            customerId: null,
            lines: [
              for (final l in _lines)
                SaleLineInput(
                  productId: l.product?.id,
                  name: l.name,
                  qty: l.qty,
                  unitPriceMinor: l.priceMinor,
                  lineTotalOverrideMinor: l.amountMinor,
                ),
            ],
            totals: totals,
            discountType: 'percent',
            discountValue: 0,
            taxRatePercent: 0,
            paymentMethod: 'cash',
            tendered: totals.total,
            receivedBy: receivedBy,
            paidBy: paidBy,
            // Draft style edited in the sheet is frozen on THIS sale only;
            // the business default is unchanged unless the editor's
            // "this and future receipts" was chosen.
            styleOverride: _draftStyle.encode(),
            // The Na. previewed in the sheet is the Na. saved here.
            naRefOverride: _naRef,
          );
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = l10n.printFailedDetail;
        });
      }
      return;
    }

    final receipt = await buildReceipt(ref.read(databaseProvider), sale);
    final attempt =
        await ref.read(printerProvider.notifier).printWithReconnect(receipt);
    if (!mounted) return;

    Navigator.of(context).pop();
    final messenger = ScaffoldMessenger.of(context);
    if (attempt == PrintAttempt.printed) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.fastPrinted)));
    } else {
      final needsPrinter = attempt == PrintAttempt.needsPrinter;
      messenger.showSnackBar(
        SnackBar(
          content: Text(needsPrinter
              ? l10n.fastPrinterMissing
              : l10n.fastSavedNotPrinted),
          action: SnackBarAction(
            label: l10n.fastChoosePrinter,
            onPressed: () => context.push('/settings/printer'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final printer = ref.watch(printerProvider);
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.fastVerifyTitle)),
        body: const LoadingState(),
      );
    }
    final product = _product;
    if (product == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.fastVerifyTitle)),
        body: EmptyState(
          icon: Icons.inventory_2_outlined,
          title: l10n.noResults,
          hint: l10n.emptyProductsHint,
        ),
      );
    }
    final connecting = _busy || printer.status == PrinterStatus.connecting;
    final connected = printer.status == PrinterStatus.connected &&
        printer.selected != null;
    final preview = _previewReceipt(_draftStyle, l10n);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.fastVerifyTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (var i = 0; i < _lines.length; i++) ...[
            _lineEditor(i, _lines[i], l10n),
            if (i < _lines.length - 1) const Divider(height: 28),
          ],
          TextButton.icon(
            onPressed: connecting ? null : _addExtra,
            icon: const Icon(Icons.add),
            label: Text(l10n.fastAddAnother),
          ),
          const SizedBox(height: 8),
          Divider(color: Theme.of(context).dividerColor),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l10n.total, style: Theme.of(context).textTheme.titleMedium),
              MonoText(
                Money(_subtotalMinor).formatPlain(),
                weight: FontWeight.w700,
                size: 16,
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _receiverCtrl,
            decoration: InputDecoration(
              labelText: l10n.fastReceiver,
              helperText: _receiverPrefilled ? l10n.fastRecentNames : null,
            ),
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _payerCtrl,
            decoration: InputDecoration(
              labelText: l10n.fastPayer,
              hintText: l10n.partyHint,
            ),
            textCapitalization: TextCapitalization.words,
            onChanged: (v) {
              setState(() => _error = null);
              _onPayerChanged(v);
            },
          ),
          if (_recentPayers.isNotEmpty && _payerCtrl.text.trim().isEmpty) ...[
            const SizedBox(height: 8),
            Text(l10n.fastRecentNames,
                style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: _recentPayers
                  .map((name) => ActionChip(
                        label: Text(name),
                        onPressed: () => _pickPayer(name),
                      ))
                  .toList(),
            ),
          ],
          if (_payerSuggestions.isNotEmpty)
            Card(
              margin: const EdgeInsets.only(top: 4),
              child: Column(
                children: _payerSuggestions
                    .map((name) => ListTile(
                          dense: true,
                          title: Text(name),
                          onTap: () => _pickPayer(name),
                        ))
                    .toList(),
              ),
            ),
          const SizedBox(height: 20),
          // ---- Live preview (real next identifiers, greyed QR, not a receipt) ----
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.fastPreviewLabel,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
              TextButton.icon(
                onPressed: _busy ? null : () => _openStyleEditor(),
                icon: const Icon(Icons.palette_outlined, size: 18),
                label: Text(l10n.fastStyleButton),
              ),
            ],
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: _busy ? null : () => _openStyleEditor(),
            child: ThermalReceiptPreview(
              receipt: preview,
              paperWidthMm: _previewWidth,
              preview: true,
              // Tapping a printed line opens the draft editor already
              // landed on that section; the outer tap is the fallback for
              // taps on margins and gaps.
              onSectionTap: _busy ? null : _openStyleEditor,
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: PreviewPaperWidthToggle(
              paperWidthMm: _previewWidth,
              onChanged: (v) => setState(() => _previewWidth = v),
            ),
          ),
          const SizedBox(height: 20),
          // ---- Printer row ----
          Card(
            child: ListTile(
              leading: Icon(
                Icons.print,
                color: connected ? Theme.of(context).colorScheme.primary : null,
              ),
              title: Text(l10n.fastPrinter),
              subtitle: Text(
                connected ? printer.selected!.name : l10n.fastNoPrinter,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: connected
                  ? TextButton(
                      onPressed: connecting ? null : _fontTest,
                      child: Text(l10n.fontTestPrint),
                    )
                  : const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/printer'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 12),
        ],
      ),
      // Sticky so Chapisha is always reachable, above the keyboard.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: GradientButton(
            label: connecting ? l10n.fastConnecting : l10n.fastPrintButton,
            icon: Icons.print,
            onPressed: connecting ? null : _print,
          ),
        ),
      ),
    );
  }

  Widget _lineEditor(int index, _FastLine line, AppLocalizations l10n) {
    final removable = _lines.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(line.name,
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            if (removable)
              IconButton(
                tooltip: l10n.delete,
                icon: const Icon(Icons.close),
                onPressed: _busy
                    ? null
                    : () {
                        setState(() {
                          _lines.removeAt(index);
                          line.dispose();
                        });
                      },
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: line.priceCtrl,
          enabled: !_busy,
          decoration: InputDecoration(
            labelText: l10n.fastPrice,
            prefixText: 'TSh ',
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) {
            line.syncComputed();
            setState(() {});
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: Text(l10n.fastQty)),
            IconButton(
              onPressed: _busy || line.qty <= 1
                  ? null
                  : () {
                      setState(() {
                        line.qty--;
                        line.syncComputed();
                      });
                    },
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text('${line.qty}', style: Theme.of(context).textTheme.titleMedium),
            IconButton(
              onPressed: _busy
                  ? null
                  : () {
                      setState(() {
                        line.qty++;
                        line.syncComputed();
                      });
                    },
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: line.amountCtrl,
          enabled: !_busy,
          decoration: InputDecoration(
            labelText: l10n.fastAmount,
            prefixText: 'TSh ',
            helperText: line.amountOverridden
                ? l10n.fastOverrideAmount
                : l10n.fastAmount,
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => setState(() => line.amountOverridden = true),
        ),
        if (line.amountOverridden)
          TextButton(
            onPressed: _busy
                ? null
                : () {
                    setState(() {
                      line.amountOverridden = false;
                      line.syncComputed();
                    });
                  },
            child: Text(l10n.exactAmount),
          ),
      ],
    );
  }
}
