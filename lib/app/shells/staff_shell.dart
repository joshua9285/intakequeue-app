import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/app_logo.dart';
import '../../core/widgets/confirm_log_out.dart';
import '../../core/widgets/display_settings.dart';
import '../../data/models/staff_role.dart';
import '../../data/repositories/admin_repository.dart';
import '../role_guard.dart';
import '../routes.dart';
import '../session.dart';
import '../theme.dart';
import 'nav_item.dart';
import 'nav_tile.dart';
import 'waiting_counts.dart';

/// Every staff menu entry. Items the user's role cannot open are hidden (role_guard.canOpen).
/// Each label is also the title of its page, and Admin home links use the same label and icon.
/// Check in and Walk-in are not listed: they are the main buttons on Front desk, and their pages light up
/// Front desk in the menu (the longest matching route), so the Queue list stays short.
const staffNavItems = [
  NavItem('Station queues', Icons.how_to_reg_outlined, Routes.staff, group: 'Queue'),
  NavItem('Front desk', Icons.desk_outlined, Routes.desk, group: 'Queue'),
  NavItem('Exceptions', Icons.report_problem_outlined, Routes.exceptions, group: 'Queue'),
  NavItem('Corrections', Icons.edit_note_outlined, Routes.corrections, group: 'Queue'),
  NavItem('Outage log', Icons.wifi_off_outlined, Routes.outage, group: 'Queue'),
  NavItem('Close the day', Icons.nightlight_outlined, Routes.deskCloseDay, group: 'Queue'),
  NavItem('Dashboard', Icons.insights_outlined, Routes.reports, group: 'Reports'),
  NavItem('Barangay map', Icons.map_outlined, Routes.reportsMap, group: 'Reports'),
  NavItem('Possible trends', Icons.trending_up, Routes.reportsPrediction, group: 'Reports'),
  NavItem('Leading diagnoses', Icons.format_list_numbered, Routes.reportsDiagnoses, group: 'Reports'),
  NavItem('Privacy summary', Icons.shield_outlined, Routes.reportsPrivacy, group: 'Reports'),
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
/// For an admin, the pages with work waiting (staff to approve, privacy requests, possible duplicates) show
/// how many beside their name, and so does their work area, so the work is seen from any page.
class StaffShell extends StatefulWidget {
  const StaffShell({super.key, required this.location, required this.child, this.admin});

  final String location;
  final Widget child;

  /// Where the waiting counts are read. Without it the menu shows no counts.
  final AdminSource? admin;

  @override
  State<StaffShell> createState() => _StaffShellState();
}

class _StaffShellState extends State<StaffShell> {
  /// Only for an admin; null for other roles.
  WaitingCounts? _counts;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wanted = widget.admin != null && SessionScope.of(context).snapshot.role == StaffRole.admin;
    if (wanted && _counts == null) {
      _counts = WaitingCounts(widget.admin!)..refresh();
    } else if (!wanted && _counts != null) {
      _counts!.dispose();
      _counts = null;
    }
  }

  @override
  void didUpdateWidget(StaffShell old) {
    super.didUpdateWidget(old);
    // Each page change reads the counts again, so they are never older than the page.
    if (old.location != widget.location) _counts?.refresh();
  }

  @override
  void dispose() {
    _counts?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final counts = _counts;
    final frame = _frame(context);
    return counts == null ? frame : WaitingCountsScope(counts: counts, child: frame);
  }

  Widget _frame(BuildContext context) {
    final location = widget.location, child = widget.child;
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

/// The style of an area's word under its icon.
TextStyle? _areaStyle(BuildContext context, {required bool selected, required Color color}) =>
    Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: color, height: 1.2, fontWeight: selected ? FontWeight.w700 : FontWeight.w400);

/// How wide the widest area word is at the chosen text size, in bold. The area buttons are made at least this
/// wide, so a larger text size makes the words larger instead of shrinking them back to fit.
double _widestArea(BuildContext context, List<String> areas) {
  var widest = 0.0;
  for (final a in areas) {
    final painter = TextPainter(
      text: TextSpan(
        text: a,
        style: _areaStyle(context, selected: true, color: Palette.mist),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    if (painter.width > widest) widest = painter.width;
    painter.dispose();
  }
  return widest;
}

/// How much work waits in one area: the sum of its pages' counts.
int _waitingIn(WaitingCounts? counts, List<NavItem> items, String area) =>
    counts == null ? 0 : items.where((i) => i.group == area).fold(0, (sum, i) => sum + counts.of(i.route));

/// A small count beside a menu word: filled, like the open page, so it reads as a number, not as an alarm.
class _CountPill extends StatelessWidget {
  const _CountPill(this.count, {required this.background, required this.foreground});

  final int count;
  final Color background, foreground;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$count waiting',
    excludeSemantics: true,
    child: Container(
      constraints: const BoxConstraints(minWidth: 24),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(12)),
      child: Text(
        '$count',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(color: foreground, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

/// The work areas, dark at the left edge, each with an icon and a word.
class _AreaRail extends StatelessWidget {
  const _AreaRail({required this.items, required this.area});

  final List<NavItem> items;
  final String area;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final areas = _areasOf(items);
    final counts = WaitingCountsScope.of(context);
    // 8 on each side of the rail and 8 inside each button.
    final width = (_widestArea(context, areas) + 32).clamp(navWidth(context, 96), double.infinity);
    return ColoredBox(
      color: dark ? Palette.headerDark : Palette.ink,
      child: SizedBox(
        width: width,
        child: ListView(
          primary: false,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
          children: [
            for (final a in areas)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _AreaButton(
                  area: a,
                  selected: a == area,
                  waiting: _waitingIn(counts, items, a),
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
  const _AreaButton({required this.area, required this.selected, required this.onTap, this.waiting = 0});

  final String area;
  final bool selected;
  final VoidCallback onTap;

  /// Work waiting on the pages of this area, shown on its icon.
  final int waiting;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Palette.night : Palette.mist;
    final icon = Icon(_areaIcons[area], color: color, size: 28);
    // Read as "Records, 3 waiting": the word first, then the count, though the count is drawn above it.
    return Semantics(
      button: true,
      selected: selected,
      label: waiting == 0 ? area : '$area, $waiting waiting',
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
              child: ExcludeSemantics(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (waiting == 0)
                      icon
                    else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          icon,
                          const SizedBox(width: 4),
                          _CountPill(
                            waiting,
                            background: selected ? Palette.ink : Palette.mist,
                            foreground: selected ? Palette.mist : Palette.ink,
                          ),
                        ],
                      ),
                    const SizedBox(height: 4),
                    // The rail and the phone menu are made wide enough for the widest word, so it never shrinks.
                    Text(
                      area,
                      textAlign: TextAlign.center,
                      style: _areaStyle(context, selected: selected, color: color),
                    ),
                  ],
                ),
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
    final counts = WaitingCountsScope.of(context);
    final pages = [
      for (final (i, item) in items.indexed)
        if (item.group == area)
          NavTile(
            item: item,
            selected: i == selected,
            count: counts?.of(item.route) ?? 0,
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
    final counts = WaitingCountsScope.of(context);
    // Four areas share one row of the 320-wide menu (12 padding each side). When the chosen text size makes a
    // word wider than a quarter, the areas go two to a row instead of shrinking the words.
    final perRow = _widestArea(context, areas) + 16 <= (320 - 24) / areas.length ? areas.length : 2;
    Widget button(String a) => _AreaButton(
      area: a,
      selected: a == _area,
      waiting: _waitingIn(counts, widget.items, a),
      onTap: () => setState(() => _area = a),
    );
    return Drawer(
      width: 320,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          ColoredBox(
            color: dark ? Palette.headerDark : Palette.ink,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  for (var i = 0; i < areas.length; i += perRow)
                    Row(
                      children: [
                        for (var j = i; j < i + perRow; j++)
                          Expanded(child: j < areas.length ? button(areas[j]) : const SizedBox.shrink()),
                      ],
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
