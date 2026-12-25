import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/forgot_pin_screen.dart';
import '../../features/auth/pin_screen.dart';
import '../../features/auth/recovery_setup_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/halmashauri/fast_print_screen.dart';
import '../../features/halmashauri/halmashauri_home_screen.dart';
import '../../features/onboarding/create_pin_screen.dart';
import '../../features/onboarding/loading_screen.dart';
import '../../features/onboarding/register_screen.dart';
import '../../features/onboarding/welcome_screen.dart';
import '../../features/products/categories_screen.dart';
import '../../features/products/customers_screen.dart';
import '../../features/products/product_form_screen.dart';
import '../../features/products/products_screen.dart';
import '../../features/receipts/receipt_detail_screen.dart';
import '../../features/receipts/receipt_pdf_preview_screen.dart';
import '../../features/receipts/receipts_screen.dart';
import '../../features/reports/reports_screen.dart';
import '../../features/sale/barcode_scanner_screen.dart';
import '../../features/sale/receipt_success_screen.dart';
import '../../features/sale/sale_screen.dart';
import '../../features/settings/backup_screen.dart';
import '../../features/settings/printer_settings_screen.dart';
import '../../features/settings/receipt_style_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/templates/templates_screen.dart';
import '../data/halmashauri.dart';
import '../providers/providers.dart';
import '../widgets/app_shell.dart';

/// All routes from handoff §1. The PIN gate lives in [redirect]; it is
/// re-evaluated whenever [routerRefreshProvider] fires (auth change, setup
/// completion).
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ref.watch(routerRefreshProvider);
  return GoRouter(
    initialLocation: '/loading',
    refreshListenable: refresh,
    redirect: (context, state) {
      final business = ref.read(currentBusinessProvider);
      final authed = ref.read(authProvider);
      final loc = state.matchedLocation;

      const setupFlow = {
        '/loading',
        '/welcome',
        '/register',
        '/pin/create',
        '/pin/recovery-setup',
      };
      const publicWhenLocked = {
        '/loading',
        '/welcome',
        '/register',
        '/pin/create',
        '/pin/recovery-setup',
        '/pin',
        '/pin/forgot',
      };

      // No business row yet (first launch, still loading).
      if (business == null) {
        return loc == '/loading' ? null : '/loading';
      }
      // The loading screen is a transient splash: once the business row
      // is loaded, move on immediately (never sit on /loading).
      if (loc == '/loading') {
        if (!business.setupComplete) return '/welcome';
        if (business.pinEnabled && !authed) return '/pin';
        return '/home';
      }
      // Setup not finished: only the setup flow is reachable.
      if (!business.setupComplete) {
        return setupFlow.contains(loc) ? null : '/welcome';
      }
      // Setup done:
      if (loc == '/welcome' || loc == '/register') return '/home';
      // PIN creation is part of setup and stays open until a PIN exists.
      if (loc == '/pin/create') {
        return business.pinEnabled ? '/home' : null;
      }
      // Recovery setup stays open until a recovery code exists.
      if (loc == '/pin/recovery-setup') {
        return business.pinEnabled && business.recoveryCodeHash != null
            ? '/home'
            : null;
      }
      // PIN enabled and not yet unlocked: only the lock screens.
      if (business.pinEnabled && !authed) {
        return publicWhenLocked.contains(loc) ? null : '/pin';
      }
      if (business.pinEnabled && authed && loc == '/pin') return '/home';
      // Halmashauri Fast Mode: the sale tab and the old success screen do
      // not exist; /home is the bidhaa grid. This runs AFTER the PIN gate
      // above, so the lock screen still wins on every protected route.
      final hal = isHalmashauriBusiness(business);
      if (hal && loc == '/sale') return '/home';
      if (hal && loc == '/receipt-success') return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/loading', builder: (c, s) => const LoadingScreen()),
      GoRoute(path: '/welcome', builder: (c, s) => const WelcomeScreen()),
      GoRoute(path: '/register', builder: (c, s) => const RegisterScreen()),
      GoRoute(
        path: '/pin/create',
        builder: (c, s) => const CreatePinScreen(),
      ),
      GoRoute(path: '/pin', builder: (c, s) => const PinScreen()),
      GoRoute(
        path: '/pin/recovery-setup',
        builder: (c, s) => const RecoverySetupScreen(),
      ),
      GoRoute(path: '/pin/forgot', builder: (c, s) => const ForgotPinScreen()),
      GoRoute(
        path: '/receipt-success',
        builder: (c, s) {
          final id = int.tryParse(s.uri.queryParameters['sale'] ?? '');
          // Only a sale completed in this visit celebrates; opening an old
          // receipt (or a deep link without the flag) stays calm.
          final celebrate = s.uri.queryParameters['celebrate'] == '1';
          return ReceiptSuccessScreen(saleId: id, celebrate: celebrate);
        },
      ),
      // The dashboard is the hub (landing screen after setup) and lives
      // INSIDE the tab shell (Day 2 corrections §3): the bottom nav is
      // visible on the dashboard, so every section is one tap away.
      ShellRoute(
        builder: (c, s, child) =>
            AppShell(location: s.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (c, s) => isHalmashauriBusiness(
              ref.read(currentBusinessProvider),
            )
                ? const HalmashauriHomeScreen()
                : const DashboardScreen(),
          ),
          GoRoute(path: '/sale', builder: (c, s) => const SaleScreen()),
          GoRoute(
            path: '/products',
            builder: (c, s) => const ProductsScreen(),
          ),
          GoRoute(
            path: '/receipts',
            builder: (c, s) => const ReceiptsScreen(),
          ),
          GoRoute(path: '/reports', builder: (c, s) => const ReportsScreen()),
          GoRoute(
            path: '/settings',
            builder: (c, s) => const SettingsScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/products/add',
        builder: (c, s) => const ProductFormScreen(),
      ),
      GoRoute(
        path: '/products/:id/edit',
        builder: (c, s) => ProductFormScreen(
          productId: int.parse(s.pathParameters['id']!),
        ),
      ),
      // Halmashauri Fast Mode verify-and-print sheet. Full screen (outside
      // the shell) so the bottom nav is hidden. The PIN gate above still
      // protects it like any other protected route.
      GoRoute(
        path: '/fast-print/:productId',
        builder: (c, s) => FastPrintScreen(
          productId: int.parse(s.pathParameters['productId']!),
        ),
      ),
      GoRoute(
        path: '/customers',
        builder: (c, s) => const CustomersScreen(),
      ),
      GoRoute(
        path: '/categories',
        builder: (c, s) => const CategoriesScreen(),
      ),
      GoRoute(
        path: '/scan',
        builder: (c, s) => const BarcodeScannerScreen(),
      ),
      GoRoute(
        path: '/receipts/:id',
        builder: (c, s) => ReceiptDetailScreen(
          saleId: int.parse(s.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/receipts/:id/pdf',
        builder: (c, s) => ReceiptPdfPreviewScreen(
          saleId: int.parse(s.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/templates',
        builder: (c, s) => const TemplatesScreen(),
      ),
      GoRoute(
        path: '/settings/printer',
        builder: (c, s) => const PrinterSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/receipt-style',
        builder: (c, s) => const ReceiptStyleScreen(),
      ),
      GoRoute(
        path: '/receipts/:id/style',
        builder: (c, s) => ReceiptStyleScreen(
          saleId: int.parse(s.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/settings/backup',
        builder: (c, s) => const BackupScreen(),
      ),
    ],
  );
});
