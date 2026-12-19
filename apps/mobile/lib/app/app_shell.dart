import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:obravision_mobile/core/widgets/obra_bottom_bar.dart';

const _items = [
  ObraNavItem(label: 'Inicio', icon: LucideIcons.house),
  ObraNavItem(label: 'Historial', icon: LucideIcons.clipboardList),
  ObraNavItem(label: 'Inspección', icon: LucideIcons.scan),
  ObraNavItem(label: 'Alertas', icon: LucideIcons.triangleAlert),
  ObraNavItem(label: 'Ajustes', icon: LucideIcons.settings),
];

const _inspectionIndex = 2;

class AppShell extends StatelessWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  void _select(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: navigationShell,
      bottomNavigationBar: ObraBottomBar(
        items: _items,
        currentIndex: navigationShell.currentIndex,
        onSelected: _select,
        prominentIndex: _inspectionIndex,
      ),
    );
  }
}
