import 'package:drift/drift.dart' as drift;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/app_database.dart';
import '../../core/providers/providers.dart';
import '../../core/widgets/category_icons.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Categories: the user-created list that groups products and services.
/// The list is never hardcoded — the starter rows come from the database
/// seed and the user can add, edit or delete any of them. Deleting a
/// category never deletes products; they keep their display name.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  String _kindLabel(String kind, AppLocalizations l10n) {
    return switch (kind) {
      'product' => l10n.kindProduct,
      'service' => l10n.kindService,
      _ => l10n.kindBoth,
    };
  }

  Future<void> _editCategory(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Category? existing,
  ) async {
    final result = await showDialog<_CategoryResult>(
      context: context,
      builder: (context) => _CategoryDialog(existing: existing),
    );
    if (result == null) return;
    final repo = ref.read(categoryRepositoryProvider);
    if (existing == null) {
      await repo.insertCategory(
        CategoriesCompanion.insert(
          name: result.name,
          iconKey: drift.Value(result.iconKey),
          kind: drift.Value(result.kind),
        ),
      );
    } else {
      await repo.updateCategory(
        existing.id,
        CategoriesCompanion(
          name: drift.Value(result.name),
          iconKey: drift.Value(result.iconKey),
          kind: drift.Value(result.kind),
        ),
      );
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.categorySaved)),
      );
    }
  }

  Future<void> _deleteCategory(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Category category,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(category.name),
        content: Text(l10n.deleteCategoryConfirm),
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
    if (confirm == true) {
      await ref.read(categoryRepositoryProvider).deleteCategory(category.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.categoryDeleted)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final categories = ref.watch(categoriesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.categoriesTitle)),
      body: categories.when(
        data: (list) => list.isEmpty
            ? EmptyState(
                icon: Icons.category_outlined,
                title: l10n.noCategories,
                hint: l10n.noCategoriesHint,
              )
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final c = list[i];
                  return Card(
                    child: ListTile(
                      leading: CategoryIconTile(iconKey: c.iconKey),
                      title: Text(c.name),
                      subtitle: Text(_kindLabel(c.kind, l10n)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () =>
                                _editCategory(context, ref, l10n, c),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () =>
                                _deleteCategory(context, ref, l10n, c),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(
          message: e.toString(),
          onRetry: () => ref.invalidate(categoriesProvider),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editCategory(context, ref, l10n, null),
        icon: const Icon(Icons.add),
        label: Text(l10n.addCategory),
      ),
    );
  }
}

class _CategoryResult {
  const _CategoryResult({
    required this.name,
    required this.iconKey,
    required this.kind,
  });

  final String name;
  final String iconKey;
  final String kind;
}

/// Add / edit a category. Owns its controller (see dialog_forms.dart).
class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({this.existing});

  final Category? existing;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final TextEditingController _name;
  late String _kind;
  late String _iconKey;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.existing?.name ?? '');
    _kind = widget.existing?.kind ?? 'both';
    _iconKey = widget.existing?.iconKey ?? 'tag';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty) return;
    Navigator.of(context).pop(_CategoryResult(
      name: _name.text.trim(),
      iconKey: _iconKey,
      kind: _kind,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(
        widget.existing == null ? l10n.addCategory : l10n.editCategory,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.categoryName),
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.categoryKind,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l10n.kindProduct),
                  selected: _kind == 'product',
                  onSelected: (_) => setState(() => _kind = 'product'),
                ),
                ChoiceChip(
                  label: Text(l10n.kindService),
                  selected: _kind == 'service',
                  onSelected: (_) => setState(() => _kind = 'service'),
                ),
                ChoiceChip(
                  label: Text(l10n.kindBoth),
                  selected: _kind == 'both',
                  onSelected: (_) => setState(() => _kind = 'both'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              l10n.categoryIcon,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: CategoryIcons.allKeys
                  .map(
                    (key) => InkWell(
                      onTap: () => setState(() => _iconKey = key),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: _iconKey == key
                              ? Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.15)
                              : Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                          border: _iconKey == key
                              ? Border.all(
                                  color:
                                      Theme.of(context).colorScheme.primary,
                                  width: 2,
                                )
                              : null,
                        ),
                        child: Icon(CategoryIcons.iconForKey(key)),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        ElevatedButton(
          onPressed: _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
