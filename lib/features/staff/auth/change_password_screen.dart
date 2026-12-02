import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Set your password (Fig. 7). Owner: Mark Joshua B. Cajayon.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class ChangePasswordScreen extends StatelessWidget {
  const ChangePasswordScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Set your password',
      figures: 'Fig. 7',
      owner: Owner.mark,
      purpose: 'Staff whose account was just created or reset by the admin must choose their own password first.',
      checklist: [
        'New password twice, at least 8 characters',
        'Save with Supabase updateUser',
        'auth.updateUser; a database trigger clears staff_profiles.must_change_password; then go to the staff home',
      ],
      database: ['auth.updateUser', 'staff_profiles.must_change_password (cleared by a trigger)'],
      links: [],
    ),
  );
}
