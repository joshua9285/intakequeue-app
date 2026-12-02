import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Account and profile (Fig. 6). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Account and profile',
      figures: 'Fig. 6',
      owner: Owner.jane,
      purpose: 'The account holder edits their own basic information and account settings.',
      checklist: [
        'Show and edit basic information (same fields and checks as registration)',
        'Change password',
        'Links to Family members and Privacy requests',
        'Log out',
      ],
      database: ['patients (own row)', 'update_my_login(username, mobile_number)', 'auth.updateUser'],
      links: [PageLink('Family members', Routes.patientFamily), PageLink('Privacy requests', Routes.patientPrivacy)],
    ),
  );
}
