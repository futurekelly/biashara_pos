import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/receipt.dart';
import '../../core/providers/providers.dart';
import '../../core/services/pdf_service.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Receipt PDF preview: A4 (branded) or thermal 58/80mm (monochrome).
/// Share via the native share sheet, download as a real `.pdf` file, or
/// print through the system print dialog. The PDF bytes come from the
/// recorded sale — never a renamed text file.
class ReceiptPdfPreviewScreen extends ConsumerStatefulWidget {
  final int saleId;

  const ReceiptPdfPreviewScreen({required this.saleId, super.key});

  @override
  ConsumerState<ReceiptPdfPreviewScreen> createState() =>
      _ReceiptPdfPreviewScreenState();
}

class _ReceiptPdfPreviewScreenState
    extends ConsumerState<ReceiptPdfPreviewScreen> {
  ReceiptPdfLayout _layout = ReceiptPdfLayout.a4;

  /// True once the user picks a layout explicitly. Until then a
  /// Halmashauri receipt defaults to the business's paper-width thermal
  /// layout (thermal-first); a standard receipt defaults to A4.
  bool _userPicked = false;

  /// The layout to render [receipt] with: the user's pick when they made
  /// one, otherwise the Halmashauri thermal default above.
  ReceiptPdfLayout _layoutFor(Receipt receipt, int paperWidthMm) {
    if (_userPicked) return _layout;
    if (receipt.isHalmashauri) {
      return paperWidthMm <= 58
          ? ReceiptPdfLayout.thermal58
          : ReceiptPdfLayout.thermal80;
    }
    return _layout;
  }

  /// Cached bytes per layout so PdfPreview's build callback does not
  /// regenerate the document on every rebuild.
  final _cache = <ReceiptPdfLayout, Uint8List>{};

  Future<Uint8List> _buildPdf(Receipt receipt, ReceiptPdfLayout layout) async {
    final cached = _cache[layout];
    if (cached != null) return cached;
    final bytes = await ref
        .read(pdfServiceProvider)
        .buildReceiptPdf(receipt, layout: layout);
    final data = Uint8List.fromList(bytes);
    _cache[layout] = data;
    return data;
  }

  String _fileName(Receipt receipt) => 'receipt-${receipt.receiptNo}.pdf';

  /// On-screen width cap for the PdfPreview, per layout.
  ///
  /// Without a cap, PdfPreview renders the page at the full screen width
  /// (minus a small margin): a 58mm thermal page (148pt wide) is blown up
  /// to ~344px on a 360px phone — a 2.3x scale, so 9pt text appears ~21pt
  /// and the receipt is far taller than the screen. The cap keeps the
  /// preview looking like a receipt in the hand while using more of the
  /// available width than the old 244/336 caps did.
  ///
  /// The design caps are proportional to the real paper widths
  /// (80/58 = 1.38, and 414/300 = 1.38), so on wide screens the two thermal
  /// layouts keep their true relative sizes. On a narrow phone the screen
  /// clamp applies to 80mm first (360 − 32 = 328), so the ratio flattens
  /// there — the receipt still fits, which matters more than the ratio.
  ///
  /// This is PREVIEW ONLY — the PDF page dimensions and the printer output
  /// dimensions are untouched (see pdf_service.dart); a downloaded or
  /// printed receipt is still exactly 58mm / 80mm / A4.
  /// A4 has no cap (it is already a full-width page).
  double? _maxPreviewWidth(BuildContext context, ReceiptPdfLayout layout) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    // Leave room for the preview's own page margins + scrollbar.
    final maxUsable = screenWidth - 32;
    return switch (layout) {
      ReceiptPdfLayout.a4 => null,
      // 58mm paper at ~5.2 logical px per mm (readable ~16pt on screen).
      ReceiptPdfLayout.thermal58 => maxUsable < 300 ? maxUsable : 300,
      // 80mm paper at the same scale, preserving the 80/58 ratio.
      ReceiptPdfLayout.thermal80 => maxUsable < 414 ? maxUsable : 414,
    };
  }

  Future<void> _share(
    Receipt receipt,
    AppLocalizations l10n,
    ReceiptPdfLayout layout,
  ) async {
    final bytes = await _buildPdf(receipt, layout);
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, _fileName(receipt)));
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: '${l10n.receiptDetailTitle} ${receipt.receiptNo}',
      ),
    );
  }

  Future<void> _download(
    Receipt receipt,
    AppLocalizations l10n,
    ReceiptPdfLayout layout,
  ) async {
    final bytes = await _buildPdf(receipt, layout);
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, _fileName(receipt)));
    await file.writeAsBytes(bytes, flush: true);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.pdfSaved}: ${file.path}')),
      );
    }
  }

  Future<void> _print(Receipt receipt, ReceiptPdfLayout layout) async {
    final bytes = await _buildPdf(receipt, layout);
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: _fileName(receipt),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final receiptAsync = ref.watch(receiptProvider(widget.saleId));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.pdfPreviewTitle)),
      body: receiptAsync.when(
        data: (receipt) {
          if (receipt == null) {
            return EmptyState(
              icon: Icons.receipt_long_outlined,
              title: l10n.noResults,
              hint: '',
            );
          }
          // The effective layout: Halmashauri defaults to the business's
          // thermal width until the user picks otherwise; A4 stays
          // selectable for every receipt.
          final paperWidth =
              ref.watch(currentBusinessProvider)?.paperWidth ?? 80;
          final layout = _layoutFor(receipt, paperWidth);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: SegmentedButton<ReceiptPdfLayout>(
                  segments: [
                    ButtonSegment(
                      value: ReceiptPdfLayout.a4,
                      label: Text(l10n.a4Layout),
                    ),
                    ButtonSegment(
                      value: ReceiptPdfLayout.thermal80,
                      label: const Text('80 mm'),
                    ),
                    ButtonSegment(
                      value: ReceiptPdfLayout.thermal58,
                      label: const Text('58 mm'),
                    ),
                  ],
                  selected: {layout},
                  onSelectionChanged: (selected) {
                    setState(() {
                      _userPicked = true;
                      _layout = selected.first;
                    });
                  },
                ),
              ),
              Expanded(
                child: PdfPreview(
                  build: (format) => _buildPdf(receipt, layout),
                  maxPageWidth: _maxPreviewWidth(context, layout),
                  allowPrinting: false,
                  allowSharing: false,
                  canChangePageFormat: false,
                  canChangeOrientation: false,
                  canDebug: false,
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _share(receipt, l10n, layout),
                          icon: const Icon(Icons.share_outlined),
                          label: Text(l10n.sharePdf),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _download(receipt, l10n, layout),
                          icon: const Icon(Icons.download_outlined),
                          label: Text(l10n.downloadPdf),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _print(receipt, layout),
                          icon: const Icon(Icons.print_outlined),
                          label: Text(l10n.printReceipt),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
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
