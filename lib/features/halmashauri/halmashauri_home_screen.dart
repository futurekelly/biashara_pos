import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/app_database.dart';
import '../../core/providers/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Halmashauri Fast Mode home: the bidhaa list with a print button on each
/// row. Replaces both the dashboard and the Sale tab for Halmashauri.
///
/// No stock counts, no categories, no charts. Most-used items first
/// (non-voided sales), alphabetical fallback; search on top.
class HalmashauriHomeScreen extends ConsumerWidget {
  const HalmashauriHomeScreen({super.key});

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Product product,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteProduct),
        content: Text(l10n.deleteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    final ok =
        await ref.read(productRepositoryProvider).deleteProduct(product.id);
    if (!context.mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.fastDeleteBlocked)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final business = ref.watch(currentBusinessProvider);
    final products = ref.watch(halmashauriProductsProvider);
    final currency = business?.currency ?? 'TSH';
    final query = ref.watch(productsSearchProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          business?.name.isNotEmpty == true
              ? business!.name
              : l10n.fastItemsTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l10n.searchProductsHint,
              ),
              onChanged: (v) =>
                  ref.read(productsSearchProvider.notifier).state = v,
            ),
          ),
          Expanded(
            child: products.when(
              data: (list) {
                if (list.isEmpty && query.trim().isEmpty) {
                  return EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: l10n.emptyProductsTitle,
                    hint: l10n.emptyProductsHint,
                    actionLabel: l10n.fastRegisterItem,
                    onAction: () => context.push('/products/add'),
                  );
                }
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.search_off,
                    title: l10n.noResults,
                    hint: l10n.searchProductsHint,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final p = list[i];
                    return Card(
                      child: ListTile(
                        title: Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          Money(p.priceMinor).format(currency: currency),
                          style: AppTheme.mono.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton.filledTonal(
                              tooltip: l10n.fastPrintButton,
                              icon: const Icon(Icons.print),
                              onPressed: () =>
                                  context.push('/fast-print/${p.id}'),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) {
                                if (v == 'edit') {
                                  context.push('/products/${p.id}/edit');
                                } else {
                                  _delete(context, ref, l10n, p);
                                }
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text(l10n.edit),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text(l10n.delete),
                                ),
                              ],
                            ),
                          ],
                        ),
                        onTap: () => context.push('/fast-print/${p.id}'),
                      ),
                    );
                  },
                );
              },
              loading: () => const LoadingState(),
              error: (e, _) => ErrorState(
                message: e.toString(),
                onRetry: () => ref.invalidate(productsProvider),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/products/add'),
        icon: const Icon(Icons.add),
        label: Text(l10n.fastRegisterItem),
      ),
    );
  }
}
