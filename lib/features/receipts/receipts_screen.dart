import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/utils/receipt_format.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Receipts: filter chips (All / Today / This week / Paid / Voided —
/// horizontally scrollable, stacked EN + SW labels) + receipt rows.
class ReceiptsScreen extends ConsumerStatefulWidget {
  const ReceiptsScreen({super.key});

  @override
  ConsumerState<ReceiptsScreen> createState() => _ReceiptsScreenState();
}

class _ReceiptsScreenState extends ConsumerState<ReceiptsScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final sales = ref.watch(salesStreamProvider(_filter));
    final filters = [
      ('all', l10n.filterAll),
      ('today', l10n.filterToday),
      ('week', l10n.filterWeek),
      ('paid', l10n.filterPaid),
      ('voided', l10n.filterVoided),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l10n.receiptsTitle)),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: filters
                  .map(
                    (f) => CategoryChip(
                      label: f.$2,
                      selected: _filter == f.$1,
                      onTap: () => setState(() => _filter = f.$1),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: sales.when(
              data: (list) => list.isEmpty
                  ? EmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: l10n.emptyReceiptsTitle,
                      hint: l10n.emptyReceiptsHint,
                      actionLabel: l10n.startSelling,
                      onAction: () => context.go('/sale'),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final s = list[i];
                        final voided = s.status == 'voided';
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.12),
                              child: Icon(
                                Icons.receipt,
                                color: Theme.of(context)
                                    .colorScheme
                                    .primary,
                                size: 20,
                              ),
                            ),
                            title: MonoText(s.receiptNo),
                            subtitle: Text(
                              formatReceiptDate(s.date),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                MonoText(
                                  Money(s.totalMinor).formatPlain(),
                                  weight: FontWeight.w600,
                                ),
                                const SizedBox(height: 2),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (voided
                                            ? AppColors.danger
                                            : AppColors.emerald)
                                        .withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    voided
                                        ? l10n.voidedStatus
                                        : l10n.paidStatus,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: voided
                                          ? AppColors.danger
                                          : AppColors.emerald,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            onTap: () => context.push('/receipts/${s.id}'),
                          ),
                        );
                      },
                    ),
              loading: () => const LoadingState(),
              error: (e, _) => ErrorState(
                message: e.toString(),
                onRetry: () => ref.invalidate(salesStreamProvider(_filter)),
              ),
            ),
          ),
        ],
      ),
    );
  }

}
