import 'package:barcode_widget/barcode_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/receipt.dart';
import '../../core/data/receipt_style.dart';
import '../../core/utils/receipt_format.dart';
import '../../core/providers/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/dialog_forms.dart';
import '../../l10n/app_localizations.dart';
import '../settings/receipt_style_screen.dart' show ReceiptStyleEditResult;

/// Receipt detail: B&W paper receipt card, real Code 128 barcode, Share /
/// Download / Print, Void with reason + audit trail.
///
/// Share and Download open the PDF preview screen first (Day 2 corrections
/// §6): the preview offers A4 / thermal 58 / 80mm, and its Share button
/// shares a genuine PDF file while Download writes a real `.pdf` — the old
/// plain-text `.txt` path is gone.
///
/// The "Print failed" banner appears only when a print attempt in this
/// session actually failed (Day 3: the button reprints via the connected
/// Bluetooth printer; with no printer it fails honestly and the PDF
/// share/download is still there).
class ReceiptDetailScreen extends ConsumerStatefulWidget {
  final int saleId;

  const ReceiptDetailScreen({required this.saleId, super.key});

  @override
  ConsumerState<ReceiptDetailScreen> createState() =>
      _ReceiptDetailScreenState();
}

class _ReceiptDetailScreenState extends ConsumerState<ReceiptDetailScreen> {
  bool _printFailed = false;

  void _openPdfPreview() {
    context.push('/receipts/${widget.saleId}/pdf');
  }

  /// Reprint: sends the recorded receipt to the connected Bluetooth
  /// printer (Day 3). Returns false — and shows the "Print failed"
  /// banner — when there is no printer or the print fails, instead of
  /// pretending it printed. The receipt itself is never blocked on
  /// printing: it always stays available as PDF.
  Future<void> _print(Receipt receipt, AppLocalizations l10n) async {
    final ok =
        await ref.read(printerProvider.notifier).printReceipt(receipt);
    if (!ok) {
      setState(() => _printFailed = true);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.receiptPrinted)),
      );
    }
  }

  Future<void> _void(Receipt receipt, AppLocalizations l10n) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.voidSale),
        content: Text(l10n.voidWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.voidSale),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // VoidReasonDialog owns its controller (see dialog_forms.dart): the old
    // version disposed its controller right after showDialog returned,
    // while the dialog subtree was still animating out, and crashed.
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => const VoidReasonDialog(),
    );
    if (reason == null || !mounted) return;
    await ref.read(saleRepositoryProvider).voidSale(
          receipt.saleId,
          reason.isEmpty ? l10n.voidSale : reason,
        );
    ref.invalidate(receiptProvider(widget.saleId));
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final receipt = ref.watch(receiptProvider(widget.saleId));
    final current = receipt.valueOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.receiptDetailTitle),
        actions: [
          // Halmashauri prints are the only styled template. This opens the
          // per-sale style editor; saving freezes the style on this sale.
          if (current?.isHalmashauri == true)
            IconButton(
              tooltip: l10n.receiptStyleTitle,
              icon: const Icon(Icons.tune),
              onPressed: () async {
                final result = await context
                    .push<ReceiptStyleEditResult>('/receipts/${widget.saleId}/style');
                if (result == null || !context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(l10n.styleSaved),
                    action: SnackBarAction(
                      label: l10n.styleUndo,
                      onPressed: () async {
                        await ref
                            .read(saleRepositoryProvider)
                            .setReceiptStyle(
                              widget.saleId,
                              result.previous.encode(),
                            );
                        ref.invalidate(receiptProvider(widget.saleId));
                      },
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      body: receipt.when(
        data: (r) {
          if (r == null) {
            return EmptyState(
              icon: Icons.receipt_long_outlined,
              title: l10n.noResults,
              hint: '',
            );
          }
          return _ReceiptBody(
            receipt: r,
            printFailed: _printFailed,
            onShare: _openPdfPreview,
            onDownload: _openPdfPreview,
            onPrint: () => _print(r, l10n),
            onVoid: () => _void(r, l10n),
          );
        },
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(
          message: e.toString(),
          onRetry: () => ref.invalidate(receiptProvider(widget.saleId)),
        ),
      ),
    );
  }
}

class _ReceiptBody extends StatelessWidget {
  final Receipt receipt;
  final bool printFailed;
  final VoidCallback onShare;
  final VoidCallback onDownload;
  final VoidCallback onPrint;
  final VoidCallback onVoid;

  const _ReceiptBody({
    required this.receipt,
    required this.printFailed,
    required this.onShare,
    required this.onDownload,
    required this.onPrint,
    required this.onVoid,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (printFailed)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.danger.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: AppColors.danger),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.printFailed)),
              ],
            ),
          ),
        // B&W paper receipt card (monochrome in every theme).
        // A Halmashauri sale renders the STAKABADHI YA MALIPO card
        // (Kumb. Na., payer/receiver, QR) instead of the standard one.
        if (receipt.isHalmashauri)
          HalmashauriReceiptCard(receipt: receipt)
        else
          Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.black87),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  receipt.businessName.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (receipt.businessAddress != null)
                  Text(
                    receipt.businessAddress!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12),
                  ),
                if (receipt.businessPhone != null)
                  Text(
                    receipt.businessPhone!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12),
                  ),
                Text(
                  'TIN: ${receipt.tin ?? '—'}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12),
                ),
                if (receipt.sellerLine != null)
                  Text(
                    'Served by ${receipt.sellerLine}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12),
                  ),
                const Divider(color: Colors.black26),
                _paperRow(l10n.receiptNo, receipt.receiptNo, mono: true),
                _paperRow(
                  l10n.statusLabel,
                  receipt.status == 'voided'
                      ? l10n.voidedStatus
                      : l10n.paidStatus,
                ),
                _paperRow('Date', formatReceiptDate(receipt.date)),
                _paperRow(l10n.customerTitle, receipt.customerName),
                const Divider(color: Colors.black26),
                ...receipt.lines.map(
                  (line) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(line.name, style: const TextStyle(fontSize: 13)),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            MonoText(
                              '${line.qty} x ${line.unitPrice.formatPlain()}',
                              color: Colors.black87,
                            ),
                            MonoText(
                              line.lineTotal.formatPlain(),
                              color: Colors.black87,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(color: Colors.black26),
                _paperRow(l10n.subtotal, receipt.subtotal.formatPlain(),
                    mono: true),
                if (receipt.discountAmount.minor > 0)
                  _paperRow(
                    receipt.discountLabel ?? l10n.discountLabel,
                    '-${receipt.discountAmount.formatPlain()}',
                    mono: true,
                  ),
                _paperRow(
                  l10n.vatLabel(receipt.taxRatePercent),
                  receipt.taxAmount.formatPlain(),
                  mono: true,
                ),
                _paperRow('TOTAL', receipt.total.format(),
                    bold: true, mono: true),
                const Divider(color: Colors.black26),
                _paperRow(l10n.paymentMethodTitle,
                    _paymentLabel(receipt.paymentMethod)),
                if (receipt.paymentReference != null)
                  _paperRow('Reference', receipt.paymentReference!),
                _paperRow(l10n.tendered, receipt.tendered.formatPlain(),
                    mono: true),
                _paperRow(l10n.change, receipt.changeDue.formatPlain(),
                    mono: true),
                const Divider(color: Colors.black26),
                // Real, machine-readable Code 128 barcode of the receipt
                // number (Day 2 corrections §5) — not a decorative image.
                //
                // The barcode identifies THIS TRANSACTION (for lookup /
                // reprint by receipt number). A product barcode identifies a
                // product — a different purpose; never mix the two, and
                // never invent a barcode value or a fiscal barcode.
                //
                // The explicit `style` is load-bearing: this card is wrapped
                // in a DefaultTextStyle with a colour but NO fontSize, and
                // barcode_widget's painter passes `fontHeight: style.fontSize`
                // to the barcode package, which asserts
                // `!drawText || fontHeight != null`. Without an explicit
                // fontSize the paint aborts in debug builds and NOTHING
                // renders on screen (the PDF path was never affected — it
                // passes its own textStyle with a font size). fontSize 12
                // matches the MonoText receipt number printed below it.
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  alignment: Alignment.center,
                  child: Column(
                    children: [
                      BarcodeWidget(
                        barcode: Barcode.code128(),
                        data: receipt.receiptNo,
                        width: 200,
                        height: 56,
                        color: Colors.black,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 4),
                      MonoText(
                        receipt.receiptNo,
                        size: 12,
                        color: Colors.black87,
                      ),
                    ],
                  ),
                ),
                const Text(
                  'ASANTE · THANK YOU',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onShare,
                icon: const Icon(Icons.share),
                label: Text(l10n.shareReceipt),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onDownload,
                icon: const Icon(Icons.download),
                label: Text(l10n.downloadPdf),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onPrint,
                icon: const Icon(Icons.print),
                label: Text(l10n.reprint),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (receipt.status != 'voided')
          OutlinedButton.icon(
            onPressed: onVoid,
            icon: const Icon(Icons.cancel_outlined),
            label: Text(l10n.voidSale),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger),
            ),
          ),
      ],
    );
  }

  Widget _paperRow(String label, String value,
      {bool bold = false, bool mono = false}) {
    final style = TextStyle(
      fontSize: 13,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    );
    // The receipt number is now 14 chars (YYYYMMDD-NNNN): label + value
    // no longer fits this Row unconstrained at phone width (it overflowed
    // by 37px at 360px in the reprint tests). The label yields — the
    // value, which is the identifier, never truncates or wraps.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: style,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          mono
              ? MonoText(value, color: Colors.black87)
              : Text(value, style: style),
        ],
      ),
    );
  }

  String _paymentLabel(String method) => switch (method) {
        'cash' => 'Cash',
        'mpesa' => 'M-Pesa',
        'tigopesa' => 'Tigo Pesa',
        'card' => 'Card',
        'credit' => 'Credit',
        _ => method,
      };
}

/// The Halmashauri receipt card (STAKABADHI YA MALIPO), shown on the
/// receipt detail screen for Halmashauri sales instead of the standard
/// card. Public so widget tests (and the preview render) can pump it
/// directly: business name, title, Na., Kumb. Na. (wrapped, never
/// truncated), Tarehe in DD/MM/YYYY HH:MM:SS, Maelezo / Kiasi (TZS),
/// the Number | Kiwango | Kiasi table, JUMLA, Mpokea Fedha, Mlipaji,
/// the genuine QR code of [Receipt.qrPayload], and the MWISHO footer.
/// No Code 128 barcode, no VAT/discount rows.
///
/// The explicit `style` on the QR widget is load-bearing for the same
/// reason as the barcode's (see the standard card): this card is wrapped
/// in a DefaultTextStyle with a colour but NO fontSize, and
/// barcode_widget's painter asserts on a null fontHeight.
class HalmashauriReceiptCard extends StatelessWidget {
  final Receipt receipt;

  /// True for a pre-sale preview: the QR is greyed so it can never be
  /// mistaken for a real, scannable receipt.
  final bool preview;

  /// Optional tap handler for the style editor's live preview: every
  /// editable region of the receipt is wrapped in its own tap target and
  /// reports the [ReceiptStyleSection] it belongs to. Null on read-only
  /// cards (receipt detail), so those keep their exact widget tree.
  final ValueChanged<ReceiptStyleSection>? onSectionTap;

  const HalmashauriReceiptCard({
    required this.receipt,
    this.preview = false,
    this.onSectionTap,
    super.key,
  });

  /// Wraps a receipt region in a tap target keyed by its editor section.
  /// Returns [child] untouched when nobody is listening for taps.
  Widget _region(ReceiptStyleSection section, Widget child) {
    final onTap = onSectionTap;
    if (onTap == null) return child;
    return GestureDetector(
      key: ValueKey('style-preview-region-${section.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(section),
      child: child,
    );
  }

  /// Maps a section style to Flutter text metrics. The card is a preview
  /// of the printed page, so the style is applied here too — otherwise
  /// the screen and the paper disagree ("what you see is what prints").
  ///
  /// Size steps mirror the thermal mapping: double-height/double-width
  /// scale the nominal 12px. Bold and alignment come straight from the
  /// section.
  TextStyle _textStyle(SectionStyle s, {Color color = Colors.black87}) {
    final scale = switch (s.size) {
      ReceiptSize.normal => 1.0,
      ReceiptSize.doubleHeight => 1.6,
      ReceiptSize.doubleWidth => 1.0,
      ReceiptSize.doubleBoth => 1.6,
    };
    return TextStyle(
      fontSize: 12 * scale,
      fontWeight: s.bold ? FontWeight.w700 : FontWeight.w400,
      color: color,
      fontFamily: s.font == ReceiptFont.sans ? 'Inter' : 'JetBrainsMono',
    );
  }

  TextAlign _alignOf(ReceiptAlign a) => switch (a) {
        ReceiptAlign.left => TextAlign.left,
        ReceiptAlign.center => TextAlign.center,
        ReceiptAlign.right => TextAlign.right,
      };

  TextAlign _align(SectionStyle s) => _alignOf(s.align);

  Alignment _alignment(SectionStyle s) => switch (s.align) {
        ReceiptAlign.left => Alignment.centerLeft,
        ReceiptAlign.center => Alignment.center,
        ReceiptAlign.right => Alignment.centerRight,
      };

  String _separatorText() {
    final style = receipt.style.separator;
    final count = style.count == 0 ? 32 : style.count;
    return style.char.char * count;
  }

  String? _dividerText() {
    final cfg = receipt.style.maelezoDivider;
    if (cfg.style == DividerStyle.none) return null;
    final count = cfg.count == 0 ? 32 : cfg.count;
    final ch = cfg.style == DividerStyle.dotted ? '.' : cfg.char.char;
    return cfg.style == DividerStyle.dashed
        ? List.generate(count, (i) => i.isEven ? ch : ' ').join()
        : ch * count;
  }

  /// Numeric style; adds the slashed-zero font feature when enabled and the
  /// section is mono (a proportional font has no fixed zero cell).
  TextStyle _numericStyle(SectionStyle s, {Color color = Colors.black87}) {
    final base = _textStyle(s, color: color);
    if (!receipt.style.slashedZero || s.font != ReceiptFont.mono) return base;
    return base.copyWith(fontFeatures: const [FontFeature.slashedZero()]);
  }

  @override
  Widget build(BuildContext context) {
    const black = Colors.black87;
    final style = receipt.style;
    final totalText = receipt.total.formatPlain();
    final generatedWords = amountInWordsFor(
      receipt.total.roundToTsh().minor ~/ 100,
      style.wordsLanguage,
    );
    final words = (style.wordsOverride ?? '').trim().isEmpty
        ? generatedWords
        : style.wordsOverride!.trim();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.black87),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (style.headerEnabled)
              _region(
                ReceiptStyleSection.header,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if ((receipt.businessAddress ?? '').trim().isNotEmpty)
                      Text(receipt.businessAddress!.trim(),
                          textAlign: _align(style.header),
                          style: _textStyle(style.header)),
                    if ((receipt.businessPhone ?? '').trim().isNotEmpty)
                      Text(receipt.businessPhone!.trim(),
                          textAlign: _align(style.header),
                          style: _textStyle(style.header)),
                    if ((receipt.tin ?? '').trim().isNotEmpty)
                      Text('TIN: ${receipt.tin!.trim()}',
                          textAlign: _align(style.header),
                          style: _textStyle(style.header)),
                  ],
                ),
              ),
            _region(
              ReceiptStyleSection.businessName,
              Text(
                receipt.businessName.toUpperCase(),
                textAlign: _align(style.businessName),
                style: _textStyle(style.businessName),
              ),
            ),
            const SizedBox(height: 4),
            _region(
              ReceiptStyleSection.separator,
              Text(
                _separatorText(),
                textAlign: _alignOf(style.separator.align),
                style: TextStyle(
                  fontSize: 12,
                  color: black,
                  fontWeight:
                      style.separator.bold ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
            _region(
              ReceiptStyleSection.title,
              Text(
                style.resolvedTitle,
                textAlign: _align(style.title),
                style: _textStyle(style.title),
              ),
            ),
            const SizedBox(height: 8),
            _region(
              ReceiptStyleSection.reference,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (style.reference.align == ReceiptAlign.center) ...[
                    Text('Na.',
                        textAlign: TextAlign.center,
                        style: _textStyle(style.reference)),
                    Text(receipt.naRef ?? '',
                        textAlign: TextAlign.center,
                        style: _textStyle(style.reference)),
                    Text('Kumb. Na.',
                        textAlign: TextAlign.center,
                        style: _textStyle(style.reference)),
                    Text(receipt.kumbNo ?? '',
                        textAlign: TextAlign.center,
                        style: _textStyle(style.reference)),
                  ] else ...[
                    _halRow('Na.', receipt.naRef ?? '',
                        _textStyle(style.reference),
                        _textStyle(style.reference)),
                    _halRow('Kumb. Na.', receipt.kumbNo ?? '',
                        _textStyle(style.reference),
                        _textStyle(style.reference)),
                  ],
                ],
              ),
            ),
            _region(
              ReceiptStyleSection.date,
              _halRow('Tarehe:', formatReceiptDateTime(receipt.date),
                  _textStyle(style.date), _textStyle(style.date)),
            ),
            if (receipt.status == 'voided')
              _region(
                ReceiptStyleSection.voided,
                Text(
                  'VOIDED',
                  textAlign: _align(style.voided),
                  style: _textStyle(style.voided),
                ),
              ),
            const Divider(color: Colors.black26),
            _region(
              ReceiptStyleSection.itemsHeader,
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Maelezo', style: _textStyle(style.itemsHeader)),
                  Text('Kiasi (TZS)', style: _textStyle(style.itemsHeader)),
                ],
              ),
            ),
            if (_dividerText() != null)
              _region(
                ReceiptStyleSection.divider,
                Text(
                  _dividerText()!,
                  style: TextStyle(
                    fontSize: 12,
                    color: black,
                    fontWeight: style.maelezoDivider.bold
                        ? FontWeight.w700
                        : FontWeight.w400,
                  ),
                ),
              ),
            const SizedBox(height: 4),
            for (final line in receipt.lines) ...[
              _region(
                ReceiptStyleSection.itemRows,
                Text(line.name, style: _textStyle(style.itemRows)),
              ),
              _region(
                ReceiptStyleSection.numbers,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text('Number',
                              style: _textStyle(
                                  style.numbers.copyWith(bold: true))),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text('Kiwango',
                              textAlign: TextAlign.right,
                              style: _textStyle(
                                  style.numbers.copyWith(bold: true))),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text('Kiasi',
                              textAlign: TextAlign.right,
                              style: _textStyle(
                                  style.numbers.copyWith(bold: true))),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text('${line.qty}',
                              style: _textStyle(style.numbers)),
                        ),
                        Expanded(
                          flex: 3,
                          child: Align(
                            alignment: _alignment(style.numbers),
                            child: Text(line.unitPrice.formatPlain(),
                                style: _numericStyle(style.numbers)),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Align(
                            alignment: _alignment(style.numbers),
                            child: Text(line.lineTotal.formatPlain(),
                                style: _numericStyle(style.numbers)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const Divider(color: Colors.black26),
            _region(
              ReceiptStyleSection.total,
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('JUMLA:', style: _textStyle(style.total)),
                  Flexible(
                    child: Text(
                      style.amountInWords
                          ? (style.wordsInBrackets
                              ? '$totalText ($words)'
                              : '$totalText $words')
                          : totalText,
                      textAlign: TextAlign.right,
                      style: _numericStyle(style.total),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.black26),
            _region(
              ReceiptStyleSection.parties,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _halRow('Mpokea Fedha:', receipt.receivedBy ?? '',
                      _textStyle(style.parties), _textStyle(style.parties)),
                  _halRow('Mlipaji:', receipt.paidBy ?? '',
                      _textStyle(style.parties), _textStyle(style.parties)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _region(
              ReceiptStyleSection.qr,
              Align(
                alignment: _alignment(style.qr),
                child: Opacity(
                  opacity: preview ? 0.25 : 1.0,
                  child: BarcodeWidget(
                    barcode: Barcode.qrCode(),
                    data: receipt.qrPayload,
                    width: 144,
                    height: 144,
                    color: Colors.black,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            ),
            _region(
              ReceiptStyleSection.footer,
              Text(
                '*** MWISHO WA STAKABADHI ***',
                textAlign: _align(style.footer),
                style: _textStyle(style.footer),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Label + value row where the value may wrap (the 33-char Kumb. Na.
  /// and long payer/receiver names wrap onto following lines instead of
  /// truncating or overflowing the card).
  Widget _halRow(
    String label,
    String value,
    TextStyle labelStyle,
    TextStyle valueStyle,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: labelStyle),
          const SizedBox(width: 8),
          Expanded(
            child: Text(value, style: valueStyle),
          ),
        ],
      ),
    );
  }
}
