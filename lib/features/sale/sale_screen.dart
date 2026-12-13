import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' as drift;
import 'package:go_router/go_router.dart';

import '../../core/data/app_database.dart';
import '../../core/data/halmashauri.dart';
import '../../core/data/repositories.dart';
import '../../core/providers/providers.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/category_icons.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/dialog_forms.dart';
import '../../l10n/app_localizations.dart';
import 'barcode_scanner_screen.dart';

/// New Sale — the 8-state flow from new-sale-states.md lives inside this one
/// screen as sections (cart → checkout → payment), not separate routes.
///
/// (a) empty cart — products grid + empty cart state
/// (b) populated cart — lines with qty steppers + remove
/// (c) discount — control reading the business default (5% demo, configurable)
/// (d) customer selection — walk-in default, list, add new
/// (e) checkout review — lines + totals
/// (f) payment selection — Cash / M-Pesa / Tigo Pesa / Card
/// (g) insufficient payment — red error, shortfall, sale must NOT complete
/// (h) success — hand-off to /receipt-success
class SaleScreen extends ConsumerStatefulWidget {
  const SaleScreen({super.key});

  @override
  ConsumerState<SaleScreen> createState() => _SaleScreenState();
}

class _SaleScreenState extends ConsumerState<SaleScreen> {
  final _search = TextEditingController();
  final _tendered = TextEditingController();
  String _category = 'All';

  @override
  void dispose() {
    _search.dispose();
    _tendered.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final draft = ref.watch(saleProvider);
    final products = ref.watch(productsProvider);
    // An empty cart always shows the cart step, whatever step was stored.
    final step = draft.isEmpty ? SaleStep.cart : draft.step;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.saleTitle),
        leading: step != SaleStep.cart
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => ref.read(saleProvider.notifier).goToStep(
                      step == SaleStep.payment
                          ? SaleStep.checkout
                          : SaleStep.cart,
                    ),
              )
            : null,
        actions: [
          if (draft.lines.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => ref.read(saleProvider.notifier).reset(),
              tooltip: l10n.cancel,
            ),
        ],
      ),
      body: switch (step) {
        SaleStep.cart => _buildCart(context, ref, l10n, draft, products),
        SaleStep.checkout => _buildCheckout(context, ref, l10n, draft),
        SaleStep.payment => _buildPayment(context, ref, l10n, draft),
      },
    );
  }

  /// Scan-to-add: scan a barcode, look the product up locally, add it to
  /// the cart. Unknown barcode → offer to create a product with that code.
  /// Scanning needs a real device camera (see BarcodeScannerScreen).
  Future<void> _scanAndAdd(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final code = await context.push<String>('/scan');
    if (code == null || code.isEmpty || !context.mounted) return;
    final lookup = await lookupScannedCode(ref, code);
    if (!context.mounted) return;
    if (lookup.product != null) {
      ref.read(saleProvider.notifier).addProduct(lookup.product!);
      return;
    }
    final create = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.barcodeNotFound),
        content: Text('${l10n.barcodeNotFoundAction}\n\n$code'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.createProduct),
          ),
        ],
      ),
    );
    if (create == true && context.mounted) {
      context.push('/products/add');
    }
  }

  // ------------------------------------------------------------------ cart

  Widget _buildCart(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    SaleDraft draft,
    AsyncValue<List<Product>> products,
  ) {
    final categoryAsync = ref.watch(categoriesProvider);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: l10n.searchProductsHint,
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (v) =>
                      ref.read(productsSearchProvider.notifier).state = v,
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                onPressed: () => _scanAndAdd(context, ref),
                icon: const Icon(Icons.qr_code_scanner),
                tooltip: l10n.scanBarcode,
              ),
            ],
          ),
        ),
        Expanded(
          child: products.when(
            data: (list) {
              final categories = <String>{
                'All',
                ...list.map((p) => p.category),
              }.toList();
              final filtered = list
                  .where(
                    (p) => _category == 'All' || p.category == _category,
                  )
                  .toList();
              return Column(
                children: [
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: categories
                          .map(
                            (c) => CategoryChip(
                              label: c == 'All' ? l10n.allCategories : c,
                              selected: _category == c,
                              onTap: () => setState(() => _category = c),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: filtered.isEmpty
                        ? EmptyState(
                            icon: Icons.inventory_2_outlined,
                            title: l10n.noResults,
                            hint: l10n.searchProductsHint,
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              // 0.75 (was 0.85): taller tiles. At 0.85 a tile
                              // is ~186px tall and its inner Column ~162px,
                              // but a 2-line name + price + stock/chip needs
                              // ~175px — a 13px bottom overflow on every
                              // tile. At 0.75 the inner Column is ~187px, so
                              // even a 3-line name fits.
                              childAspectRatio: 0.75,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (context, i) {
                              final product = filtered[i];
                              final inCart = draft.lines
                                  .where((l) => l.product.id == product.id)
                                  .fold(0, (s, l) => s + l.qty);
                              final categoryList = categoryAsync.maybeWhen(
                                data: (list) => list,
                                orElse: () => <Category>[],
                              );
                              return _ProductTile(
                                product: product,
                                categories: categoryList,
                                inCart: inCart,
                                onTap: () => ref
                                    .read(saleProvider.notifier)
                                    .addProduct(product),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
            loading: () => const LoadingState(),
            error: (e, _) => ErrorState(
              message: e.toString(),
              onRetry: () => ref.invalidate(productsProvider),
            ),
          ),
        ),
        if (draft.lines.isNotEmpty) _cartSheet(context, ref, l10n, draft),
      ],
    );
  }

  Widget _cartSheet(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    SaleDraft draft,
  ) {
    final totals = draft.totals;
    // Halmashauri businesses never show VAT/discount UI (decision 6):
    // their tax rate is 0 and discounts are off, so there is nothing to
    // edit — the totals below are already correct without them.
    final isHal = isHalmashauriBusiness(ref.watch(currentBusinessProvider));
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(l10n.cartTitle,
                    style: Theme.of(context).textTheme.titleMedium),
                Text(
                  '${draft.lines.length} item${draft.lines.length == 1 ? '' : 's'}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...draft.lines.map((line) {
              return Row(
                children: [
                  Expanded(
                    child: Text(
                      line.product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline, size: 20),
                    onPressed: () => ref
                        .read(saleProvider.notifier)
                        .setQty(line.product.id, line.qty - 1),
                  ),
                  Text('${line.qty}',
                      style: Theme.of(context).textTheme.titleMedium),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, size: 20),
                    onPressed: () => ref
                        .read(saleProvider.notifier)
                        .setQty(line.product.id, line.qty + 1),
                  ),
                  SizedBox(
                    width: 76,
                    child: MonoText(
                      line.lineTotal.formatPlain(),
                      weight: FontWeight.w600,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: () => ref
                        .read(saleProvider.notifier)
                        .setQty(line.product.id, 0),
                    tooltip: l10n.delete,
                  ),
                ],
              );
            }),
            const Divider(),
            if (!isHal) _DiscountRow(draft: draft),
            if (!isHal) const SizedBox(height: 4),
            _CustomerRow(draft: draft),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(l10n.total,
                    style: Theme.of(context).textTheme.titleMedium),
                MonoText(
                  totals.total.format(),
                  size: 18,
                  weight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ),
            const SizedBox(height: 12),
            GradientButton(
              label: l10n.checkoutTitle,
              onPressed: () =>
                  ref.read(saleProvider.notifier).goToStep(SaleStep.checkout),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------- checkout

  Widget _buildCheckout(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    SaleDraft draft,
  ) {
    final totals = draft.totals;
    final isHal = isHalmashauriBusiness(ref.watch(currentBusinessProvider));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l10n.reviewOrder, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                ...draft.lines.map((line) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${line.product.name} × ${line.qty}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        MonoText(line.lineTotal.formatPlain()),
                      ],
                    ),
                  );
                }),
                const Divider(),
                _totalRow(l10n.subtotal, totals.subtotal.formatPlain()),
                if (totals.discountAmount.minor > 0)
                  _totalRow(
                    l10n.discountLabel,
                    '-${totals.discountAmount.formatPlain()}',
                  ),
                if (!isHal)
                  _totalRow(
                    l10n.vatLabel(draft.taxRatePercent),
                    totals.taxAmount.formatPlain(),
                  ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(l10n.total,
                        style: Theme.of(context).textTheme.titleMedium),
                    MonoText(
                      totals.total.format(),
                      size: 18,
                      weight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (!isHal) _DiscountRow(draft: draft),
        if (!isHal) const SizedBox(height: 8),
        _CustomerRow(draft: draft),
        const SizedBox(height: 24),
        GradientButton(
          label: l10n.payNow,
          onPressed: () =>
              ref.read(saleProvider.notifier).goToStep(SaleStep.payment),
        ),
      ],
    );
  }

  Widget _totalRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          MonoText(value),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- payment

  Widget _buildPayment(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    SaleDraft draft,
  ) {
    final totals = draft.totals;
    final tendered = Money(draft.tenderedMinor);
    final change = Pricing.changeDue(tendered, totals.total);
    final insufficient = draft.error == 'insufficient';
    final partiesMissing = draft.error == 'halmashauriPartiesRequired';
    final isHal = isHalmashauriBusiness(ref.watch(currentBusinessProvider));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l10n.paymentMethodTitle,
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        // Halmashauri only: Mpokea Fedha + Mlipaji, mandatory before the
        // sale completes. Both fields start blank every time; saved names
        // appear as type-ahead suggestions only while typing.
        if (isHal) ...[
          _PartyField(
            label: l10n.mpokeaFedha,
            hint: l10n.partyHint,
            role: PaymentPartyRole.receiver,
            initialValue: draft.receivedBy,
            errorText:
                partiesMissing && draft.receivedBy.trim().isEmpty
                    ? l10n.receivedByRequired
                    : null,
            onChanged: (v) =>
                ref.read(saleProvider.notifier).setReceivedBy(v),
          ),
          const SizedBox(height: 12),
          _PartyField(
            label: l10n.mlipaji,
            hint: l10n.partyHint,
            role: PaymentPartyRole.payer,
            initialValue: draft.paidBy,
            errorText: partiesMissing && draft.paidBy.trim().isEmpty
                ? l10n.payerRequired
                : null,
            onChanged: (v) => ref.read(saleProvider.notifier).setPaidBy(v),
          ),
          const SizedBox(height: 16),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ('cash', l10n.cash),
            ('mpesa', l10n.mpesa),
            ('tigopesa', l10n.tigopesa),
            ('card', l10n.card),
          ]
              .map(
                (m) => ChoiceChip(
                  label: Text(m.$2),
                  selected: draft.paymentMethod == m.$1,
                  onSelected: (_) => ref
                      .read(saleProvider.notifier)
                      .setPaymentMethod(m.$1),
                ),
              )
              .toList(),
        ),
        if (draft.paymentMethod != 'cash') ...[
          const SizedBox(height: 16),
          TextField(
            decoration: InputDecoration(
              labelText: l10n.paymentMethodTitle,
              hintText: draft.paymentMethod == 'mpesa'
                  ? 'QK7X…'
                  : 'Reference',
            ),
            onChanged: (v) =>
                ref.read(saleProvider.notifier).setPaymentReference(v),
          ),
        ],
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _totalRow(l10n.totalDue, totals.total.format()),
                const SizedBox(height: 12),
                TextField(
                  controller: _tendered,
                  decoration: InputDecoration(
                    labelText: l10n.amountReceived,
                    prefixText: 'TSH ',
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (v) {
                    final tsh = int.tryParse(v) ?? 0;
                    ref.read(saleProvider.notifier).setTendered(tsh * 100);
                  },
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      _tendered.text = totals.total.tsh.toString();
                      ref
                          .read(saleProvider.notifier)
                          .setTendered(totals.total.minor);
                    },
                    child: Text(l10n.exactAmount),
                  ),
                ),
                const Divider(),
                _totalRow(l10n.changeDue, change.format()),
              ],
            ),
          ),
        ),
        if (partiesMissing) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Theme.of(context).colorScheme.error.withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              l10n.partiesRequired,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
            ),
          ),
        ],
        if (insufficient) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Theme.of(context).colorScheme.error.withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.insufficientTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                ),
                const SizedBox(height: 4),
                Text(l10n.insufficientBody),
                const SizedBox(height: 8),
                Text(
                  '${l10n.shortBy}: ${draft.shortfall.format()}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.howToFix,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        GradientButton(
          label: l10n.completeSale,
          onPressed: () async {
            final sale =
                await ref.read(saleProvider.notifier).completeSale();
            if (sale != null && context.mounted) {
              context.go('/receipt-success?sale=${sale.id}&celebrate=1');
            }
          },
        ),
      ],
    );
  }
}

/// Product tile: photo or category icon, name, price, stock pill (products)
/// or Service chip (services), qty badge.
class _ProductTile extends StatelessWidget {
  final Product product;
  final List<Category> categories;
  final int inCart;
  final VoidCallback onTap;

  const _ProductTile({
    required this.product,
    required this.categories,
    required this.inCart,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final low = product.stock <= product.lowStockThreshold;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ProductVisual(
                    product: product,
                    categories: categories,
                    size: 44,
                    iconSize: 24,
                  ),
                  const Spacer(),
                  if (inCart > 0)
                    CircleAvatar(
                      radius: 12,
                      backgroundColor:
                          Theme.of(context).colorScheme.primary,
                      child: Text(
                        '$inCart',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                product.name,
                style: Theme.of(context).textTheme.titleSmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const Spacer(),
              MonoText(
                Money(product.priceMinor).formatPlain(),
                weight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 6),
              if (product.isService)
                Chip(
                  label: Text(
                    AppLocalizations.of(context)!.serviceLabel,
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                )
              else
                StockPill(stock: product.stock, low: low),
            ],
          ),
        ),
      ),
    );
  }
}

/// Discount row: current discount (from the business default) + edit dialog.
/// The 8-state spec's 10% is an example only — the default is 5%.
class _DiscountRow extends ConsumerWidget {
  final SaleDraft draft;

  const _DiscountRow({required this.draft});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final label = !draft.discountEnabled
        ? l10n.discountOff
        : draft.discountType == 'percent'
            ? l10n.discountPercentValue(draft.discountValue)
            : Money(draft.discountValue).format();
    return InkWell(
      onTap: () => _editDiscount(context, ref, l10n),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            const Icon(Icons.percent, size: 20),
            const SizedBox(width: 8),
            Text(l10n.discountTitle),
            const Spacer(),
            Text(
              label,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(width: 4),
            const Icon(Icons.edit, size: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _editDiscount(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    // The dialog owns its controllers (see dialog_forms.dart) — the old
    // version disposed its controller right after showDialog returned,
    // while the dialog subtree was still animating out, and crashed.
    final result = await showDialog<DiscountResult>(
      context: context,
      builder: (context) => DiscountDialog(
        enabled: draft.discountEnabled,
        type: draft.discountType,
        value: draft.discountValue,
      ),
    );
    if (result == null) return;
    ref.read(saleProvider.notifier).setDiscount(
          enabled: result.enabled,
          type: result.type,
          value: result.value,
        );
  }
}

/// Customer row: selected customer (walk-in by default) + picker sheet.
class _CustomerRow extends ConsumerWidget {
  final SaleDraft draft;

  const _CustomerRow({required this.draft});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final customers = ref.watch(customersProvider);
    final selected = customers.when(
      data: (list) => list
          .where((c) => c.id == draft.customerId)
          .firstOrNull,
      loading: () => null,
      error: (_, __) => null,
    );
    return InkWell(
      onTap: () => _pickCustomer(context, ref, l10n),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            const Icon(Icons.person_outline, size: 20),
            const SizedBox(width: 8),
            Text(l10n.customerTitle),
            const Spacer(),
            Text(
              selected?.name ?? l10n.walkIn,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(width: 4),
            const Icon(Icons.edit, size: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _pickCustomer(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final customers = await ref.read(customerRepositoryProvider).getCustomers();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      // isScrollControlled lifts the ~50%-of-screen height cap, so the
      // sheet can grow to fit its content; without it the customer list +
      // add-customer form (413px) overflowed the 365px cap by ~48px, and
      // far more once the keyboard opened (~109px reported on device).
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        // Keyboard-aware: the bottom padding follows the keyboard, so the
        // name/phone fields stay reachable while typing; the scroll view
        // lets the whole sheet scroll on small screens instead of
        // overflowing.
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.selectCustomer,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              ListTile(
                title: Text(l10n.walkIn),
                onTap: () {
                  ref.read(saleProvider.notifier).selectCustomer(null);
                  Navigator.of(context).pop();
                },
              ),
              ...customers.map(
                (c) => ListTile(
                  title: Text(c.name),
                  subtitle: c.phone == null ? null : Text(c.phone!),
                  onTap: () {
                    ref.read(saleProvider.notifier).selectCustomer(c.id);
                    Navigator.of(context).pop();
                  },
                ),
              ),
              const Divider(),
              // AddCustomerForm owns its controllers (see dialog_forms.dart):
              // the old inline controllers were recreated on every rebuild
              // and never disposed.
              AddCustomerForm(
                onSubmit: (result) async {
                  final id = await ref
                      .read(customerRepositoryProvider)
                      .insertCustomer(
                        CustomersCompanion.insert(
                          name: result.name,
                          phone: drift.Value(result.phone),
                        ),
                      );
                  ref.read(saleProvider.notifier).selectCustomer(id);
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mpokea Fedha / Mlipaji field (Halmashauri sales only).
///
/// Owns its [TextEditingController] so typing never loses focus across
/// rebuilds. Saved names for this [role] appear as type-ahead suggestions
/// only while the user types (an empty query suggests nothing, and the
/// field always starts blank — the previous transaction's names are never
/// auto-reused). Tapping a suggestion fills the field.
class _PartyField extends ConsumerStatefulWidget {
  final String label;
  final String hint;
  final String role;
  final String initialValue;
  final String? errorText;
  final ValueChanged<String> onChanged;

  const _PartyField({
    required this.label,
    required this.hint,
    required this.role,
    required this.initialValue,
    required this.errorText,
    required this.onChanged,
  });

  @override
  ConsumerState<_PartyField> createState() => _PartyFieldState();
}

class _PartyFieldState extends ConsumerState<_PartyField> {
  late final TextEditingController _controller;
  List<String> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onChanged(String value) async {
    widget.onChanged(value);
    if (value.trim().isEmpty) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = const []);
      return;
    }
    final found = await ref
        .read(paymentPartyRepositoryProvider)
        .suggest(role: widget.role, query: value);
    if (mounted) setState(() => _suggestions = found);
  }

  void _pick(String name) {
    _controller.text = name;
    _controller.selection =
        TextSelection.fromPosition(TextPosition(offset: name.length));
    setState(() => _suggestions = const []);
    widget.onChanged(name);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _controller,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
            errorText: widget.errorText,
          ),
          textCapitalization: TextCapitalization.words,
          onChanged: _onChanged,
        ),
        if (_suggestions.isNotEmpty)
          Card(
            margin: const EdgeInsets.only(top: 4),
            child: Column(
              children: _suggestions
                  .map(
                    (name) => ListTile(
                      dense: true,
                      title: Text(name),
                      onTap: () => _pick(name),
                    ),
                  )
                  .toList(),
            ),
          ),
      ],
    );
  }
}
