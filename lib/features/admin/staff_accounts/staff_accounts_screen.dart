import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Staff accounts (Fig. 16). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class StaffAccountsScreen extends StatelessWidget {
  const StaffAccountsScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Staff accounts',
      figures: 'Fig. 16',
      owner: Owner.jane,
      purpose: 'Review staff accounts: approve or reject, set the role and stations, deactivate.',
      checklist: [
        'List: name, username, role, station, diagnosis permission, active',
        'Approve or reject staff sign-ups: set the role, can_enter_diagnosis and stations (must_change_password after a reset)',
        'Edit role, default station, can_enter_diagnosis',
        'Deactivate / reactivate (cannot deactivate yourself or the last admin)',
        'Use made-up names during development',
      ],
      database: [
        'staff_profiles (approve, set role, can_enter_diagnosis)',
        'user_profiles (is_active)',
        'staff_station_assignments',
      ],
      links: [],
    ),
  );
}
