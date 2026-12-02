import 'package:material_ui/material_ui.dart';

import '../session.dart';
import '../theme.dart';
import 'ui.dart';

class _Brand extends StatelessWidget {
  const _Brand({this.color = AppColors.dark});
  final Color color;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false),
    icon: Icon(Icons.local_hospital, color: color),
    label: Text('IntakeQueue', style: TextStyle(color: color, fontWeight: FontWeight.bold)),
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.title, required this.children, this.maxWidth = 1000, this.subtitle});
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.headlineSmall)),
            if (subtitle != null) Text(subtitle!),
            const Gap(),
            ...children,
          ],
        ),
      ),
    ),
  );
}

/// Pages that need no login.
class PublicPage extends StatelessWidget {
  const PublicPage({super.key, required this.title, required this.children, this.subtitle, this.maxWidth = 1000});
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: 8,
      title: const _Brand(),
      actions: [
        TextButton(onPressed: () => go(context, '/display'), child: const Text('Live queue')),
        TextButton(onPressed: () => go(context, '/login'), child: const Text('Log in')),
        const Gap(8),
      ],
    ),
    body: _Body(title: title, subtitle: subtitle, maxWidth: maxWidth, children: children),
  );
}

typedef NavItem = ({String label, IconData icon, String route});

const patientMenu = <NavItem>[
  (label: 'Dashboard', icon: Icons.home, route: '/patient'),
  (label: 'Book an appointment', icon: Icons.add_circle_outline, route: '/patient/book'),
  (label: 'My appointments', icon: Icons.event, route: '/patient/appointments'),
  (label: 'My queue', icon: Icons.format_list_numbered, route: '/patient/queue'),
  (label: 'Past visits', icon: Icons.history, route: '/patient/visits'),
  (label: 'My profile', icon: Icons.person, route: '/patient/profile'),
  (label: 'Family members', icon: Icons.group, route: '/patient/family'),
  (label: 'Login settings', icon: Icons.lock, route: '/patient/account'),
  (label: 'Privacy and consent', icon: Icons.privacy_tip, route: '/patient/privacy'),
];

const _frontDesk = <NavItem>[
  (label: 'Dashboard', icon: Icons.home, route: '/staff'),
  (label: 'Check-in', icon: Icons.how_to_reg, route: '/staff/checkin'),
  (label: 'Walk-in', icon: Icons.directions_walk, route: '/staff/walkin'),
  (label: 'Book for a patient', icon: Icons.event_available, route: '/staff/book'),
  (label: 'Appointments', icon: Icons.event, route: '/staff/appointments'),
  (label: 'Today\'s visits', icon: Icons.format_list_numbered, route: '/staff/visits'),
  (label: 'Patients', icon: Icons.people, route: '/staff/patients'),
  (label: 'Emergency', icon: Icons.emergency, route: '/staff/emergency'),
  (label: 'Disruptions', icon: Icons.warning_amber, route: '/staff/disruptions'),
  (label: 'Outage encoding', icon: Icons.edit_note, route: '/staff/outage'),
  (label: 'Close the day', icon: Icons.nightlight, route: '/staff/close-day'),
];
const _health = <NavItem>[
  (label: 'Dashboard', icon: Icons.home, route: '/staff'),
  (label: 'My station', icon: Icons.medical_services, route: '/staff/station'),
  (label: 'Corrections', icon: Icons.edit, route: '/staff/corrections'),
  (label: 'Emergency', icon: Icons.emergency, route: '/staff/emergency'),
  (label: 'Disruptions', icon: Icons.warning_amber, route: '/staff/disruptions'),
];
const _reports = <NavItem>[
  (label: 'Reports', icon: Icons.bar_chart, route: '/staff/reports'),
  (label: 'Barangay map', icon: Icons.map, route: '/staff/map'),
  (label: 'Possible trend', icon: Icons.show_chart, route: '/staff/prediction'),
  (label: 'Public display', icon: Icons.tv, route: '/display'),
];
const _admin = <NavItem>[
  (label: 'Staff accounts', icon: Icons.badge, route: '/admin/staff'),
  (label: 'Services', icon: Icons.medical_information, route: '/admin/services'),
  (label: 'Stations and routes', icon: Icons.route, route: '/admin/stations'),
  (label: 'Schedules and slots', icon: Icons.schedule, route: '/admin/schedules'),
  (label: 'Hours and holidays', icon: Icons.calendar_month, route: '/admin/calendar'),
  (label: 'Purposes of visit', icon: Icons.list_alt, route: '/admin/purposes'),
  (label: 'Rules and priority', icon: Icons.rule, route: '/admin/rules'),
  (label: 'Reference lists', icon: Icons.checklist, route: '/admin/lists'),
  (label: 'Consent notices', icon: Icons.description, route: '/admin/notices'),
  (label: 'Duplicate review', icon: Icons.compare, route: '/admin/duplicates'),
  (label: 'Privacy requests', icon: Icons.privacy_tip, route: '/admin/privacy'),
  (label: 'Simulated data', icon: Icons.science, route: '/admin/simulated'),
  (label: 'Audit log', icon: Icons.receipt_long, route: '/admin/audit'),
];

Map<String, List<NavItem>> staffMenu(StaffRole role) => switch (role) {
  StaffRole.frontDesk => {'Front desk': _frontDesk, 'Reports': _reports},
  StaffRole.healthStaff => {'Station': _health, 'Reports': _reports},
  // The admin has no access to stations or clinical records.
  StaffRole.admin => {'Front desk': _frontDesk, 'Reports': _reports, 'Administration': _admin},
};

/// Left menu on wide screens, drawer on phones.
class _MenuPage extends StatelessWidget {
  const _MenuPage({
    required this.route,
    required this.groups,
    required this.body,
    required this.logoutRoute,
    this.header,
  });
  final String route, logoutRoute;
  final Map<String, List<NavItem>> groups;
  final Widget body;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final menu = Material(
      color: AppColors.dark,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(8),
          children: [
            const Align(alignment: Alignment.centerLeft, child: _Brand(color: Colors.white)),
            ?header,
            for (final g in groups.entries) ...[
              if (groups.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(g.key, style: const TextStyle(color: AppColors.light)),
                ),
              for (final i in g.value)
                ListTile(
                  dense: true,
                  leading: Icon(i.icon, color: i.route == route ? AppColors.dark : Colors.white),
                  title: Text(i.label),
                  textColor: Colors.white,
                  selected: i.route == route,
                  selectedColor: AppColors.dark,
                  selectedTileColor: AppColors.light,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  onTap: () {
                    if (!wide) Navigator.pop(context);
                    if (i.route != route) go(context, i.route);
                  },
                ),
            ],
            const Divider(color: AppColors.primary),
            ListTile(
              dense: true,
              leading: const Icon(Icons.logout, color: Colors.white),
              title: const Text('Log out'),
              textColor: Colors.white,
              onTap: () => Navigator.of(context).pushNamedAndRemoveUntil(logoutRoute, (_) => false),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: wide ? null : AppBar(titleSpacing: 0, title: const _Brand()),
      drawer: wide ? null : Drawer(child: menu),
      body: wide
          ? Row(
              children: [
                SizedBox(width: 240, child: menu),
                Expanded(child: Align(alignment: Alignment.topCenter, child: body)),
              ],
            )
          : body,
    );
  }
}

class PatientPage extends StatelessWidget {
  const PatientPage({super.key, required this.route, required this.title, required this.children, this.subtitle});
  final String route, title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => _MenuPage(
    route: route,
    groups: const {'Patient': patientMenu},
    logoutRoute: '/',
    body: _Body(title: title, subtitle: subtitle, children: children),
  );
}

class StaffPage extends StatelessWidget {
  const StaffPage({super.key, required this.route, required this.title, required this.children, this.subtitle});
  final String route, title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: previewRole,
    builder: (context, role, _) => _MenuPage(
      route: route,
      groups: staffMenu(role),
      logoutRoute: '/',
      header: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: DropdownButton<StaffRole>(
          value: role,
          isExpanded: true,
          dropdownColor: AppColors.dark,
          style: const TextStyle(color: Colors.white),
          iconEnabledColor: Colors.white,
          items: [for (final r in StaffRole.values) DropdownMenuItem(value: r, child: Text('Preview: ${r.label}'))],
          onChanged: (r) {
            previewRole.value = r!;
            go(context, '/staff', replace: true);
          },
        ),
      ),
      body: _Body(title: title, subtitle: subtitle, maxWidth: 1200, children: children),
    ),
  );
}
