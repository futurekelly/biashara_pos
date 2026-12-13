import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/receipt.dart';
import '../../core/providers/providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';
import 'sale_celebration.dart';

/// Receipt Success: green check (static under Reduce animations, otherwise a
/// particle burst + check draw), "Paid!", total, mini-receipt, Share /
/// Download / Print, "New sale".
///
/// Share / Download open the PDF preview screen (Day 2 corrections §6):
/// A4 / thermal layouts, genuine PDF bytes — the old plain-text `.txt`
/// path is gone.
class ReceiptSuccessScreen extends ConsumerWidget {
  final int? saleId;

  /// True only when this screen is opened straight after a sale was saved
  /// (`sale_screen.dart`). Opening an old receipt does not celebrate.
  final bool celebrate;

  const ReceiptSuccessScreen({
    this.saleId,
    this.celebrate = false,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final id = saleId ?? ref.watch(lastSaleIdProvider);
    if (id == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.successTitle)),
        body: EmptyState(
          icon: Icons.receipt_long_outlined,
          title: l10n.noSalesToday,
          hint: l10n.successTitle,
        ),
      );
    }
    final receipt = ref.watch(receiptProvider(id));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.successTitle)),
      body: receipt.when(
        data: (r) => r == null
            ? EmptyState(
                icon: Icons.receipt_long_outlined,
                title: l10n.noResults,
                hint: '',
              )
            : _SuccessBody(receipt: r, celebrate: celebrate),
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(
          message: e.toString(),
          onRetry: () => ref.invalidate(receiptProvider(id)),
        ),
      ),
    );
  }
}

class _SuccessBody extends ConsumerWidget {
  final Receipt receipt;
  final bool celebrate;

  const _SuccessBody({required this.receipt, required this.celebrate});

  void _openPdfPreview(BuildContext context) {
    context.push('/receipts/${receipt.saleId}/pdf');
  }

  /// Prints the just-completed receipt on the connected printer (Day 3).
  /// With no printer connected this fails honestly with a message — the
  /// receipt is never lost: it stays available as PDF.
  Future<void> _print(
    BuildContext context,
    WidgetRef ref,
    Receipt receipt,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final ok =
        await ref.read(printerProvider.notifier).printReceipt(receipt);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? l10n.receiptPrinted : l10n.printFailedDetail),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    // Both the app setting and the Android system "remove animations"
    // setting suppress the burst.
    final reduceAnimations = ref.watch(themeProvider).reduceAnimations ||
        MediaQuery.of(context).disableAnimations;
    final celebrateSale = celebrate && !reduceAnimations;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: celebrateSale
              ? SaleCelebration(seed: receipt.saleId)
              : reduceAnimations
                  ? const _CheckCircle()
                  : TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.6, end: 1.0),
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeOutBack,
                      builder: (context, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: const _CheckCircle(),
                    ),
        ),
        const SizedBox(height: 16),
        Text(
          l10n.successTitle,
          style: Theme.of(context).textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          l10n.successSubtitle(receipt.receiptNo),
          style: Theme.of(context).textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          receipt.total.format(),
          style: Theme.of(context).textTheme.displayLarge?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontSize: 28,
              ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        _MiniReceipt(receipt: receipt),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openPdfPreview(context),
                icon: const Icon(Icons.share),
                label: Text(l10n.shareReceipt),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openPdfPreview(context),
                icon: const Icon(Icons.download),
                label: Text(l10n.downloadPdf),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _print(context, ref, receipt),
                icon: const Icon(Icons.print),
                label: Text(l10n.printReceipt),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GradientButton(
          label: l10n.newSaleAgain,
          onPressed: () => context.go('/sale'),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => context.push('/receipts/${receipt.saleId}'),
          child: Text(l10n.viewReceiptBtn),
        ),
      ],
    );
  }
}

class _CheckCircle extends StatelessWidget {
  const _CheckCircle();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Theme.of(context).colorScheme.primary,
        boxShadow: [
          BoxShadow(
            color: Theme.of(context)
                .colorScheme
                .primary
                .withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: const Icon(Icons.check, color: Colors.white, size: 48),
    );
  }
}

class _MiniReceipt extends StatelessWidget {
  final Receipt receipt;

  const _MiniReceipt({required this.receipt});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // The receipt number is now 14 chars (YYYYMMDD-NNNN), so
                // a long business name + the number no longer fits this
                // Row unconstrained — the name yields, the number never
                // truncates.
                Flexible(
                  child: Text(
                    receipt.businessName,
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                MonoText(receipt.receiptNo),
              ],
            ),
            const Divider(),
            ...receipt.lines.map(
              (line) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text('${line.name} × ${line.qty}'),
                    ),
                    MonoText(line.lineTotal.formatPlain()),
                  ],
                ),
              ),
            ),
            const Divider(),
            // Halmashauri: the Kumb. Na. is the receipt's identity — it
            // shows here too (wrapped, never truncated), plus the
            // payer/receiver names when they fit.
            if (receipt.isHalmashauri && receipt.kumbNo != null) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Kumb. Na.'),
                  const SizedBox(width: 8),
                  Expanded(
                    child: MonoText(receipt.kumbNo!),
                  ),
                ],
              ),
              if (receipt.receivedBy != null &&
                  receipt.receivedBy!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Mpokea Fedha:'),
                      Flexible(
                        child: Text(
                          receipt.receivedBy!,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              if (receipt.paidBy != null && receipt.paidBy!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Mlipaji:'),
                      Flexible(
                        child: Text(
                          receipt.paidBy!,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'TOTAL',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                MonoText(
                  receipt.total.format(),
                  weight: FontWeight.w700,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
