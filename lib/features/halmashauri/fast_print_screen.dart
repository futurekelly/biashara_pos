import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/app_database.dart';
import '../../core/data/halmashauri.dart';
import '../../core/data/receipt.dart';
import '../../core/data/receipt_style.dart';
import '../../core/data/repositories.dart'
    show KumbNoInUseException, PaymentPartyRole, SaleLineInput;
import '../../core/providers/providers.dart';
import '../../core/services/escpos_receipt.dart' show ThermalTapTarget;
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
  final TextEditingController qtyCtrl;
  final TextEditingController amountCtrl;
  final FocusNode priceFocus = FocusNode();
  final FocusNode qtyFocus = FocusNode();
  final FocusNode amountFocus = FocusNode();
  final GlobalKey priceAnchor = GlobalKey();
  final GlobalKey qtyAnchor = GlobalKey();
  final GlobalKey amountAnchor = GlobalKey();
  int qty;
  bool amountOverridden;

  _FastLine({
    required Product this.product,
    required int priceMinor,
    required int amountMinor,
  })  : priceCtrl = TextEditingController(text: '${priceMinor ~/ 100}'),
        qtyCtrl = TextEditingController(text: '1'),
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

  void setQty(int next) {
    final clamped = next < 1 ? 1 : next;
    qty = clamped;
    qtyCtrl.text = '$clamped';
    qtyCtrl.selection = TextSelection.collapsed(offset: qtyCtrl.text.length);
    syncComputed();
  }

  void setQtyFromText(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < 1) return;
    qty = parsed;
    syncComputed();
  }

  void normalizeQtyText() {
    if (qtyCtrl.text.trim() != '$qty') {
      qtyCtrl.text = '$qty';
      qtyCtrl.selection = TextSelection.collapsed(offset: qtyCtrl.text.length);
    }
  }

  void dispose() {
    priceCtrl.dispose();
    qtyCtrl.dispose();
    amountCtrl.dispose();
    priceFocus.dispose();
    qtyFocus.dispose();
    amountFocus.dispose();
  }
}

/// Emergency manual Kumb. Na. suffix dialog.
///
/// The prefix is fixed; only the suffix is editable. Returns the accepted
/// suffix, -1 to restore automatic numbering, or null on cancel.
class _KumbSuffixDialog extends StatefulWidget {
  final AppLocalizations l10n;
  final String automaticKumbNo;
  final int? manualSuffix;
  final Future<bool> Function(int suffix) isUsed;

  const _KumbSuffixDialog({
    required this.l10n,
    required this.automaticKumbNo,
    required this.manualSuffix,
    required this.isUsed,
  });

  @override
  State<_KumbSuffixDialog> createState() => _KumbSuffixDialogState();
}

class _KumbSuffixDialogState extends State<_KumbSuffixDialog> {
  late final TextEditingController _suffixCtrl;
  int? _autoSuffix;
  String? _error;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    if (widget.automaticKumbNo.startsWith(kumbNoPrefix)) {
      _autoSuffix = int.tryParse(
        widget.automaticKumbNo.substring(kumbNoPrefix.length),
      );
    }
    final initial = widget.manualSuffix ?? _autoSuffix ?? 0;
    _suffixCtrl = TextEditingController(text: '$initial');
  }

  @override
  void dispose() {
    _suffixCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_working) return;
    final l10n = widget.l10n;
    final raw = _suffixCtrl.text.trim();
    final suffix = int.tryParse(raw);
    if (raw.isEmpty || suffix == null || suffix < 0 || suffix > 9999999999) {
      setState(() => _error = l10n.kumbInvalidSuffix);
      return;
    }
    if (_autoSuffix != null && suffix == _autoSuffix) {
      Navigator.of(context).pop(-1);
      return;
    }
    setState(() {
      _working = true;
      _error = null;
    });
    final used = await widget.isUsed(suffix);
    if (!mounted) return;
    if (used) {
      setState(() {
        _working = false;
        _error = l10n.kumbNoInUse;
      });
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (confirmContext) => AlertDialog(
        title: Text(l10n.kumbManualConfirmTitle),
        content: Text(l10n.kumbManualConfirmBody(formatKumbNo(suffix))),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(confirmContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const ValueKey('kumb-manual-confirm'),
            onPressed: () => Navigator.of(confirmContext).pop(true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed == true) {
      Navigator.of(context).pop(suffix);
    } else {
      setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      title: Text(l10n.kumbEditTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SelectableText(
              kumbNoPrefix,
              key: const ValueKey('kumb-prefix-display'),
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('kumb-suffix-field'),
              controller: _suffixCtrl,
              autofocus: true,
              enabled: !_working,
              maxLength: 10,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: l10n.kumbSuffixLabel,
                hintText: _autoSuffix?.toString().padLeft(10, '0'),
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _submit(),
            ),
            Text(
              l10n.kumbAutomaticNext(widget.automaticKumbNo),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        if (widget.manualSuffix != null)
          TextButton(
            key: const ValueKey('kumb-use-automatic'),
            onPressed: _working ? null : () => Navigator.of(context).pop(-1),
            child: Text(l10n.kumbUseAutomatic),
          ),
        TextButton(
          onPressed: _working ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const ValueKey('kumb-suffix-continue'),
          onPressed: _working ? null : _submit,
          child: Text(l10n.continueLabel),
        ),
      ],
    );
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

  /// Emergency manual Kumb. Na. suffix chosen in the preview. Null means
  /// automatic numbering (the default). Applied only when printing.
  int? _manualKumbSuffix;

  /// Preview-only paper width (58 | 80), defaulting to the business paper
  /// width. Toggling it changes ONLY the thermal-grid preview — it never
  /// writes businesses.paperWidth or the saved style.
  int _previewWidth = 80;

  final _receiverCtrl = TextEditingController();
  final _payerCtrl = TextEditingController();
  final FocusNode _receiverFocus = FocusNode();
  final FocusNode _payerFocus = FocusNode();
  final GlobalKey _receiverAnchor = GlobalKey();
  final GlobalKey _payerAnchor = GlobalKey();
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
    _receiverFocus.dispose();
    _payerFocus.dispose();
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

  String get _effectiveKumbNo => _manualKumbSuffix == null
      ? _previewKumbNo
      : formatKumbNo(_manualKumbSuffix!);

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
      kumbNo: _effectiveKumbNo,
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

  _FastLine? _lineAt(int? index) {
    if (index == null || index < 0 || index >= _lines.length) return null;
    return _lines[index];
  }

  void _focusField(FocusNode focus, GlobalKey anchor) {
    final target = anchor.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        alignment: 0.25,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
    focus.requestFocus();
  }

  /// Routes a field-level tap from the verify preview to the matching
  /// editable input. Anything without a field target keeps the existing
  /// style-editor section jump.
  void _onPreviewTargetTap(
    ThermalTapTarget target,
    int? itemIndex,
    ReceiptStyleSection section,
  ) {
    if (_busy) return;
    switch (target) {
      case ThermalTapTarget.kumb:
        _editKumbSuffix();
      case ThermalTapTarget.receiver:
        _focusField(_receiverFocus, _receiverAnchor);
      case ThermalTapTarget.payer:
        _focusField(_payerFocus, _payerAnchor);
      case ThermalTapTarget.itemName:
      case ThermalTapTarget.itemRate:
        final line = _lineAt(itemIndex);
        if (line != null) _focusField(line.priceFocus, line.priceAnchor);
      case ThermalTapTarget.itemQty:
        final line = _lineAt(itemIndex);
        if (line != null) _focusField(line.qtyFocus, line.qtyAnchor);
      case ThermalTapTarget.itemAmount:
      case ThermalTapTarget.itemValues:
        final line = _lineAt(itemIndex);
        if (line != null) _focusField(line.amountFocus, line.amountAnchor);
    }
  }

  /// Opens the emergency Kumb. Na. suffix editor. The fixed prefix is
  /// read-only; only the suffix is typed. Null result = cancel/unchanged.
  Future<void> _editKumbSuffix() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final repo = ref.read(saleRepositoryProvider);
    final result = await showDialog<int>(
      context: context,
      builder: (_) => _KumbSuffixDialog(
        l10n: l10n,
        automaticKumbNo: _previewKumbNo,
        manualSuffix: _manualKumbSuffix,
        isUsed: repo.isKumbSuffixUsed,
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _manualKumbSuffix = result < 0 ? null : result;
    });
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
            // Null = automatic numbering; a verified manual suffix is
            // applied and counter-checked inside recordSale's transaction.
            kumbSuffixOverride: _manualKumbSuffix,
          );
    } on KumbNoInUseException {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = l10n.kumbNoInUse;
        });
      }
      return;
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
      body: SingleChildScrollView(
        key: const ValueKey('fast-print-scroll'),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
          KeyedSubtree(
            key: _receiverAnchor,
            child: TextField(
              key: const ValueKey('fast-receiver'),
              controller: _receiverCtrl,
              focusNode: _receiverFocus,
              decoration: InputDecoration(
                labelText: l10n.fastReceiver,
                helperText: _receiverPrefilled ? l10n.fastRecentNames : null,
              ),
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() => _error = null),
            ),
          ),
          const SizedBox(height: 12),
          KeyedSubtree(
            key: _payerAnchor,
            child: TextField(
              key: const ValueKey('fast-payer'),
              controller: _payerCtrl,
              focusNode: _payerFocus,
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
              // Field targets focus the matching input (or open the Kumb.
              // Na. suffix dialog); other lines keep the section-jump
              // behaviour into the draft style editor. The outer tap is
              // the fallback for margins and gaps.
              onSectionTap: _busy ? null : _openStyleEditor,
              onTargetTap: _busy ? null : _onPreviewTargetTap,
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
        KeyedSubtree(
          key: line.priceAnchor,
          child: TextField(
            key: ValueKey('fast-price-$index'),
            controller: line.priceCtrl,
            focusNode: line.priceFocus,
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
                        line.setQty(line.qty - 1);
                      });
                    },
              icon: const Icon(Icons.remove_circle_outline),
            ),
            KeyedSubtree(
              key: line.qtyAnchor,
              child: SizedBox(
                width: 68,
                child: TextField(
                  key: ValueKey('fast-qty-$index'),
                  controller: line.qtyCtrl,
                  focusNode: line.qtyFocus,
                  enabled: !_busy,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                  onChanged: (v) {
                    setState(() => line.setQtyFromText(v));
                  },
                  onEditingComplete: line.normalizeQtyText,
                  onTapOutside: (_) => line.normalizeQtyText(),
                ),
              ),
            ),
            IconButton(
              onPressed: _busy
                  ? null
                  : () {
                      setState(() {
                        line.setQty(line.qty + 1);
                      });
                    },
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        const SizedBox(height: 8),
        KeyedSubtree(
          key: line.amountAnchor,
          child: TextField(
            key: ValueKey('fast-amount-$index'),
            controller: line.amountCtrl,
            focusNode: line.amountFocus,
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
