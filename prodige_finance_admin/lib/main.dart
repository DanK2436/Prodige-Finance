import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'core/config/admin_config.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'data/admin_api_client.dart';
import 'features/auth/admin_auth_pages.dart';
import 'features/dashboard/admin_security_tabs.dart';
import 'features/dashboard/admin_tabs.dart';

void main() {
  runApp(const ProdigeAdminApp());
}

class ProdigeAdminApp extends StatefulWidget {
  const ProdigeAdminApp({super.key});

  @override
  State<ProdigeAdminApp> createState() => _ProdigeAdminAppState();
}

class _ProdigeAdminAppState extends State<ProdigeAdminApp> {
  final _api = AdminApiClient();
  Map<String, dynamic>? _admin;
  int _tabIndex = 0;

  Map<String, dynamic> _dashboard = {};
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _licenses = [];
  List<Map<String, dynamic>> _payments = [];
  List<Map<String, dynamic>> _plans = [];
  Map<String, dynamic> _treasury = {};
  Map<String, dynamic> _settings = {};

  /// Incrémenté à chaque actualisation pour recharger les onglets autonomes (essais, audit).
  int _refreshTick = 0;

  Future<void> _loadAdminData() async {
    if (mounted) setState(() => _refreshTick++);
    try {
      final results = await Future.wait([
        _api.getDashboard(),
        _api.getUsers(),
        _api.getLicenses(),
        _api.getPayments(),
        _api.getPlans(),
        _api.getTreasury(),
        _api.getSettings(),
      ]);
      if (!mounted) return;
      setState(() {
        _dashboard = results[0] as Map<String, dynamic>;
        _users = results[1] as List<Map<String, dynamic>>;
        _licenses = results[2] as List<Map<String, dynamic>>;
        _payments = results[3] as List<Map<String, dynamic>>;
        _plans = results[4] as List<Map<String, dynamic>>;
        _treasury = results[5] as Map<String, dynamic>;
        _settings = results[6] as Map<String, dynamic>;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AdminConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('fr', 'FR')],
      home: _admin == null
          ? AdminAuthScreen(
              api: _api,
              onAuthenticated: (admin) {
                setState(() {
                  _admin = admin;
                  // Si OTP non encore paramétré, afficher les paramètres OTP
                  _tabIndex = admin['otpEnabled'] == false
                      ? _AdminShell.settingsIndex
                      : 0;
                });
                _loadAdminData();
              },
            )
          : _AdminShell(
              tabIndex: _tabIndex,
              onSelectTab: (i) => setState(() => _tabIndex = i),
              onRefresh: _loadAdminData,
              onLogout: () => setState(() {
                _api.setToken(null);
                _admin = null;
              }),
              body: switch (_tabIndex) {
                0 => AdminDashboardTab(
                    data: _dashboard, onRefresh: _loadAdminData),
                1 => AdminUsersTab(
                    users: _users, api: _api, onRefresh: _loadAdminData),
                2 => AdminLicensesTab(
                    licenses: _licenses, api: _api, onRefresh: _loadAdminData),
                3 => AdminPaymentsTab(payments: _payments),
                4 => AdminTreasuryTab(
                    api: _api, treasury: _treasury, onRefresh: _loadAdminData),
                5 => AdminPlansTab(
                    plans: _plans, api: _api, onRefresh: _loadAdminData),
                6 => AdminTrialDevicesTab(
                    key: ValueKey('trials-$_refreshTick'), api: _api),
                7 => AdminAuditTab(
                    key: ValueKey('audit-$_refreshTick'), api: _api),
                _ => AdminSettingsTab(
                    api: _api, settings: _settings, onRefresh: _loadAdminData),
              },
            ),
    );
  }
}

class _AdminShell extends StatelessWidget {
  const _AdminShell({
    required this.tabIndex,
    required this.onSelectTab,
    required this.onRefresh,
    required this.onLogout,
    required this.body,
  });

  final int tabIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onRefresh;
  final VoidCallback onLogout;
  final Widget body;

  static const _items = [
    ('Tableau de bord', Icons.dashboard_outlined),
    ('Utilisateurs', Icons.people_outline),
    ('Licences', Icons.verified_user_outlined),
    ('Paiements', Icons.payments_outlined),
    ('Trésorerie & Retraits', Icons.account_balance_wallet_outlined),
    ('Tarifs produits', Icons.sell_outlined),
    ('Essais par appareil', Icons.devices_other_outlined),
    ('Journal d\'audit', Icons.history),
    ('Paramètres OTP', Icons.security_outlined),
  ];

  /// Index de l'onglet Paramètres OTP (toujours le dernier).
  static const settingsIndex = 8;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final mobile = width < 600;
    final extended = width >= 960;

    final appBar = AppBar(
      title: Text(_items[tabIndex].$1),
      actions: [
        IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
            onPressed: onRefresh),
        IconButton(
            tooltip: 'Déconnexion',
            icon: const Icon(Icons.logout),
            onPressed: onLogout),
      ],
    );

    if (mobile) {
      return Scaffold(
        appBar: appBar,
        drawer: Drawer(
          child: SafeArea(
            child: ListView(
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Prodige Finance Admin',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ),
                for (var i = 0; i < _items.length; i++)
                  ListTile(
                    selected: i == tabIndex,
                    leading: Icon(_items[i].$2),
                    title: Text(_items[i].$1),
                    onTap: () {
                      Navigator.pop(context);
                      onSelectTab(i);
                    },
                  ),
              ],
            ),
          ),
        ),
        body: body,
      );
    }

    return Scaffold(
      appBar: appBar,
      body: Row(
        children: [
          // Barre latérale défilante : 9 onglets ne tiennent pas sur un écran peu haut.
          LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: NavigationRail(
                    extended: extended,
                    backgroundColor: AppColors.night,
                    selectedIndex: tabIndex,
                    onDestinationSelected: onSelectTab,
                    indicatorColor: AppColors.vivid,
                    indicatorShape: const StadiumBorder(),
                    selectedIconTheme: const IconThemeData(color: Colors.white),
                    unselectedIconTheme: IconThemeData(
                        color: Colors.white.withValues(alpha: 0.75)),
                    selectedLabelTextStyle: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w600),
                    unselectedLabelTextStyle:
                        TextStyle(color: Colors.white.withValues(alpha: 0.75)),
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: SvgPicture.asset('assets/brand/logo_icon.svg',
                          width: 36, height: 36),
                    ),
                    destinations: [
                      for (final item in _items)
                        NavigationRailDestination(
                            icon: Icon(item.$2), label: Text(item.$1)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}
