import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/app_logo.dart';
import '../../core/widgets/confirm_log_out.dart';
import '../role_guard.dart';
import '../routes.dart';
import '../session.dart';
import '../theme_mode.dart';
import 'nav_item.dart';

/// Every staff menu entry. Items the user's role cannot open are hidden (role_guard.canOpen).
const staffNavItems = [
  NavItem('My station', Icons.how_to_reg_outlined, Routes.staff, group: 'Queue'),
  NavItem('Front desk', Icons.desk_outlined, Routes.desk, group: 'Queue'),
  NavItem('Check in', Icons.qr_code_2_outlined, Routes.deskCheckIn, group: 'Queue'),
  NavItem('Walk-in', Icons.directions_walk_outlined, Routes.deskWalkIn, group: 'Queue'),
  NavItem('Exceptions', Icons.report_problem_outlined, Routes.exceptions, group: 'Queue'),
  NavItem('Corrections', Icons.edit_note_outlined, Routes.corrections, group: 'Queue'),
  NavItem('Outage log', Icons.wifi_off_outlined, Routes.outage, group: 'Queue'),
  NavItem('Close the day', Icons.nightlight_outlined, Routes.deskCloseDay, group: 'Queue'),
  NavItem('Dashboard', Icons.insights_outlined, Routes.reports, group: 'Reports'),
  NavItem('Barangay map', Icons.map_outlined, Routes.reportsMap, group: 'Reports'),
  NavItem('Possible trends', Icons.trending_up, Routes.reportsPrediction, group: 'Reports'),
  NavItem('Admin home', Icons.admin_panel_settings_outlined, Routes.admin, group: 'Admin'),
  NavItem('Staff accounts', Icons.badge_outlined, Routes.adminStaff, group: 'Admin'),
  NavItem('Services and routes', Icons.medical_services_outlined, Routes.adminServices, group: 'Admin'),
  NavItem('Stations', Icons.meeting_room_outlined, Routes.adminStations, group: 'Admin'),
  NavItem('Schedules', Icons.calendar_month_outlined, Routes.adminSchedules, group: 'Admin'),
  NavItem('Lists', Icons.list_alt_outlined, Routes.adminLists, group: 'Admin'),
  NavItem('Settings', Icons.tune, Routes.adminSettings, group: 'Admin'),
  NavItem('Patient records', Icons.folder_shared_outlined, Routes.adminPatients, group: 'Admin'),
  NavItem('Duplicates', Icons.content_copy_outlined, Routes.adminDuplicates, group: 'Admin'),
  NavItem('Data requests', Icons.privacy_tip_outlined, Routes.adminDataRequests, group: 'Admin'),
  NavItem('Simulated data', Icons.science_outlined, Routes.adminSimulatedData, group: 'Admin'),
  NavItem('Audit log', Icons.history, Routes.adminAuditLog, group: 'Admin'),
];

/// Frame of the staff site, reports and admin: a menu on the left (a drawer on small screens).
class StaffShell extends StatelessWidget {
  const StaffShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context).snapshot;
    final items = staffNavItems.where((i) => canOpen(i.route, session)).toList();
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final menu = _StaffMenu(items: items, location: location, session: session, closeOnTap: !wide);

    return Scaffold(
      appBar: AppBar(
        title: const AppLogo(suffix: 'Admin / Staff'),
        actions: [
          // On a phone the name would not fit beside the buttons; the menu shows it there.
          if (session.staff != null && MediaQuery.sizeOf(context).width >= 700)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Center(child: Text('${session.staff!.fullName} · ${session.staff!.role?.label ?? 'No role yet'}')),
            ),
          const ThemeButton(),
          IconButton(tooltip: 'Log out', icon: const Icon(Icons.logout), onPressed: () => confirmLogOut(context)),
          const SizedBox(width: 8),
        ],
      ),
      drawer: wide ? null : Drawer(child: menu),
      body: wide
          ? Row(
              children: [
                SizedBox(width: 248, child: menu),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            )
          : child,
    );
  }
}

class _StaffMenu extends StatelessWidget {
  const _StaffMenu({required this.items, required this.location, required this.session, required this.closeOnTap});

  final List<NavItem> items;
  final String location;
  final SessionSnapshot session;
  final bool closeOnTap;

  @override
  Widget build(BuildContext context) {
    final selected = selectedNavIndex(items, location);
    final scheme = Theme.of(context).colorScheme;
    final children = <Widget>[
      // The top bar has no room for the name on a phone, so the menu says who is logged in.
      if (closeOnTap && session.staff != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 16, 0),
          child: Text(
            '${session.staff!.fullName} · ${session.staff!.role?.label ?? 'No role yet'}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
    ];
    String? group;
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.group != group) {
        group = item.group;
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 6),
            child: Text(
              group ?? '',
              style: TextStyle(color: scheme.outline, fontWeight: FontWeight.w700),
            ),
          ),
        );
      }
      children.add(
        ListTile(
          dense: true,
          leading: Icon(item.icon),
          title: Text(item.label),
          selected: i == selected,
          selectedTileColor: scheme.secondaryContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          onTap: () {
            if (closeOnTap) Navigator.of(context).pop();
            context.go(item.route);
          },
        ),
      );
    }
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: ListView(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), children: children),
    );
  }
}
