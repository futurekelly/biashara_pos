import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Dashboard / Home: greeting, today's stats, payment breakdown, weekly
/// chart, low-stock alert, recent transactions, quick actions.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  /// Greeting: the seller's name when set ("Habari za mchana, Kelvin"),
  /// otherwise a neutral greeting — never the business name as if it were
  /// a person. The business name stays in the app bar (receipt identity).
  String _greeting(AppLocalizations l10n, String? sellerName) {
    final hour = DateTime.now().hour;
    final base = hour < 12
        ? l10n.greetingMorning
        : hour < 17
            ? l10n.greetingAfternoon
            : l10n.greetingEvening;
    final name = sellerName?.trim();
    return name == null || name.isEmpty ? base : '$base, $name';
  }

  String _todayLabel() {
    final now = DateTime.now();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${now.day} ${months[now.month - 1]} ${now.year}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final business = ref.watch(currentBusinessProvider);
    final stats = ref.watch(dashboardStatsProvider);
    final lowStock = ref.watch(lowStockProductsProvider);
    final todaySales = ref.watch(salesStreamProvider('today'));
    final week = ref.watch(reportsProvider(7));
    // Money on the dashboard always carries the business currency code
    // ("TSH 12,500"), read from the business row — never hardcoded — so
    // it stays correct if the currency is later changed to KSh/USD.
    // formatPlain() is deliberately NOT changed: receipts and the sale
    // screen correctly show plain figures.
    final currency = business?.currency ?? 'TSH';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          business?.name.isNotEmpty == true ? business!.name : 'Biashara POS',
        ),
        actions: [
          if (business?.isSample == true)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Chip(
                label: Text(l10n.sampleDataNote),
                backgroundColor: AppColors.amber.withValues(alpha: 0.2),
                labelStyle: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.amber,
                ),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassHeroCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _greeting(l10n, business?.sellerName),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  '${l10n.dashboardSubtitle} · ${_todayLabel()}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                GradientButton(
                  label: l10n.newSale,
                  icon: Icons.add,
                  onPressed: () => context.go('/sale'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          stats.when(
            data: (s) => GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.6,
              children: [
                TintedStatCard(
                  icon: Icons.attach_money,
                  tint: AppColors.emerald,
                  label: l10n.todaySales,
                  value: s.salesToday.format(currency: currency),
                ),
                TintedStatCard(
                  icon: Icons.trending_up,
                  tint: AppColors.teal,
                  label: l10n.profitToday,
                  value: s.profitToday.format(currency: currency),
                ),
                TintedStatCard(
                  icon: Icons.receipt_long,
                  tint: AppColors.royal,
                  label: l10n.transactions,
                  value: '${s.transactionsToday}',
                ),
                lowStock.when(
                  data: (low) => TintedStatCard(
                    icon: Icons.warning_amber,
                    tint: low.isEmpty ? AppColors.emerald : AppColors.danger,
                    label: l10n.lowStock,
                    value: '${low.length}',
                  ),
                  loading: () => const TintedStatCard(
                    icon: Icons.warning_amber,
                    tint: AppColors.muted,
                    label: 'Low stock',
                    value: '…',
                  ),
                  error: (_, __) => const TintedStatCard(
                    icon: Icons.warning_amber,
                    tint: AppColors.danger,
                    label: 'Low stock',
                    value: '—',
                  ),
                ),
              ],
            ),
            loading: () => const LoadingState(),
            error: (e, _) => ErrorState(
              message: e.toString(),
              onRetry: () => ref.invalidate(dashboardStatsProvider),
            ),
          ),
          const SizedBox(height: 16),
          stats.when(
            data: (s) => Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.paymentBreakdown,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    ..._paymentRows(context, l10n, s.byPayment, currency),
                  ],
                ),
              ),
            ),
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 16),
          week.when(
            data: (r) => Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.salesThisWeek,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    _WeeklyBars(daily: r.daily),
                  ],
                ),
              ),
            ),
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          lowStock.when(
            data: (low) => low.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber,
                                  color: AppColors.danger,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  l10n.lowStock,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ...low.map(
                              (p) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(p.name),
                                trailing: StockPill(
                                  stock: p.stock,
                                  low: true,
                                ),
                                onTap: () => context.go('/products'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Expanded + ellipsis: the title can never overflow this Row,
              // even on the first frame before the bundled fonts load (the
              // fallback font renders ~1em per glyph, which made the
              // header ~429px wide on a 328px row — a transient 101px
              // right overflow on first paint, gone after settle).
              Expanded(
                child: Text(
                  l10n.recentTransactions,
                  style: Theme.of(context).textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: () => context.go('/receipts'),
                child: Text(l10n.seeAll),
              ),
            ],
          ),
          todaySales.when(
            data: (sales) => sales.isEmpty
                ? EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: l10n.noSalesToday,
                    hint: l10n.noSalesHint,
                  )
                : Card(
                    child: Column(
                      children: sales.take(5).map((s) {
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.12),
                            child: Icon(
                              Icons.receipt,
                              color: Theme.of(context).colorScheme.primary,
                              size: 20,
                            ),
                          ),
                          title: MonoText(s.receiptNo),
                          subtitle: Text(
                            _timeLabel(s.date),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          trailing: MonoText(
                            Money(s.totalMinor).formatPlain(),
                            weight: FontWeight.w600,
                          ),
                          onTap: () => context.push('/receipts/${s.id}'),
                        );
                      }).toList(),
                    ),
                  ),
            loading: () => const LoadingState(),
            error: (e, _) => ErrorState(
              message: e.toString(),
              onRetry: () => ref.invalidate(salesStreamProvider('today')),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.quickActions,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _QuickTile(
                icon: Icons.inventory_2_outlined,
                label: l10n.navProducts,
                onTap: () => context.go('/products'),
              ),
              _QuickTile(
                icon: Icons.people_outlined,
                label: l10n.customersTitle,
                onTap: () => context.push('/customers'),
              ),
              _QuickTile(
                icon: Icons.bookmark_border,
                label: l10n.templatesTitle,
                onTap: () => context.push('/templates'),
              ),
              _QuickTile(
                icon: Icons.bar_chart_outlined,
                label: l10n.navReports,
                onTap: () => context.go('/reports'),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  List<Widget> _paymentRows(
    BuildContext context,
    AppLocalizations l10n,
    Map<String, Money> byPayment,
    String currency,
  ) {
    String label(String method) => switch (method) {
          'cash' => l10n.cash,
          'mpesa' => l10n.mpesa,
          'tigopesa' => l10n.tigopesa,
          'card' => l10n.card,
          'credit' => l10n.credit,
          _ => method,
        };
    if (byPayment.isEmpty) {
      return [
        Text(l10n.noSalesToday, style: Theme.of(context).textTheme.bodySmall),
      ];
    }
    return byPayment.entries.map((e) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Flexible + ellipsis: the method label yields to the amount.
            // "TSH 3,139" is longer than the old plain figure, and the
            // Swahili label ("Pesa taslimu") plus the amount overflowed
            // a 360px phone before the fonts load (fallback font).
            Flexible(
              child: Text(
                label(e.key),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            MonoText(e.value.format(currency: currency),
                weight: FontWeight.w600),
          ],
        ),
      );
    }).toList();
  }

  String _timeLabel(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.hour)}:${two(d.minute)}';
  }
}

class _QuickTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .primary
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              icon,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Simple 7-day bar chart (no chart package needed for Day 2).
class _WeeklyBars extends StatelessWidget {
  final List<DailyTotal> daily;

  const _WeeklyBars({required this.daily});

  @override
  Widget build(BuildContext context) {
    final max = daily.fold<int>(0, (m, d) => d.total.minor > m ? d.total.minor : m);
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: daily.map((d) {
        final height = max == 0 ? 4.0 : (d.total.minor / max) * 80 + 4;
        final weekday = d.date.weekday; // 1 = Mon
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Column(
              children: [
                Container(
                  height: height,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  days[weekday - 1],
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
