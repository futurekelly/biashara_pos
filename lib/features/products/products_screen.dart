import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/app_database.dart';
import '../../core/providers/providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Products: search, product cards with stock pills / service chips,
/// add / edit, categories management.
class ProductsScreen extends ConsumerWidget {
  const ProductsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final products = ref.watch(productsProvider);
    final categories = ref.watch(categoriesProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.productsTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.category_outlined),
            onPressed: () => context.push('/categories'),
            tooltip: l10n.categoriesTitle,
          ),
          IconButton(
            icon: const Icon(Icons.people_outline),
            onPressed: () => context.push('/customers'),
            tooltip: l10n.customersTitle,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: l10n.searchProductsHint,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (v) =>
                  ref.read(productsSearchProvider.notifier).state = v,
            ),
          ),
          Expanded(
            child: products.when(
              data: (list) => list.isEmpty
                  ? EmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: l10n.emptyProductsTitle,
                      hint: l10n.emptyProductsHint,
                      actionLabel: l10n.addFirstProduct,
                      onAction: () => context.push('/products/add'),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final p = list[i];
                        final categoryList = categories.maybeWhen(
                          data: (list) => list,
                          orElse: () => <Category>[],
                        );
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: ProductCard(
                            product: p,
                            categories: categoryList,
                            onTap: () =>
                                context.push('/products/${p.id}/edit'),
                          ),
                        );
                      },
                    ),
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
        label: Text(l10n.addProduct),
      ),
    );
  }
}
