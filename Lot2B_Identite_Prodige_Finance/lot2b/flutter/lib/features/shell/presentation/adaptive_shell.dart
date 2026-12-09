import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';

class _Dest {
  const _Dest(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const _destinations = [
  _Dest('Accueil', Icons.home_outlined, Icons.home),
  _Dest('Ventes', Icons.shopping_cart_outlined, Icons.shopping_cart),
  _Dest('Stock', Icons.inventory_2_outlined, Icons.inventory_2),
  _Dest('Dépenses', Icons.payments_outlined, Icons.payments),
  _Dest('Plus', Icons.menu, Icons.menu_open),
];

/// Mobile : barre inférieure claire.
/// Tablette / desktop : sidebar vert nuit (comme la maquette), élément actif en pilule verte.
class AdaptiveShell extends ConsumerWidget {
  const AdaptiveShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  void _select(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final mobile = width < 600;
    final extended = width >= 1024;
    final title = _destinations[shell.currentIndex].label;

    final appBar = AppBar(
      title: Text(title),
      shape: Border(bottom: BorderSide(color: context.borderColor)),
      actions: [
        const _SyncChip(),
        IconButton(
          tooltip: 'Verrouiller',
          icon: const Icon(Icons.lock_outline),
          onPressed: () => ref.read(sessionProvider).lock(),
        ),
        const SizedBox(width: 4),
      ],
    );

    if (mobile) {
      return Scaffold(
        appBar: appBar,
        body: shell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: _select,
          destinations: [
            for (final d in _destinations)
              NavigationDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: d.label),
          ],
        ),
      );
    }

    const onSidebar = Colors.white;
    final onSidebarMuted = Colors.white.withValues(alpha: 0.75);

    return Scaffold(
      appBar: appBar,
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            backgroundColor: context.sidebarColor,
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _select,
            indicatorColor: AppColors.vivid,
            indicatorShape: const StadiumBorder(),
            selectedIconTheme: const IconThemeData(color: onSidebar),
            unselectedIconTheme: IconThemeData(color: onSidebarMuted),
            selectedLabelTextStyle: const TextStyle(color: onSidebar, fontWeight: FontWeight.w600),
            unselectedLabelTextStyle: TextStyle(color: onSidebarMuted),
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: extended
                  ? const Row(mainAxisSize: MainAxisSize.min, children: [
                      LogoMark(size: 36),
                      SizedBox(width: 10),
                      Text(AppConfig.appName,
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: onSidebar)),
                    ])
                  : const LogoMark(size: 36),
            ),
            destinations: [
              for (final d in _destinations)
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
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1280), child: shell),
            ),
          ),
        ],
      ),
    );
  }
}

/// Indicateur d'état (la synchronisation réelle arrive au Lot 6).
class _SyncChip extends StatelessWidget {
  const _SyncChip();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Chip(
        visualDensity: VisualDensity.compact,
        avatar: Icon(Icons.cloud_off_outlined, size: 16, color: context.mutedText),
        label: const Text('Local'),
      ),
    );
  }
}
