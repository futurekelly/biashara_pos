import 'package:drift/drift.dart' as drift;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/app_database.dart';
import '../../core/providers/providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/dialog_forms.dart';
import '../../l10n/app_localizations.dart';

/// Customers: list, add (name + optional phone), delete.
class CustomersScreen extends ConsumerWidget {
  const CustomersScreen({super.key});

  Future<void> _addCustomer(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    // AddCustomerForm owns its controllers (see dialog_forms.dart).
    final result = await showDialog<AddCustomerResult>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.addCustomer),
        content: AddCustomerForm(
          onSubmit: (result) => Navigator.of(context).pop(result),
        ),
      ),
    );
    if (result == null || !context.mounted) return;
    await ref.read(customerRepositoryProvider).insertCustomer(
          CustomersCompanion.insert(
            name: result.name,
            phone: drift.Value(result.phone),
          ),
        );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.customerSaved)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final customers = ref.watch(customersProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.customersTitle)),
      body: customers.when(
        data: (list) => list.isEmpty
            ? EmptyState(
                icon: Icons.people_outline,
                title: l10n.emptyCustomersTitle,
                hint: l10n.emptyCustomersHint,
              )
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final c = list[i];
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Text(
                          c.name.isEmpty ? '?' : c.name[0].toUpperCase(),
                        ),
                      ),
                      title: Text(c.name),
                      subtitle: c.phone == null ? null : Text(c.phone!),
                      trailing: c.isWalkIn
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                await ref
                                    .read(customerRepositoryProvider)
                                    .deleteCustomer(c.id);
                              },
                            ),
                    ),
                  );
                },
              ),
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(
          message: e.toString(),
          onRetry: () => ref.invalidate(customersProvider),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addCustomer(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l10n.addCustomerBtn),
      ),
    );
  }
}
