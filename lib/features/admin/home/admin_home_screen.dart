import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Admin (Fig. 16, 17). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class AdminHomeScreen extends StatelessWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Admin',
      figures: 'Fig. 16, 17',
      owner: Owner.jane,
      purpose: 'Start page for the RHU admin: what needs attention and links to every setting.',
      checklist: [
        'Counts: pending duplicate reviews, pending data requests, slots needing reschedule',
        'Links to staff accounts, services and routes, stations, schedules, lists, settings, patients, data, audit log',
      ],
      database: ['patient_duplicate_flags, data_privacy_requests (open counts)', 'staff_profiles (pending approvals)'],
      links: [
        PageLink('Staff accounts', Routes.adminStaff),
        PageLink('Services and routes', Routes.adminServices),
        PageLink('Schedules', Routes.adminSchedules),
        PageLink('Settings', Routes.adminSettings),
      ],
    ),
  );
}
