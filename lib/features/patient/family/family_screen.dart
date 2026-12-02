import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Family members (Fig. 6). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class FamilyScreen extends StatelessWidget {
  const FamilyScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Family members',
      figures: 'Fig. 6',
      owner: Owner.jane,
      purpose: 'The account holder registers and manages dependents who share the same phone, each with their own patient ID.',
      checklist: [
        'List of members: name, relationship, age, patient ID',
        'Add member: consent notice for the member first (the account holder consents for them), then basic information and relationship',
        'Guardian defaults to the account holder for minors',
        'Edit a member\'s basic information (name and birthdate changes may need front-desk verification)',
        'Possible duplicate is flagged for the admin, not merged',
      ],
      database: ['patients (insert and update family members under own login)', 'patient_consents'],
      links: [],
    ),
  );
}
