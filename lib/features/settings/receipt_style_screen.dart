import 'package:drift/drift.dart' as drift;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/app_database.dart';
import '../../core/data/halmashauri.dart';
import '../../core/data/receipt.dart';
import '../../core/data/receipt_style.dart';
import '../../core/providers/providers.dart';
import '../../core/utils/money.dart';
import '../../l10n/app_localizations.dart';
import '../halmashauri/kumb_suffix_dialog.dart' show showKumbSuffixDialog;
import '../receipts/thermal_receipt_preview.dart'
    show PreviewPaperWidthToggle, ThermalReceiptPreview;

/// One editable receipt line shared between the verify sheet and the draft
/// style editor. The controllers are owned by [FastPrintScreen]; the editor
/// binds to the same instances so both surfaces read and write one draft.
class ReceiptDraftLine {
  final int? productId;
  final TextEditingController nameCtrl;
  final TextEditingController priceCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController amountCtrl;
  final FocusNode nameFocus = FocusNode();
  final FocusNode priceFocus = FocusNode();
  final FocusNode qtyFocus = FocusNode();
  final FocusNode amountFocus = FocusNode();
  final GlobalKey priceAnchor = GlobalKey();
  final GlobalKey qtyAnchor = GlobalKey();
  final GlobalKey amountAnchor = GlobalKey();
  int qty;
  bool amountOverridden;

  ReceiptDraftLine({
    this.productId,
    required String name,
    required int priceMinor,
    required int amountMinor,
  })  : nameCtrl = TextEditingController(text: name),
        priceCtrl = TextEditingController(text: '${priceMinor ~/ 100}'),
        qtyCtrl = TextEditingController(text: '1'),
        amountCtrl = TextEditingController(text: '${amountMinor ~/ 100}'),
        qty = 1,
        amountOverridden = false;

  String get name => nameCtrl.text.trim();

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
    nameCtrl.dispose();
    priceCtrl.dispose();
    qtyCtrl.dispose();
    amountCtrl.dispose();
    nameFocus.dispose();
    priceFocus.dispose();
    qtyFocus.dispose();
    amountFocus.dispose();
  }
}

/// The verify sheet's live draft values exposed to the style editor while
/// the draft editor is open. The editor mutates these same controllers; the
/// verify sheet snapshots and restores them on cancel/back.
class ReceiptDraftBinding {
  final List<ReceiptDraftLine> lines;
  final TextEditingController receiverCtrl;
  final TextEditingController payerCtrl;
  final String automaticKumbNo;
  final int? manualKumbSuffix;
  final Future<bool> Function(int suffix) isKumbSuffixUsed;
  final ValueChanged<int?> onManualKumbSuffixChanged;

  const ReceiptDraftBinding({
    required this.lines,
    required this.receiverCtrl,
    required this.payerCtrl,
    required this.automaticKumbNo,
    required this.manualKumbSuffix,
    required this.isKumbSuffixUsed,
    required this.onManualKumbSuffixChanged,
  });
}

/// Returned by the editor so the caller can offer Undo and, in draft mode,
/// receive the edited style.
class ReceiptStyleEditResult {
  final ReceiptStyle previous;
  final ReceiptStyle saved;
  final int? saleId;

  const ReceiptStyleEditResult({
    required this.previous,
    required this.saved,
    this.saleId,
  });
}

/// Receipt style editor.
///
/// Three modes:
/// * [saleId] != null — edits THIS sale's frozen style.
/// * [draftMode] == true — pre-sale draft mode: edits a draft initialised
///   from the business style, previews [previewBuilder], returns the style
///   to the caller; nothing persists unless "use as default" is on.
/// * otherwise — edits the BUSINESS default (future sales).
class ReceiptStyleScreen extends ConsumerStatefulWidget {
  final int? saleId;

  /// Draft mode: build the preview receipt from the current draft values.
  final Receipt Function(ReceiptStyle style)? previewBuilder;
  final bool draftMode;

  /// Draft mode: the style already edited in this verify-sheet session.
  /// Null starts from the business default style.
  final ReceiptStyle? initialStyle;

  /// Section to expand and scroll to right after the first frame. The
  /// verify sheet passes the preview region the user tapped.
  final ReceiptStyleSection? initialSection;

  /// Live verify-sheet draft values for the draft editor opened from the
  /// verify sheet. Null in Settings default and per-sale modes.
  final ReceiptDraftBinding? draftBinding;

  const ReceiptStyleScreen({
    this.saleId,
    this.previewBuilder,
    this.draftMode = false,
    this.initialStyle,
    this.initialSection,
    this.draftBinding,
    super.key,
  });

  @override
  ConsumerState<ReceiptStyleScreen> createState() =>
      _ReceiptStyleScreenState();
}

class _ReceiptStyleScreenState extends ConsumerState<ReceiptStyleScreen> {
  static const _editorScrollKey = ValueKey('style-editor-scroll');

  late ReceiptStyle _draft;
  late ReceiptStyle _original;
  bool _useAsDefault = false;
  bool _saving = false;
  bool _previewExpanded = true;

  /// Preview-only paper width (58 | 80), defaulting to the business paper
  /// width. Toggling it changes ONLY the on-screen thermal-grid preview —
  /// it never writes businesses.paperWidth or the saved style.
  late int _previewWidth;

  /// Per-sale mode: the actual sale's receipt (real Kumb. Na., Na., items,
  /// parties, date), loaded once so the preview shows the real receipt
  /// with the draft style applied rather than a sample.
  Receipt? _saleReceipt;

  // One anchor + ExpansionTile controller per section, so the preview can
  // expand, scroll to and highlight any section even while it is offscreen
  // (the list is a SingleChildScrollView, so every tile is always built).
  final _sectionKeys = <ReceiptStyleSection, GlobalKey>{};
  final _sectionControllers = <ReceiptStyleSection, ExpansibleController>{};
  ReceiptStyleSection? _highlighted;
  int _highlightTick = 0;

  // Controllers live in the State: creating them in build() resets the
  // cursor on every keystroke.
  final _businessNameCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _titleFocus = FocusNode();
  final _wordsCtrl = TextEditingController();
  final _kumbSuffixCtrl = TextEditingController();
  int? _manualKumbSuffix;

  /// Shared draft controllers this editor is listening to. Any edit — from
  /// this editor's fields, a programmatic recompute (qty/rate -> kiasi) or
  /// the verify sheet underneath — must rebuild the live preview.
  final _boundControllers = <TextEditingController>[];

  bool get _isSale => widget.saleId != null;
  bool get _isDraft => widget.draftMode;
  bool get _perReceipt => _isSale || _isDraft;

  @override
  void initState() {
    super.initState();
    final business = ref.read(currentBusinessProvider);
    _original = widget.draftMode && widget.initialStyle != null
        ? widget.initialStyle!
        : ReceiptStyle.decode(business?.receiptStyleJson);
    _draft = _original;
    _previewWidth = (business?.paperWidth ?? 80) <= 58 ? 58 : 80;
    _businessNameCtrl.text = _draft.businessNameText ?? business?.name ?? '';
    _titleCtrl.text = _draft.titleText ?? '';
    _wordsCtrl.text = _draft.wordsOverride ?? '';
    _manualKumbSuffix = widget.draftBinding?.manualKumbSuffix;
    _kumbSuffixCtrl.text = _kumbSuffixText();
    _bindDraftControllers();
    if (_isSale) _loadSaleStyle();
    final initial = widget.initialSection;
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _jumpToSection(initial);
      });
    }
  }

  void _onDraftControllerChanged() {
    if (mounted) setState(() {});
  }

  void _bindDraftControllers() {
    final binding = widget.draftBinding;
    if (binding == null) return;
    final controllers = <TextEditingController>[
      binding.receiverCtrl,
      binding.payerCtrl,
      for (final line in binding.lines) ...[
        line.nameCtrl,
        line.priceCtrl,
        line.qtyCtrl,
        line.amountCtrl,
      ],
    ];
    for (final controller in controllers) {
      controller.addListener(_onDraftControllerChanged);
      _boundControllers.add(controller);
    }
  }

  @override
  void dispose() {
    for (final controller in _boundControllers) {
      controller.removeListener(_onDraftControllerChanged);
    }
    for (final controller in _sectionControllers.values) {
      controller.dispose();
    }
    _businessNameCtrl.dispose();
    _titleCtrl.dispose();
    _titleFocus.dispose();
    _wordsCtrl.dispose();
    _kumbSuffixCtrl.dispose();
    super.dispose();
  }

  int? get _automaticSuffix {
    final kumbNo = widget.draftBinding?.automaticKumbNo ?? '';
    if (!kumbNo.startsWith(kumbNoPrefix)) return null;
    return int.tryParse(kumbNo.substring(kumbNoPrefix.length));
  }

  String _kumbSuffixText() =>
      '${_manualKumbSuffix ?? _automaticSuffix ?? ''}';

  GlobalKey _anchorFor(ReceiptStyleSection section) =>
      _sectionKeys.putIfAbsent(section, GlobalKey.new);

  ExpansibleController _controllerFor(ReceiptStyleSection section) =>
      _sectionControllers.putIfAbsent(section, ExpansibleController.new);

  /// Expands [section]'s tile, scrolls it into view and flashes a brief
  /// highlight over it. Called from a preview-region tap or once on open
  /// when the verify sheet passed [ReceiptStyleScreen.initialSection].
  void _jumpToSection(ReceiptStyleSection section) {
    _controllerFor(section).expand();
    setState(() {
      _highlighted = section;
      _highlightTick++;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _sectionKeys[section]?.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: 0.04,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
      if (section == ReceiptStyleSection.title) {
        // ExpansionTile builds its body on the frame after expand(), so
        // focus the title field once the expanded body is mounted.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _titleFocus.requestFocus();
        });
      }
    });
  }

  Future<void> _loadSaleStyle() async {
    final sale =
        await ref.read(saleRepositoryProvider).getById(widget.saleId!);
    if (!mounted || sale == null) return;
    final receipt = await buildReceipt(ref.read(databaseProvider), sale);
    if (!mounted) return;
    setState(() {
      _original = ReceiptStyle.decode(sale.receiptStyleJson);
      _draft = _original;
      _businessNameCtrl.text =
          _draft.businessNameText ?? receipt.businessName;
      _titleCtrl.text = _draft.titleText ?? '';
      _wordsCtrl.text = _draft.wordsOverride ?? '';
      _saleReceipt = receipt;
    });
  }

  void _update(ReceiptStyle next) => setState(() => _draft = next);

  Future<void> _editKumbSuffix() async {
    final binding = widget.draftBinding;
    if (binding == null) return;
    final l10n = AppLocalizations.of(context)!;
    final result = await showKumbSuffixDialog(
      context: context,
      l10n: l10n,
      automaticKumbNo: binding.automaticKumbNo,
      manualSuffix: _manualKumbSuffix,
      isUsed: binding.isKumbSuffixUsed,
    );
    if (!mounted || result == null) return;
    final next = result < 0 ? null : result;
    binding.onManualKumbSuffixChanged(next);
    setState(() {
      _manualKumbSuffix = next;
      _kumbSuffixCtrl.text = _kumbSuffixText();
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final repo = ref.read(businessRepositoryProvider);
    if (_isSale) {
      await ref
          .read(saleRepositoryProvider)
          .setReceiptStyle(widget.saleId!, _draft.encode());
      ref.invalidate(receiptProvider(widget.saleId!));
      if (_useAsDefault) {
        await repo.updateBusiness(
          BusinessesCompanion(
            receiptStyleJson: drift.Value(_draft.encode()),
          ),
        );
        ref.read(currentBusinessProvider.notifier).state =
            await repo.getBusiness();
      }
    } else if (_isDraft) {
      // Draft mode: nothing persists unless the client chose "this and
      // future receipts". The caller receives the style and passes it to
      // recordSale as styleOverride (frozen on that one sale).
      if (_useAsDefault) {
        await repo.updateBusiness(
          BusinessesCompanion(
            receiptStyleJson: drift.Value(_draft.encode()),
          ),
        );
        ref.read(currentBusinessProvider.notifier).state =
            await repo.getBusiness();
      }
    } else {
      await repo.updateBusiness(
        BusinessesCompanion(
          receiptStyleJson: drift.Value(_draft.encode()),
        ),
      );
      ref.read(currentBusinessProvider.notifier).state =
          await repo.getBusiness();
    }
    if (mounted) {
      Navigator.of(context).pop(
        ReceiptStyleEditResult(
          previous: _original,
          saved: _draft,
          saleId: widget.saleId,
        ),
      );
    }
  }

  Future<void> _confirmReset(AppLocalizations l10n) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.styleResetConfirmTitle),
        content: Text(l10n.styleResetConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (ok == true) _update(ReceiptStyle.halmashauriDefault());
  }

  Receipt _sample(AppLocalizations l10n) {
    // Draft mode: preview the receipt being composed in the verify sheet
    // (real next Kumb. Na./receipt serial + the sale's Na., greyed QR).
    if (_isDraft && widget.previewBuilder != null) {
      return widget.previewBuilder!(_draft);
    }
    // Per-sale tune: the ACTUAL saved sale (its real Kumb. Na., Na.,
    // items, parties and date) with the draft style applied on top.
    final saleReceipt = _saleReceipt;
    final business = ref.read(currentBusinessProvider);
    if (_isSale && saleReceipt != null) {
      return saleReceipt.copyWith(
        style: _draft,
        businessName: _draft.resolvedBusinessName(saleReceipt.businessName),
      );
    }
    final name = business?.name.isNotEmpty == true
        ? business!.name
        : l10n.businessNameHint;
    return Receipt(
      saleId: widget.saleId ?? 0,
      receiptNo: '20261213-0001',
      status: 'paid',
      date: DateTime.now(),
      businessName: _draft.resolvedBusinessName(name),
      businessAddress: business?.address,
      businessPhone: business?.phone,
      businessEmail: business?.email,
      tin: business?.tin,
      customerName: l10n.walkIn,
      lines: [
        ReceiptLine(
          name: 'Mahindi',
          qty: 1,
          unitPrice: const Money(200000),
          lineTotal: const Money(200000),
        ),
      ],
      subtotal: const Money(200000),
      discountAmount: const Money(0),
      discountLabel: null,
      taxRatePercent: 0,
      taxAmount: const Money(0),
      total: const Money(200000),
      paymentMethod: 'cash',
      paymentReference: null,
      tendered: const Money(200000),
      changeDue: const Money(0),
      currency: business?.currency ?? 'TSH',
      kumbNo: 'MC1353562023000262024250000000000',
      naRef: '72C87034-2F1F-40E5-A9B8-6E0FCF4816D3',
      receivedBy: 'Juma Khamis',
      paidBy: 'Amina Juma',
      template: ReceiptTemplate.halmashauri,
      style: _draft,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final business = ref.watch(currentBusinessProvider);
    final paperWidth = business?.paperWidth ?? 80;
    final paperCap = paperWidth <= 58 ? 32 : 48;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.receiptStyleTitle),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(l10n.save),
          ),
        ],
      ),
      body: Column(
        children: [
          _previewPanel(l10n),
          Expanded(
            child: SingleChildScrollView(
              key: _editorScrollKey,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.receiptStyleSubtitle,
                      style: Theme.of(context).textTheme.bodySmall),
                  if (_perReceipt) ...[
                    const SizedBox(height: 8),
                    RadioGroup<bool>(
                      groupValue: _useAsDefault,
                      onChanged: (v) =>
                          setState(() => _useAsDefault = v ?? false),
                      child: Column(
                        children: [
                          RadioListTile<bool>(
                            value: false,
                            title: Text(l10n.styleUseAsDefaultOff),
                          ),
                          RadioListTile<bool>(
                            value: true,
                            title: Text(l10n.styleUseAsDefaultOn),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  // Sections follow the printed receipt top to bottom:
                  // header block, business name, separator, title,
                  // reference, date, voided, items header, divider, item
                  // rows, numbers, total, parties, QR, footer.
                  _group(l10n.styleGroupHeader),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.styleHeaderEnabled),
                    value: _draft.headerEnabled,
                    onChanged: (v) =>
                        _update(_draft.copyWith(headerEnabled: v)),
                  ),
                  _tile(
                    ReceiptStyleSection.header,
                    _sectionTile(
                      ReceiptStyleSection.header,
                      l10n.styleGroupHeader,
                      _draft.header,
                      (v) => _update(_draft.copyWith(header: v)),
                    ),
                  ),
                  _tile(
                    ReceiptStyleSection.businessName,
                    _sectionTile(
                      ReceiptStyleSection.businessName,
                      l10n.styleSectionBusinessName,
                      _draft.businessName,
                      (v) => _update(_draft.copyWith(businessName: v)),
                      leading: [_businessNameField(l10n)],
                    ),
                  ),
                  _tile(
                    ReceiptStyleSection.separator,
                    _separatorTile(
                        ReceiptStyleSection.separator, l10n, paperCap),
                  ),
                  _tile(
                    ReceiptStyleSection.title,
                    _titleTile(ReceiptStyleSection.title, l10n),
                  ),
                  _group(l10n.styleGroupReference),
                  _tile(
                    ReceiptStyleSection.reference,
                    _sectionTile(
                      ReceiptStyleSection.reference,
                      l10n.styleSectionReference,
                      _draft.reference,
                      (v) => _update(_draft.copyWith(reference: v)),
                      leading: _kumbSuffixFields(l10n),
                    ),
                  ),
                  _tile(
                    ReceiptStyleSection.date,
                    _sectionTile(
                      ReceiptStyleSection.date,
                      l10n.styleSectionDate,
                      _draft.date,
                      (v) => _update(_draft.copyWith(date: v)),
                    ),
                  ),
                  _tile(
                    ReceiptStyleSection.voided,
                    _sectionTile(
                      ReceiptStyleSection.voided,
                      l10n.styleSectionVoided,
                      _draft.voided,
                      (v) => _update(_draft.copyWith(voided: v)),
                    ),
                  ),
                  _group(l10n.styleGroupItems),
                  _tile(
                    ReceiptStyleSection.itemsHeader,
                    _sectionTile(
                      ReceiptStyleSection.itemsHeader,
                      l10n.styleSectionItemsHeader,
                      _draft.itemsHeader,
                      (v) => _update(_draft.copyWith(itemsHeader: v)),
                    ),
                  ),
                  _tile(
                    ReceiptStyleSection.divider,
                    _dividerTile(ReceiptStyleSection.divider, l10n, paperCap),
                  ),
                  _tile(
                    ReceiptStyleSection.itemRows,
                    _sectionTile(
                      ReceiptStyleSection.itemRows,
                      l10n.styleSectionItemRows,
                      _draft.itemRows,
                      (v) => _update(_draft.copyWith(itemRows: v)),
                      leading: _itemNameFields(l10n),
                    ),
                  ),
                  _tile(
                    ReceiptStyleSection.numbers,
                    _numbersTile(ReceiptStyleSection.numbers, l10n),
                  ),
                  _group(l10n.styleGroupTotals),
                  _tile(
                    ReceiptStyleSection.total,
                    _totalTile(ReceiptStyleSection.total, l10n),
                  ),
                  _group(l10n.styleGroupFooter),
                  _tile(
                    ReceiptStyleSection.parties,
                    _sectionTile(
                      ReceiptStyleSection.parties,
                      l10n.styleSectionParties,
                      _draft.parties,
                      (v) => _update(_draft.copyWith(parties: v)),
                      leading: _partyFields(l10n),
                    ),
                  ),
                  _tile(
                    ReceiptStyleSection.qr,
                    _sectionTile(
                      ReceiptStyleSection.qr,
                      l10n.styleSectionQr,
                      _draft.qr,
                      (v) => _update(_draft.copyWith(qr: v)),
                    ),
                  ),
                  _tile(
                    ReceiptStyleSection.footer,
                    _sectionTile(
                      ReceiptStyleSection.footer,
                      l10n.styleSectionFooter,
                      _draft.footer,
                      (v) => _update(_draft.copyWith(footer: v)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () => _confirmReset(l10n),
                    icon: const Icon(Icons.restart_alt),
                    label: Text(l10n.styleResetDefault),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Sticky live preview pinned above the scrolling section list. It stays
  /// mounted and updates on every draft change, and can be collapsed
  /// because it can eat a phone screen when expanded. It renders the
  /// thermal-grid [ThermalReceiptPreview] — the exact lines the ESC/POS
  /// printer emits — at the preview-only width (80/58 mm), and its lines
  /// are tappable via [ThermalReceiptPreview.onSectionTap].
  Widget _previewPanel(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final maxPreviewHeight =
        (MediaQuery.sizeOf(context).height * 0.28).clamp(150.0, 260.0);
    return Card(
      key: const ValueKey('style-preview-panel'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(l10n.stylePreviewLabel,
                      style: theme.textTheme.labelLarge),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () =>
                      setState(() => _previewExpanded = !_previewExpanded),
                  icon: Icon(
                    _previewExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                  ),
                  label: Text(_previewExpanded
                      ? l10n.stylePreviewHide
                      : l10n.stylePreviewShow),
                ),
              ],
            ),
          ),
          if (_previewExpanded) ...[
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxPreviewHeight),
              child: SingleChildScrollView(
                key: const ValueKey('style-preview-scroll'),
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: _previewWidth <= 58 ? 240 : 300,
                    ),
                    child: ThermalReceiptPreview(
                      receipt: _sample(l10n),
                      paperWidthMm: _previewWidth,
                      // In draft mode the preview is pre-sale: grey the QR.
                      preview: _isDraft,
                      onSectionTap: _jumpToSection,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(l10n.stylePreviewTapHint,
                        style: theme.textTheme.bodySmall),
                  ),
                  const SizedBox(width: 8),
                  PreviewPaperWidthToggle(
                    paperWidthMm: _previewWidth,
                    onChanged: (v) => setState(() => _previewWidth = v),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Wraps an editor section tile with its scroll anchor and the brief
  /// highlight overlay used when the preview jumps to it.
  Widget _tile(ReceiptStyleSection section, Widget tile) {
    return KeyedSubtree(
      key: _anchorFor(section),
      child: _SectionHighlight(
        section: section,
        active: _highlighted == section,
        tick: _highlightTick,
        child: tile,
      ),
    );
  }

  Widget _group(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 4),
        child: Text(
          title.toUpperCase(),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
        ),
      );

  Widget _businessNameField(AppLocalizations l10n) => TextField(
        key: const ValueKey('style-business-name-field'),
        controller: _businessNameCtrl,
        decoration: InputDecoration(
          labelText: l10n.businessNameLabel,
          hintText: ref.read(currentBusinessProvider)?.name,
        ),
        textCapitalization: TextCapitalization.words,
        onChanged: (v) {
          final text = v.trim();
          _update(text.isEmpty
              ? _draft.copyWith(clearBusinessNameText: true)
              : _draft.copyWith(businessNameText: text));
        },
      );

  List<Widget> _kumbSuffixFields(AppLocalizations l10n) {
    final binding = widget.draftBinding;
    if (binding == null) return const [];
    return [
      TextField(
        key: const ValueKey('style-kumb-suffix-field'),
        controller: _kumbSuffixCtrl,
        readOnly: true,
        onTap: _editKumbSuffix,
        decoration: InputDecoration(
          labelText: l10n.kumbSuffixLabel,
          helperText: l10n.kumbAutomaticNext(binding.automaticKumbNo),
          helperMaxLines: 2,
          suffixIcon: const Icon(Icons.edit_outlined),
        ),
      ),
    ];
  }

  List<Widget> _itemNameFields(AppLocalizations l10n) {
    final lines = widget.draftBinding?.lines;
    if (lines == null || lines.isEmpty) return const [];
    return [
      for (var i = 0; i < lines.length; i++) ...[
        TextField(
          key: ValueKey('style-item-name-$i'),
          controller: lines[i].nameCtrl,
          decoration: InputDecoration(
            labelText: lines.length > 1
                ? '${l10n.productLabel} ${i + 1}'
                : l10n.productLabel,
          ),
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
        ),
        if (i < lines.length - 1) const SizedBox(height: 8),
      ],
    ];
  }

  List<Widget> _numberFields(AppLocalizations l10n) {
    final lines = widget.draftBinding?.lines;
    if (lines == null || lines.isEmpty) return const [];
    return [
      for (var i = 0; i < lines.length; i++) ...[
        if (lines.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '${l10n.productLabel} ${i + 1}',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: ValueKey('style-qty-$i'),
                controller: lines[i].qtyCtrl,
                focusNode: lines[i].qtyFocus,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.fastQty,
                  isDense: true,
                ),
                onChanged: (v) =>
                    setState(() => lines[i].setQtyFromText(v)),
                onEditingComplete: lines[i].normalizeQtyText,
                onTapOutside: (_) {
                  lines[i].normalizeQtyText();
                  setState(() {});
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                key: ValueKey('style-rate-$i'),
                controller: lines[i].priceCtrl,
                focusNode: lines[i].priceFocus,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.fastPrice,
                  prefixText: 'TSh ',
                  isDense: true,
                ),
                onChanged: (_) {
                  lines[i].syncComputed();
                  setState(() {});
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          key: ValueKey('style-amount-$i'),
          controller: lines[i].amountCtrl,
          focusNode: lines[i].amountFocus,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: l10n.fastAmount,
            prefixText: 'TSh ',
            helperText: lines[i].amountOverridden
                ? l10n.fastOverrideAmount
                : l10n.fastAmount,
          ),
          onChanged: (_) => setState(() => lines[i].amountOverridden = true),
        ),
        if (lines[i].amountOverridden)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() {
                lines[i].amountOverridden = false;
                lines[i].syncComputed();
              }),
              child: Text(l10n.exactAmount),
            ),
          ),
        if (i < lines.length - 1) const Divider(height: 20),
      ],
    ];
  }

  List<Widget> _partyFields(AppLocalizations l10n) {
    final binding = widget.draftBinding;
    if (binding == null) return const [];
    return [
      TextField(
        key: const ValueKey('style-receiver-field'),
        controller: binding.receiverCtrl,
        decoration: InputDecoration(labelText: l10n.fastReceiver),
        textCapitalization: TextCapitalization.words,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 8),
      TextField(
        key: const ValueKey('style-payer-field'),
        controller: binding.payerCtrl,
        decoration: InputDecoration(
          labelText: l10n.fastPayer,
          hintText: l10n.partyHint,
        ),
        textCapitalization: TextCapitalization.words,
        onChanged: (_) => setState(() {}),
      ),
    ];
  }

  Widget _sectionTile(
    ReceiptStyleSection section,
    String label,
    SectionStyle value,
    ValueChanged<SectionStyle> onChanged, {
    List<Widget> leading = const [],
  }) {
    final l10n = AppLocalizations.of(context)!;
    return Card(
      child: ExpansionTile(
        key: ValueKey('style-section-${section.name}'),
        controller: _controllerFor(section),
        title: Text(label),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (leading.isNotEmpty) ...[
            ...leading,
            const SizedBox(height: 12),
          ],
          _fontPicker(l10n, value, onChanged),
          const SizedBox(height: 8),
          _sizePicker(l10n, value, onChanged),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.styleBold),
            value: value.bold,
            onChanged: (v) => onChanged(value.copyWith(bold: v)),
          ),
          _alignPicker(l10n, value, onChanged),
        ],
      ),
    );
  }

  Widget _titleTile(ReceiptStyleSection section, AppLocalizations l10n) {
    return Card(
      child: ExpansionTile(
        key: ValueKey('style-section-${section.name}'),
        controller: _controllerFor(section),
        title: Text(l10n.styleSectionTitle),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('style-title-field'),
            controller: _titleCtrl,
            focusNode: _titleFocus,
            decoration: InputDecoration(
              labelText: l10n.styleTitleText,
              hintText: l10n.styleTitleTextHint,
            ),
            onChanged: (v) {
              final t = v.trim();
              _update(t.isEmpty
                  ? _draft.copyWith(clearTitleText: true)
                  : _draft.copyWith(titleText: t));
            },
          ),
          const SizedBox(height: 8),
          _fontPicker(l10n, _draft.title,
              (v) => _update(_draft.copyWith(title: v))),
          const SizedBox(height: 8),
          _sizePicker(l10n, _draft.title,
              (v) => _update(_draft.copyWith(title: v))),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.styleBold),
            value: _draft.title.bold,
            onChanged: (v) =>
                _update(_draft.copyWith(title: _draft.title.copyWith(bold: v))),
          ),
          _alignPicker(l10n, _draft.title,
              (v) => _update(_draft.copyWith(title: v))),
        ],
      ),
    );
  }

  Widget _numbersTile(ReceiptStyleSection section, AppLocalizations l10n) {
    final s = _draft.numbers;
    final fields = _numberFields(l10n);
    return Card(
      child: ExpansionTile(
        key: ValueKey('style-section-${section.name}'),
        controller: _controllerFor(section),
        title: Text(l10n.styleSectionNumbers),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fields.isNotEmpty) ...[
            ...fields,
            const SizedBox(height: 12),
          ],
          _fontPicker(l10n, s, (v) => _update(_draft.copyWith(numbers: v))),
          const SizedBox(height: 8),
          _sizePicker(l10n, s, (v) => _update(_draft.copyWith(numbers: v))),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.styleBold),
            value: s.bold,
            onChanged: (v) =>
                _update(_draft.copyWith(numbers: s.copyWith(bold: v))),
          ),
          _alignPicker(l10n, s, (v) => _update(_draft.copyWith(numbers: v))),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.styleSlashedZero),
            value: _draft.slashedZero,
            onChanged: (v) => _update(_draft.copyWith(slashedZero: v)),
          ),
          Wrap(
            spacing: 12,
            children: [
              Text('0', style: _previewStyle(s)),
              Text('0',
                  style: _previewStyle(s).copyWith(
                    fontFeatures: const [FontFeature.slashedZero()],
                  )),
            ],
          ),
        ],
      ),
    );
  }

  Widget _totalTile(ReceiptStyleSection section, AppLocalizations l10n) {
    final t = _draft.total;
    return Card(
      child: ExpansionTile(
        key: ValueKey('style-section-${section.name}'),
        controller: _controllerFor(section),
        title: Text(l10n.styleSectionTotal),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _fontPicker(l10n, t, (v) => _update(_draft.copyWith(total: v))),
          const SizedBox(height: 8),
          _sizePicker(l10n, t, (v) => _update(_draft.copyWith(total: v))),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.styleBold),
            value: t.bold,
            onChanged: (v) =>
                _update(_draft.copyWith(total: t.copyWith(bold: v))),
          ),
          _alignPicker(l10n, t, (v) => _update(_draft.copyWith(total: v))),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.styleAmountInWords),
            value: _draft.amountInWords,
            onChanged: (v) => _update(_draft.copyWith(amountInWords: v)),
          ),
          if (_draft.amountInWords) ...[
            SegmentedButton<WordsLanguage>(
              segments: [
                ButtonSegment(
                    value: WordsLanguage.english,
                    label: Text(l10n.styleWordsEnglish)),
                ButtonSegment(
                    value: WordsLanguage.swahili,
                    label: Text(l10n.styleWordsSwahili)),
              ],
              selected: {_draft.wordsLanguage},
              onSelectionChanged: (s) =>
                  _update(_draft.copyWith(wordsLanguage: s.first)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.styleWordsBrackets),
              value: _draft.wordsInBrackets,
              onChanged: (v) =>
                  _update(_draft.copyWith(wordsInBrackets: v)),
            ),
            if (_perReceipt) ...[
              TextField(
                key: const ValueKey('style-words-field'),
                controller: _wordsCtrl,
                decoration: InputDecoration(
                  labelText: l10n.styleWordsCustom,
                  hintText: _generatedWordsSample(),
                ),
                onChanged: (v) {
                  final t = v.trim();
                  _update(t.isEmpty
                      ? _draft.copyWith(clearWordsOverride: true)
                      : _draft.copyWith(wordsOverride: t));
                },
              ),
            ] else
              Text(l10n.styleWordsCustomBusinessNote,
                  style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  String _generatedWordsSample() => amountInWordsFor(
        200000 ~/ 100,
        _draft.wordsLanguage,
      );

  TextStyle _previewStyle(SectionStyle s) => TextStyle(
        fontFamily: s.font == ReceiptFont.sans ? 'Inter' : 'JetBrainsMono',
        fontSize: 18,
        fontWeight: s.bold ? FontWeight.w700 : FontWeight.w400,
      );

  Widget _fontPicker(
    AppLocalizations l10n,
    SectionStyle value,
    ValueChanged<SectionStyle> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.styleFont,
            style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        SegmentedButton<ReceiptFont>(
          segments: [
            ButtonSegment(
              value: ReceiptFont.mono,
              label: Text(l10n.styleFontTypewriter),
              icon: const Text('Aa 123',
                  style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11)),
            ),
            ButtonSegment(
              value: ReceiptFont.sans,
              label: Text(l10n.styleFontPlain),
              icon: const Text('Aa 123',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 11)),
            ),
          ],
          selected: {value.font},
          onSelectionChanged: (s) => onChanged(value.copyWith(font: s.first)),
        ),
      ],
    );
  }

  Widget _sizePicker(
    AppLocalizations l10n,
    SectionStyle value,
    ValueChanged<SectionStyle> onChanged,
  ) {
    final narrow = (ref.read(currentBusinessProvider)?.paperWidth ?? 80) <= 58;
    final sizes = narrow
        ? const [ReceiptSize.normal, ReceiptSize.doubleHeight]
        : ReceiptSize.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.styleSize,
            style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            for (final size in sizes)
              ChoiceChip(
                label: Text(switch (size) {
                  ReceiptSize.normal => l10n.styleSizeNormal,
                  ReceiptSize.doubleHeight => l10n.styleSizeTall,
                  ReceiptSize.doubleWidth => l10n.styleSizeWide,
                  ReceiptSize.doubleBoth => l10n.styleSizeBoth,
                }),
                selected: value.size == size,
                onSelected: (_) => onChanged(value.copyWith(size: size)),
              ),
          ],
        ),
      ],
    );
  }

  Widget _alignPicker(
    AppLocalizations l10n,
    SectionStyle value,
    ValueChanged<SectionStyle> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.styleAlign,
            style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        SegmentedButton<ReceiptAlign>(
          segments: const [
            ButtonSegment(
                value: ReceiptAlign.left,
                icon: Icon(Icons.format_align_left)),
            ButtonSegment(
                value: ReceiptAlign.center,
                icon: Icon(Icons.format_align_center)),
            ButtonSegment(
                value: ReceiptAlign.right,
                icon: Icon(Icons.format_align_right)),
          ],
          selected: {value.align},
          onSelectionChanged: (s) => onChanged(value.copyWith(align: s.first)),
        ),
      ],
    );
  }

  Widget _separatorTile(
      ReceiptStyleSection section, AppLocalizations l10n, int paperCap) {
    final s = _draft.separator;
    return Card(
      child: ExpansionTile(
        key: ValueKey('style-section-${section.name}'),
        controller: _controllerFor(section),
        title: Text(l10n.styleSectionSeparator),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.styleSeparatorChar,
              style: Theme.of(context).textTheme.labelMedium),
          Wrap(
            spacing: 8,
            children: [
              for (final c in SeparatorChar.values)
                ChoiceChip(
                  label: Text(c.char),
                  selected: s.char == c,
                  onSelected: (_) => _update(
                    _draft.copyWith(separator: s.copyWith(char: c)),
                  ),
                ),
            ],
          ),
          _countStepper(
            l10n,
            s.count,
            (v) => _update(_draft.copyWith(separator: s.copyWith(count: v))),
            max: paperCap,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.styleBold),
            value: s.bold,
            onChanged: (v) =>
                _update(_draft.copyWith(separator: s.copyWith(bold: v))),
          ),
        ],
      ),
    );
  }

  Widget _dividerTile(
      ReceiptStyleSection section, AppLocalizations l10n, int paperCap) {
    final d = _draft.maelezoDivider;
    return Card(
      child: ExpansionTile(
        key: ValueKey('style-section-${section.name}'),
        controller: _controllerFor(section),
        title: Text(l10n.styleSectionDivider),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final style in DividerStyle.values)
                ChoiceChip(
                  label: Text(switch (style) {
                    DividerStyle.none => l10n.styleDividerNone,
                    DividerStyle.dotted => l10n.styleDividerDotted,
                    DividerStyle.dashed => l10n.styleDividerDashed,
                    DividerStyle.solid => l10n.styleDividerSolid,
                  }),
                  selected: d.style == style,
                  onSelected: (_) => _update(
                    _draft.copyWith(
                      maelezoDivider: d.copyWith(style: style),
                    ),
                  ),
                ),
            ],
          ),
          _countStepper(
            l10n,
            d.count,
            (v) => _update(
              _draft.copyWith(maelezoDivider: d.copyWith(count: v)),
            ),
            max: paperCap,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.styleBold),
            value: d.bold,
            onChanged: (v) => _update(
              _draft.copyWith(maelezoDivider: d.copyWith(bold: v)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _countStepper(
    AppLocalizations l10n,
    int value,
    ValueChanged<int> onChanged, {
    required int max,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.styleSeparatorCount)),
            IconButton(
              onPressed: value <= 0 ? null : () => onChanged(value - 1),
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text('$value'),
            IconButton(
              onPressed: value >= max ? null : () => onChanged(value + 1),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        if (value >= max)
          Text(l10n.styleCountCapped(max),
              style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// Brief flash over the section the preview jumped to. Starts at full
/// strength on every jump (a [tick] bump restarts it, so tapping the same
/// preview region twice flashes again), fades out over ~1.4 s and then
/// removes its overlay so the tile is left exactly as it was.
class _SectionHighlight extends StatefulWidget {
  final ReceiptStyleSection section;
  final bool active;
  final int tick;
  final Widget child;

  const _SectionHighlight({
    required this.section,
    required this.active,
    required this.tick,
    required this.child,
  });

  @override
  State<_SectionHighlight> createState() => _SectionHighlightState();
}

class _SectionHighlightState extends State<_SectionHighlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.forward(from: 0);
  }

  @override
  void didUpdateWidget(covariant _SectionHighlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && (!oldWidget.active || widget.tick != oldWidget.tick)) {
      _controller.forward(from: 0);
    } else if (!widget.active && oldWidget.active) {
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        if (!widget.active || _controller.isCompleted) return child!;
        final color = Theme.of(context).colorScheme.primary;
        return Stack(
          children: [
            child!,
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  key: ValueKey('style-highlight-${widget.section.name}'),
                  opacity: 1 - _controller.value,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: color.withValues(alpha: 0.16),
                      border: Border.all(color: color, width: 2),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
