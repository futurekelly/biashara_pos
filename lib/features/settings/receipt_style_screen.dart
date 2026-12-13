import 'package:drift/drift.dart' as drift;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/app_database.dart';
import '../../core/data/halmashauri.dart';
import '../../core/data/receipt.dart';
import '../../core/data/receipt_style.dart';
import '../../core/providers/providers.dart';
import '../../core/utils/money.dart';
import '../../l10n/app_localizations.dart';
import '../receipts/receipt_detail_screen.dart' show HalmashauriReceiptCard;

/// Receipt style editor.
///
/// Two modes:
/// * [saleId] == null — edits the BUSINESS default (future sales).
/// * [saleId] != null — edits THIS sale's frozen style; saving freezes it
///   on the sale and optionally also makes it the business default.
///
/// The live preview uses the same [HalmashauriReceiptCard] as the receipt
/// detail screen, so the preview, the screen and the print agree.
class ReceiptStyleScreen extends ConsumerStatefulWidget {
  final int? saleId;

  const ReceiptStyleScreen({this.saleId, super.key});

  @override
  ConsumerState<ReceiptStyleScreen> createState() =>
      _ReceiptStyleScreenState();
}

class _ReceiptStyleScreenState extends ConsumerState<ReceiptStyleScreen> {
  late ReceiptStyle _draft;
  bool _useAsDefault = false;
  bool _saving = false;

  bool get _isSale => widget.saleId != null;

  @override
  void initState() {
    super.initState();
    final business = ref.read(currentBusinessProvider);
    _draft = ReceiptStyle.decode(business?.receiptStyleJson);
    if (_isSale) {
      // A saved sale carries its frozen style; loading it is asynchronous,
      // so start from the business style and refine once the row arrives.
      _loadSaleStyle();
    }
  }

  Future<void> _loadSaleStyle() async {
    final sale =
        await ref.read(saleRepositoryProvider).getById(widget.saleId!);
    if (!mounted || sale == null) return;
    final frozen = ReceiptStyle.decode(
      sale.receiptStyleJson ??
          ref.read(currentBusinessProvider)?.receiptStyleJson,
    );
    setState(() => _draft = frozen);
  }

  void _update(ReceiptStyle next) => setState(() => _draft = next);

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
    } else {
      await repo.updateBusiness(
        BusinessesCompanion(
          receiptStyleJson: drift.Value(_draft.encode()),
        ),
      );
      ref.read(currentBusinessProvider.notifier).state =
          await repo.getBusiness();
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Receipt _sample(AppLocalizations l10n) {
    final business = ref.read(currentBusinessProvider);
    final name = business?.name.isNotEmpty == true
        ? business!.name
        : l10n.businessNameHint;
    return Receipt(
      saleId: widget.saleId ?? 0,
      receiptNo: '20261213-0001',
      status: 'paid',
      date: DateTime.now(),
      businessName: name,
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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l10n.receiptStyleSubtitle,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(l10n.stylePreviewLabel,
                      style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 8),
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: paperWidth <= 58 ? 240 : 300,
                      ),
                      child: HalmashauriReceiptCard(
                        receipt: _sample(l10n),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$paperWidth mm',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          if (_isSale)
            SwitchListTile(
              title: Text(l10n.styleUseAsDefault),
              value: _useAsDefault,
              onChanged: (v) => setState(() => _useAsDefault = v),
            ),
          const SizedBox(height: 8),
          _sectionTile(
            l10n.styleSectionBusinessName,
            _draft.businessName,
            (v) => _update(_draft.copyWith(businessName: v)),
          ),
          _sectionTile(
            l10n.styleSectionTitle,
            _draft.title,
            (v) => _update(_draft.copyWith(title: v)),
          ),
          _sectionTile(
            l10n.styleSectionReference,
            _draft.reference,
            (v) => _update(_draft.copyWith(reference: v)),
          ),
          _sectionTile(
            l10n.styleSectionDate,
            _draft.date,
            (v) => _update(_draft.copyWith(date: v)),
          ),
          _sectionTile(
            l10n.styleSectionVoided,
            _draft.voided,
            (v) => _update(_draft.copyWith(voided: v)),
          ),
          _sectionTile(
            l10n.styleSectionSeparator,
            const SectionStyle(align: ReceiptAlign.center),
            (v) {},
            extras: _separatorExtras(l10n),
            hideTextControls: true,
          ),
          _sectionTile(
            l10n.styleSectionItemsHeader,
            _draft.itemsHeader,
            (v) => _update(_draft.copyWith(itemsHeader: v)),
          ),
          _sectionTile(
            l10n.styleSectionDivider,
            const SectionStyle(),
            (v) {},
            extras: _dividerExtras(l10n),
            hideTextControls: true,
          ),
          _sectionTile(
            l10n.styleSectionItemRows,
            _draft.itemRows,
            (v) => _update(_draft.copyWith(itemRows: v)),
          ),
          _sectionTile(
            l10n.styleSectionNumbers,
            _draft.numbers,
            (v) => _update(_draft.copyWith(numbers: v)),
            extras: _numbersExtras(l10n),
          ),
          _sectionTile(
            l10n.styleSectionTotal,
            _draft.total,
            (v) => _update(_draft.copyWith(total: v)),
            extras: _totalExtras(l10n),
          ),
          _sectionTile(
            l10n.styleSectionParties,
            _draft.parties,
            (v) => _update(_draft.copyWith(parties: v)),
          ),
          _sectionTile(
            l10n.styleSectionQr,
            _draft.qr,
            (v) => _update(_draft.copyWith(qr: v)),
          ),
          _sectionTile(
            l10n.styleSectionFooter,
            _draft.footer,
            (v) => _update(_draft.copyWith(footer: v)),
          ),
          const SizedBox(height: 8),
          Text(l10n.styleThermalNote,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _update(ReceiptStyle.halmashauriDefault()),
            icon: const Icon(Icons.restart_alt),
            label: Text(l10n.styleResetDefault),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _sectionTile(
    String label,
    SectionStyle value,
    ValueChanged<SectionStyle> onChanged, {
    Widget? extras,
    bool hideTextControls = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return Card(
      child: ExpansionTile(
        title: Text(label),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!hideTextControls) ...[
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
          if (extras != null) extras,
        ],
      ),
    );
  }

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
            ButtonSegment(value: ReceiptFont.mono, label: Text(l10n.styleFontMono)),
            ButtonSegment(value: ReceiptFont.sans, label: Text(l10n.styleFontSans)),
          ],
          selected: {value.font},
          onSelectionChanged: (s) =>
              onChanged(value.copyWith(font: s.first)),
        ),
        Text(l10n.styleFontNote,
            style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  Widget _sizePicker(
    AppLocalizations l10n,
    SectionStyle value,
    ValueChanged<SectionStyle> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.styleSize,
            style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            for (final size in ReceiptSize.values)
              ChoiceChip(
                label: Text(switch (size) {
                  ReceiptSize.normal => l10n.styleSizeNormal,
                  ReceiptSize.doubleHeight => l10n.styleSizeTall,
                  ReceiptSize.doubleWidth => l10n.styleSizeWide,
                  ReceiptSize.doubleBoth => l10n.styleSizeBoth,
                }),
                selected: value.size == size,
                onSelected: (_) =>
                    onChanged(value.copyWith(size: size)),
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
          segments: [
            ButtonSegment(
                value: ReceiptAlign.left,
                icon: const Icon(Icons.format_align_left)),
            ButtonSegment(
                value: ReceiptAlign.center,
                icon: const Icon(Icons.format_align_center)),
            ButtonSegment(
                value: ReceiptAlign.right,
                icon: const Icon(Icons.format_align_right)),
          ],
          selected: {value.align},
          onSelectionChanged: (s) =>
              onChanged(value.copyWith(align: s.first)),
        ),
      ],
    );
  }

  Widget _separatorExtras(AppLocalizations l10n) {
    final s = _draft.separator;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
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
                onSelected: (_) =>
                    _update(_draft.copyWith(separator: s.copyWith(char: c))),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _numberStepper(
          l10n.styleSeparatorCount,
          s.count,
          (v) => _update(
            _draft.copyWith(separator: s.copyWith(count: v)),
          ),
          min: 0,
          max: 80,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.styleBold),
          value: s.bold,
          onChanged: (v) => _update(
            _draft.copyWith(separator: s.copyWith(bold: v)),
          ),
        ),
      ],
    );
  }

  Widget _dividerExtras(AppLocalizations l10n) {
    final d = _draft.maelezoDivider;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.styleDivider,
            style: Theme.of(context).textTheme.labelMedium),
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
        const SizedBox(height: 8),
        _numberStepper(
          l10n.styleSeparatorCount,
          d.count,
          (v) => _update(
            _draft.copyWith(maelezoDivider: d.copyWith(count: v)),
          ),
          min: 0,
          max: 80,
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
    );
  }

  Widget _numbersExtras(AppLocalizations l10n) {
    return Column(
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.styleSlashedZero),
          subtitle: Text(l10n.styleSlashedZeroNote),
          value: _draft.slashedZero,
          onChanged: (v) =>
              _update(_draft.copyWith(slashedZero: v)),
        ),
      ],
    );
  }

  Widget _totalExtras(AppLocalizations l10n) {
    return Column(
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.styleAmountInWords),
          value: _draft.amountInWords,
          onChanged: (v) =>
              _update(_draft.copyWith(amountInWords: v)),
        ),
      ],
    );
  }

  Widget _numberStepper(
    String label,
    int value,
    ValueChanged<int> onChanged, {
    required int min,
    required int max,
  }) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        IconButton(
          onPressed: value <= min ? null : () => onChanged(value - 1),
          icon: const Icon(Icons.remove_circle_outline),
        ),
        Text('$value'),
        IconButton(
          onPressed: value >= max ? null : () => onChanged(value + 1),
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}
