import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/app_logo.dart';
import '../../core/widgets/confirm_log_out.dart';
import '../routes.dart';
import '../theme_mode.dart';
import 'nav_item.dart';

const _items = [
  NavItem('Home', Icons.home_outlined, Routes.patient),
  NavItem('Book', Icons.event_available_outlined, Routes.patientBook),
  NavItem('My queue', Icons.confirmation_number_outlined, Routes.patientQueue),
  NavItem('Family', Icons.family_restroom_outlined, Routes.patientFamily),
  NavItem('Account', Icons.person_outline, Routes.patientProfile),
];

/// Frame of the patient site: phone-first bottom bar, side rail on wide screens.
class PatientShell extends StatelessWidget {
  const PatientShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final index = selectedNavIndex(_items, location);
    final wide = MediaQuery.sizeOf(context).width >= 840;
    void go(int i) => context.go(_items[i].route);

    return Scaffold(
      appBar: AppBar(
        title: const AppLogo(suffix: 'Patient'),
        actions: [
          const ThemeButton(),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: () => confirmLogOut(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: index < 0 ? null : index,
                  onDestinationSelected: go,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final item in _items)
                      NavigationRailDestination(icon: Icon(item.icon), label: Text(item.label)),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            )
          : child,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: index < 0 ? 0 : index,
              onDestinationSelected: go,
              destinations: [
                for (final item in _items) NavigationDestination(icon: Icon(item.icon), label: item.label),
              ],
            ),
    );
  }
}
