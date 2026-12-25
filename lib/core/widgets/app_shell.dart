import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/providers.dart';
import '../../l10n/app_localizations.dart';

/// Bottom-navigation shell.
///
/// Standard businesses: six tabs — Home, Sell, Products, Receipts, Reports,
/// Settings. Halmashauri (Fast Mode): three tabs — Items (the bidhaa grid
/// on /home), Receipts, Settings. Reports stays reachable from Settings.
class AppShell extends ConsumerWidget {
  final Widget child;
  final String location;

  const AppShell({required this.child, required this.location, super.key});

  static const _standardTabs = [
    '/home',
    '/sale',
    '/products',
    '/receipts',
    '/reports',
    '/settings',
  ];

  static const _halmashauriTabs = [
    '/home',
    '/receipts',
    '/settings',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final hal = ref.watch(halmashauriModeProvider);
    final tabs = hal ? _halmashauriTabs : _standardTabs;
    var index = tabs.indexWhere((t) => location == t);
    if (index < 0) index = 0;
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => context.go(tabs[i]),
        destinations: hal
            ? [
                NavigationDestination(
                  icon: const Icon(Icons.inventory_2_outlined),
                  selectedIcon: const Icon(Icons.inventory_2),
                  label: l10n.navProducts,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.receipt_long_outlined),
                  selectedIcon: const Icon(Icons.receipt_long),
                  label: l10n.navReceipts,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.settings_outlined),
                  selectedIcon: const Icon(Icons.settings),
                  label: l10n.navSettings,
                ),
              ]
            : [
                NavigationDestination(
                  icon: const Icon(Icons.home_outlined),
                  selectedIcon: const Icon(Icons.home),
                  label: l10n.navHome,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.point_of_sale_outlined),
                  selectedIcon: const Icon(Icons.point_of_sale),
                  label: l10n.navSell,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.inventory_2_outlined),
                  selectedIcon: const Icon(Icons.inventory_2),
                  label: l10n.navProducts,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.receipt_long_outlined),
                  selectedIcon: const Icon(Icons.receipt_long),
                  label: l10n.navReceipts,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.bar_chart_outlined),
                  selectedIcon: const Icon(Icons.bar_chart),
                  label: l10n.navReports,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.settings_outlined),
                  selectedIcon: const Icon(Icons.settings),
                  label: l10n.navSettings,
                ),
              ],
      ),
    );
  }
}
