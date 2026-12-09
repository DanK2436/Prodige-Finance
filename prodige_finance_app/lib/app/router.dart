import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/auth/presentation/auth_pages.dart';
import '../features/customers/presentation/customers_page.dart';
import '../features/dashboard/presentation/dashboard_page.dart';
import '../features/expenses/presentation/expenses_page.dart';
import '../features/invoicing/presentation/invoices_page.dart';
import '../features/license/presentation/license_page.dart';
import '../features/purchases/presentation/purchases_page.dart';
import '../features/reports/presentation/reports_page.dart';
import '../features/settings/presentation/more_and_settings_pages.dart';
import '../features/shell/presentation/adaptive_shell.dart';
import '../features/stock/presentation/stock_page.dart';
import '../features/suppliers/presentation/suppliers_page.dart';
import '../features/treasury/presentation/treasury_page.dart';
import 'providers.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(sessionProvider);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: session,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final stage = session.state.stage;
      final inAuthFlow = const {
        '/splash',
        '/welcome',
        '/login',
        '/register',
        '/pin-setup',
        '/onboarding',
        '/pin-lock',
      }.contains(loc);

      switch (stage) {
        case AuthStage.splash:
          return loc == '/splash' ? null : '/splash';
        case AuthStage.unauthenticated:
          if (loc == '/login' || loc == '/register' || loc == '/welcome') return null;
          return '/welcome';
        case AuthStage.needsPinSetup:
          return loc == '/pin-setup' ? null : '/pin-setup';
        case AuthStage.needsOnboarding:
          return loc == '/onboarding' ? null : '/onboarding';
        case AuthStage.locked:
          return loc == '/pin-lock' ? null : '/pin-lock';
        case AuthStage.authenticated:
          if (inAuthFlow) return '/dashboard';
          return null;
      }
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashPage()),
      GoRoute(path: '/welcome', builder: (_, __) => const WelcomePage()),
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterPage()),
      GoRoute(path: '/pin-setup', builder: (_, __) => const PinSetupPage()),
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingPage()),
      GoRoute(path: '/pin-lock', builder: (_, __) => const PinLockPage()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AdaptiveShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/dashboard', builder: (_, __) => const DashboardPage()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/sales', builder: (_, __) => const InvoicesPage()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/purchases', builder: (_, __) => const PurchasesPage()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/expenses', builder: (_, __) => const ExpensesPage()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/stock', builder: (_, __) => const StockPage()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/reports', builder: (_, __) => const ReportsPage()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (_, __) => const MoreAndSettingsHubPage(),
                routes: [
                  GoRoute(path: 'customers', builder: (_, __) => const CustomersPage()),
                  GoRoute(path: 'suppliers', builder: (_, __) => const SuppliersPage()),
                  GoRoute(path: 'treasury', builder: (_, __) => const TreasuryPage()),
                  GoRoute(path: 'license', builder: (_, __) => const LicenseManagementPage()),
                  GoRoute(path: 'company', builder: (_, __) => const SettingsDetailsPage()),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(child: Text('Page introuvable : ${state.uri}')),
    ),
  );
});
