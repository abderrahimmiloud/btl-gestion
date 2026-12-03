import 'package:flutter/material.dart';

import '../theme.dart';
import 'dashboard_screen.dart';
import 'groups_screen.dart';
import 'more_screen.dart';
import 'payments_screen.dart';
import 'students_screen.dart';

/// Écran principal.
/// - Téléphone : barre de navigation en bas.
/// - Ordinateur / tablette (fenêtre large) : menu latéral à gauche.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _Dest {
  final IconData icon;
  final IconData selected;
  final String label;
  const _Dest(this.icon, this.selected, this.label);
}

const _dests = [
  _Dest(Icons.dashboard_outlined, Icons.dashboard, 'Accueil'),
  _Dest(Icons.people_outline, Icons.people, 'Élèves'),
  _Dest(Icons.groups_outlined, Icons.groups, 'Groupes'),
  _Dest(Icons.payments_outlined, Icons.payments, 'Paiements'),
  _Dest(Icons.menu, Icons.menu_open, 'Plus'),
];

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  void _goTo(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(onNavigate: _goTo),
      const StudentsScreen(),
      const GroupsScreen(),
      const PaymentsScreen(),
      const MoreScreen(),
    ];
    final width = MediaQuery.sizeOf(context).width;

    if (width >= 840) {
      final extended = width >= 1150;
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              backgroundColor: Colors.white,
              extended: extended,
              minExtendedWidth: 220,
              labelType: extended
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              selectedIndex: _index,
              onDestinationSelected: _goTo,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipOval(
                        child: Image.asset('assets/images/logo.png',
                            width: 44, height: 44)),
                    if (extended) ...[
                      const SizedBox(width: 12),
                      const Text('BTL Gestion',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: BtlColors.navy)),
                    ],
                  ],
                ),
              ),
              destinations: [
                for (final d in _dests)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selected),
                    label: Text(d.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1, thickness: 1),
            Expanded(child: pages[_index]),
          ],
        ),
      );
    }

    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _goTo,
        destinations: [
          for (final d in _dests)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selected),
              label: d.label,
            ),
        ],
      ),
    );
  }
}
