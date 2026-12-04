import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/app_logo.dart';
import '../../core/widgets/confirm_log_out.dart';
import '../../core/widgets/display_settings.dart';
import '../role_guard.dart';
import '../routes.dart';
import '../session.dart';
import '../theme.dart';
import 'nav_item.dart';
import 'nav_tile.dart';

/// Every staff menu entry. Items the user's role cannot open are hidden (role_guard.canOpen).
/// Each label is also the title of its page, and Admin home links use the same label and icon.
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
  NavItem('Patient records', Icons.folder_shared_outlined, Routes.adminPatients, group: 'Records'),
  NavItem('Possible duplicates', Icons.content_copy_outlined, Routes.adminDuplicates, group: 'Records'),
  NavItem('Data privacy requests', Icons.privacy_tip_outlined, Routes.adminDataRequests, group: 'Records'),
  NavItem('Audit log', Icons.history, Routes.adminAuditLog, group: 'Records'),
  NavItem('Admin home', Icons.admin_panel_settings_outlined, Routes.admin, group: 'Admin'),
  NavItem('Staff accounts', Icons.badge_outlined, Routes.adminStaff, group: 'Admin'),
  NavItem('Services and routes', Icons.medical_services_outlined, Routes.adminServices, group: 'Admin'),
  NavItem('Stations', Icons.meeting_room_outlined, Routes.adminStations, group: 'Admin'),
  NavItem('Schedules and slots', Icons.calendar_month_outlined, Routes.adminSchedules, group: 'Admin'),
  NavItem('Lists', Icons.list_alt_outlined, Routes.adminLists, group: 'Admin'),
  NavItem('Settings', Icons.tune, Routes.adminSettings, group: 'Admin'),
  NavItem('Simulated datasets', Icons.science_outlined, Routes.adminSimulatedData, group: 'Admin'),
];

/// The menu entry of [route], for links elsewhere (Admin home) that must look the same as the menu.
NavItem staffNavItem(String route) => staffNavItems.firstWhere((i) => i.route == route);

const _areaIcons = {
  'Queue': Icons.groups_outlined,
  'Reports': Icons.bar_chart_outlined,
  'Records': Icons.folder_open_outlined,
  'Admin': Icons.settings_outlined,
};

/// Frame of the staff site, reports and admin. Two steps, so a list is never longer than a screen:
/// the work area (Queue, Reports, Records, Admin), then the pages of that area.
class StaffShell extends StatelessWidget {
  const StaffShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context).snapshot;
    final items = staffNavItems.where((i) => canOpen(i.route, session)).toList();
    final selected = selectedNavIndex(items, location);
    // A page with no menu entry (a visit's record) belongs to the queue.
    final area = selected < 0 ? 'Queue' : items[selected].group!;
    // Larger words make the menus wider, so they need a wider screen.
    final wide = MediaQuery.sizeOf(context).width >= navWidth(context, 1080);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        automaticallyImplyLeading: false,
        titleSpacing: wide ? 20 : 4,
        title: Row(
          children: [
            if (!wide) ...[
              Builder(
                builder: (context) => TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
                  onPressed: Scaffold.of(context).openDrawer,
                  icon: const Icon(Icons.menu),
                  label: const Text('Menu'),
                ),
              ),
              const SizedBox(width: 4),
            ],
            // Where you are: the work area and the page, like "Admin · Schedules and slots".
            Flexible(child: AppLogo(suffix: wide ? _whereAmI(items, selected, area) : null)),
          ],
        ),
        actions: [
          if (wide) ...[
            if (session.staff != null)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: _Who(session: session, end: true),
                  ),
                ),
              ),
            const DisplaySettingsButton(),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
              onPressed: () => confirmLogOut(context),
              icon: const Icon(Icons.logout),
              label: const Text('Log out'),
            ),
          ],
          const SizedBox(width: 12),
        ],
      ),
      drawer: wide ? null : _StaffDrawer(items: items, selected: selected, area: area, session: session),
      body: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AreaRail(items: items, area: area),
                SizedBox(
                  width: navWidth(context, 212),
                  child: _AreaPages(items: items, selected: selected, area: area),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            )
          : child,
    );
  }
}

/// Who is logged in, and as what.
class _Who extends StatelessWidget {
  const _Who({required this.session, this.end = false});

  final SessionSnapshot session;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Text.rich(
      TextSpan(
        text: session.staff!.fullName,
        style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
        children: [
          TextSpan(
            text: '\n${session.staff!.role?.label ?? 'No role yet'}',
            style: text.bodySmall?.copyWith(height: 1.2),
          ),
        ],
      ),
      textAlign: end ? TextAlign.end : TextAlign.start,
      maxLines: end ? 2 : null,
      overflow: end ? TextOverflow.ellipsis : null,
    );
  }
}

String _whereAmI(List<NavItem> items, int selected, String area) =>
    selected < 0 ? area : '$area · ${items[selected].label}';

List<String> _areasOf(List<NavItem> items) => {for (final i in items) i.group!}.toList();

/// The work areas, dark at the left edge, each with an icon and a word.
class _AreaRail extends StatelessWidget {
  const _AreaRail({required this.items, required this.area});

  final List<NavItem> items;
  final String area;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: dark ? Palette.headerDark : Palette.ink,
      child: SizedBox(
        width: navWidth(context, 96),
        child: ListView(
          primary: false,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
          children: [
            for (final a in _areasOf(items))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _AreaButton(
                  area: a,
                  selected: a == area,
                  onTap: () => context.go(items.firstWhere((i) => i.group == a).route),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AreaButton extends StatelessWidget {
  const _AreaButton({required this.area, required this.selected, required this.onTap});

  final String area;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Palette.night : Palette.mist;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? Palette.sky : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          hoverColor: Palette.sky.withValues(alpha: .16),
          focusColor: Palette.sky.withValues(alpha: .3),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(_areaIcons[area], color: color, size: 28),
                  const SizedBox(height: 4),
                  // Four words share the width of a phone menu, so a very large one shrinks to fit.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      area,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: color,
                        height: 1.2,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The pages of one work area.
class _AreaPages extends StatelessWidget {
  const _AreaPages({required this.items, required this.selected, required this.area, this.beforeGo});

  final List<NavItem> items;
  final int selected;
  final String area;

  /// Closes the drawer on a phone.
  final VoidCallback? beforeGo;

  @override
  Widget build(BuildContext context) {
    final pages = [
      for (final (i, item) in items.indexed)
        if (item.group == area)
          NavTile(
            item: item,
            selected: i == selected,
            onTap: () {
              beforeGo?.call();
              context.go(item.route);
            },
          ),
    ];
    const space = EdgeInsets.fromLTRB(10, 16, 10, 16);
    if (beforeGo != null) return Padding(padding: space, child: Column(children: pages));
    return ListView(primary: false, padding: space, children: pages);
  }
}

/// The same two steps on a phone. Choosing an area only changes the list under it.
class _StaffDrawer extends StatefulWidget {
  const _StaffDrawer({required this.items, required this.selected, required this.area, required this.session});

  final List<NavItem> items;
  final int selected;
  final String area;
  final SessionSnapshot session;

  @override
  State<_StaffDrawer> createState() => _StaffDrawerState();
}

class _StaffDrawerState extends State<_StaffDrawer> {
  late String _area = widget.area;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final areas = _areasOf(widget.items);
    final navigator = Navigator.of(context);
    return Drawer(
      width: 320,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          ColoredBox(
            color: dark ? Palette.headerDark : Palette.ink,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  for (final a in areas)
                    Expanded(
                      child: _AreaButton(area: a, selected: a == _area, onTap: () => setState(() => _area = a)),
                    ),
                ],
              ),
            ),
          ),
          _AreaPages(items: widget.items, selected: widget.selected, area: _area, beforeGo: navigator.pop),
          const Divider(indent: 20, endIndent: 20),
          if (widget.session.staff != null)
            Padding(padding: const EdgeInsets.fromLTRB(24, 8, 16, 8), child: _Who(session: widget.session)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              children: [
                NavTile(
                  item: const NavItem('Display settings', Icons.text_fields, ''),
                  onTap: () {
                    navigator.pop();
                    showDisplaySettings(navigator.context);
                  },
                ),
                NavTile(
                  item: const NavItem('Log out', Icons.logout, ''),
                  onTap: () {
                    navigator.pop();
                    confirmLogOut(navigator.context);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
