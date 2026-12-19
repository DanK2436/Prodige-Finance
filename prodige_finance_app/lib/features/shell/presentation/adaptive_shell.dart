import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';

class _NavItem {
  const _NavItem(this.label, this.icon, this.selectedIcon, this.branchIndex);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final int branchIndex;
}

const _desktopNav = [
  _NavItem('Tableau de bord', Icons.home_outlined, Icons.home_rounded, 0),
  _NavItem('Ventes', Icons.shopping_cart_outlined, Icons.shopping_cart_rounded, 1),
  _NavItem('Achats', Icons.receipt_long_outlined, Icons.receipt_long_rounded, 2),
  _NavItem('Dépenses', Icons.payments_outlined, Icons.payments_rounded, 3),
  _NavItem('Stocks', Icons.inventory_2_outlined, Icons.inventory_2_rounded, 4),
  _NavItem('Rapports', Icons.bar_chart_outlined, Icons.bar_chart_rounded, 5),
  _NavItem('Paramètres', Icons.settings_outlined, Icons.settings_rounded, 6),
];

const _mobileNav = [
  _NavItem('Accueil', Icons.home_outlined, Icons.home_rounded, 0),
  _NavItem('Ventes', Icons.shopping_cart_outlined, Icons.shopping_cart_rounded, 1),
  _NavItem('Stock', Icons.inventory_2_outlined, Icons.inventory_2_rounded, 4),
  _NavItem('Dépenses', Icons.payments_outlined, Icons.payments_rounded, 3),
  _NavItem('Plus', Icons.menu_rounded, Icons.menu_open_rounded, 6),
];

class AdaptiveShell extends ConsumerWidget {
  const AdaptiveShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  void _selectBranch(int branchIndex) {
    shell.goBranch(branchIndex, initialLocation: branchIndex == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(dataVersionProvider);
    final width = MediaQuery.sizeOf(context).width;
    final mobile = width < 600;
    final extended = width >= 1024;
    final themeMode = ref.watch(themeModeProvider);
    final currentTitle = _desktopNav.firstWhere(
      (n) => n.branchIndex == shell.currentIndex,
      orElse: () => _desktopNav.first,
    ).label;

    final appBar = AppBar(
      title: Text(currentTitle),
      shape: Border(bottom: BorderSide(color: context.borderColor)),
      actions: [
        // État exact : les données sont enregistrées sur l'appareil (il n'y a pas encore de
        // synchronisation cloud ; l'ancien libellé « Synchronisé » laissait croire le contraire).
        if (mobile)
          IconButton(
            tooltip: 'Données enregistrées sur cet appareil',
            icon: Icon(Icons.offline_pin_outlined, color: context.successColor),
            onPressed: () => showMessage(context, 'Vos données sont enregistrées sur cet appareil.'),
          )
        else
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Tooltip(
              message: 'Chaque opération est enregistrée immédiatement, même sans connexion.',
              child: Chip(
                visualDensity: VisualDensity.compact,
                avatar: Icon(Icons.offline_pin_outlined, size: 16, color: context.successColor),
                label: const Text('Enregistré sur l\'appareil'),
              ),
            ),
          ),
        IconButton(
          tooltip: themeMode == ThemeMode.dark ? 'Mode clair' : 'Mode sombre',
          icon: Icon(themeMode == ThemeMode.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
          onPressed: () {
            ref.read(themeModeProvider.notifier).state =
                themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
          },
        ),
        IconButton(
          tooltip: 'Verrouiller l\'application',
          icon: const Icon(Icons.lock_outline),
          onPressed: () => ref.read(sessionProvider).lock(),
        ),
        const SizedBox(width: 6),
      ],
    );

    final wrappedBody = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () => _selectBranch(1),
        const SingleActivator(LogicalKeyboardKey.keyE, control: true): () => _selectBranch(3),
      },
      child: Focus(autofocus: true, child: shell),
    );

    if (mobile) {
      final mobileIdx = _mobileNav.indexWhere((m) => m.branchIndex == shell.currentIndex);
      return Scaffold(
        appBar: appBar,
        body: wrappedBody,
        bottomNavigationBar: NavigationBar(
          selectedIndex: mobileIdx >= 0 ? mobileIdx : 4,
          onDestinationSelected: (i) => _selectBranch(_mobileNav[i].branchIndex),
          destinations: [
            for (final d in _mobileNav)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.label,
              ),
          ],
        ),
      );
    }

    const onSidebar = Colors.white;
    final onSidebarMuted = Colors.white.withValues(alpha: 0.78);

    return Scaffold(
      appBar: appBar,
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            minExtendedWidth: 224,
            backgroundColor: context.sidebarColor,
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _selectBranch,
            indicatorColor: AppColors.vivid,
            indicatorShape: const StadiumBorder(),
            selectedIconTheme: const IconThemeData(color: onSidebar),
            unselectedIconTheme: IconThemeData(color: onSidebarMuted),
            selectedLabelTextStyle: const TextStyle(color: onSidebar, fontWeight: FontWeight.w600),
            unselectedLabelTextStyle: TextStyle(color: onSidebarMuted),
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
              child: extended
                  ? const Row(mainAxisSize: MainAxisSize.min, children: [
                      LogoMark(size: 36),
                      SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('PRODIGE', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: onSidebar, letterSpacing: 0.8)),
                          Text('FINANCE', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.leaf, letterSpacing: 1.2)),
                        ],
                      ),
                    ])
                  : const LogoMark(size: 36),
            ),
            destinations: [
              for (final d in _desktopNav)
                NavigationRailDestination(
                  icon: Icon(d.icon),
                  selectedIcon: Icon(d.selectedIcon),
                  label: Text(d.label),
                ),
            ],
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: wrappedBody,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
