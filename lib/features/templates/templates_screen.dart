import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Recurring templates: saved templates in v1; auto-recurring (weekly /
/// monthly auto-draft) in v1.1. Shows the empty state, an example card and
/// how it works.
class TemplatesScreen extends ConsumerWidget {
  const TemplatesScreen({super.key});

  static String _recurrenceLabel(
    AppLocalizations l10n,
    String recurrence,
  ) =>
      switch (recurrence) {
        'daily' => l10n.recurrenceDaily,
        'weekly' => l10n.recurrenceWeekly,
        'monthly' => l10n.recurrenceMonthly,
        'none' => l10n.recurrenceNone,
        _ => recurrence,
      };

  Future<void> _deleteTemplate(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    int templateId,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteTemplate),
        content: Text(l10n.deleteTemplateConfirm),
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
    await ref.read(templateRepositoryProvider).deleteTemplate(templateId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final templates = ref.watch(templatesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.templatesTitle)),
      body: templates.when(
        data: (list) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (list.isEmpty)
              EmptyState(
                icon: Icons.bookmark_border,
                title: l10n.noSavedTemplates,
                hint: l10n.templatesEmptyHint,
              )
            else
              ...list.map(
                (t) => Card(
                  child: ListTile(
                    title: Text(t.name),
                    subtitle: Text(_recurrenceLabel(l10n, t.recurrence)),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () =>
                          _deleteTemplate(context, ref, l10n, t.id),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              l10n.howItWorks,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.12),
                  child: Icon(
                    Icons.bookmark,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                title: Text(l10n.exampleTemplate),
                subtitle: Text(l10n.everyMonday),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.templatesComingSoon,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(
          message: e.toString(),
          onRetry: () => ref.invalidate(templatesProvider),
        ),
      ),
    );
  }
}
