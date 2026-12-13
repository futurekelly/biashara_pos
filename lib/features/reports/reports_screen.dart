import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers/providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Reports: date chips (7 / 30 / 90 days), Sales / Profit / Transactions
/// cards, daily chart, top products, Export CSV.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final report = ref.watch(reportsProvider(_days));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.reportsTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l10n.reportsSubtitle,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              (7, l10n.range7),
              (30, l10n.range30),
              (90, l10n.range90),
            ]
                .map(
                  (r) => ChoiceChip(
                    label: Text(r.$2),
                    selected: _days == r.$1,
                    onSelected: (_) => setState(() => _days = r.$1),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
          report.when(
            data: (r) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.85,
                  children: [
                    _MiniStat(
                      label: l10n.salesLabel,
                      value: r.totalSales.formatPlain(),
                    ),
                    _MiniStat(
                      label: l10n.profitLabel,
                      value: r.totalProfit.formatPlain(),
                    ),
                    _MiniStat(
                      label: l10n.transactionsLabel,
                      value: '${r.transactions}',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.salesLabel,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 16),
                        _ReportBars(daily: r.daily),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.topProducts,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (r.topProducts.isEmpty)
                  Text(l10n.noData,
                      style: Theme.of(context).textTheme.bodySmall)
                else
                  Card(
                    child: Column(
                      children: r.topProducts
                          .map(
                            (t) => ListTile(
                              title: Text(t.name),
                              subtitle: Text(l10n.soldCount(t.qty)),
                              trailing: MonoText(
                                t.total.formatPlain(),
                                weight: FontWeight.w600,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () async {
                    final path = await ref
                        .read(backupServiceProvider)
                        .exportSalesCsv();
                    await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
                  },
                  icon: const Icon(Icons.download),
                  label: Text(l10n.exportAllSalesCsv),
                ),
              ],
            ),
            loading: () => const LoadingState(),
            error: (e, _) => ErrorState(
              message: e.toString(),
              onRetry: () => ref.invalidate(reportsProvider(_days)),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;

  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: Theme.of(context).textTheme.titleMedium,
                maxLines: 1,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _ReportBars extends StatelessWidget {
  final List<DailyTotal> daily;

  const _ReportBars({required this.daily});

  @override
  Widget build(BuildContext context) {
    // For 90 days, aggregate into weekly buckets so the chart stays readable.
    final buckets = <String, int>{};
    if (daily.length > 14) {
      for (var i = 0; i < daily.length; i++) {
        final key = 'W${i ~/ 7 + 1}';
        buckets[key] = (buckets[key] ?? 0) + daily[i].total.minor;
      }
    } else {
      for (final d in daily) {
        buckets['${d.date.day}'] = d.total.minor;
      }
    }
    final max = buckets.values.fold<int>(0, (m, v) => v > m ? v : m);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: buckets.entries.map((e) {
        final height = max == 0 ? 4.0 : (e.value / max) * 80 + 4;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Column(
              children: [
                Container(
                  height: height,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  e.key,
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
