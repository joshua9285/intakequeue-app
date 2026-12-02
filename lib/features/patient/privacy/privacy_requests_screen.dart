import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Privacy requests (Fig. 17). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class PrivacyRequestsScreen extends StatelessWidget {
  const PrivacyRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Privacy requests',
      figures: 'Fig. 17',
      owner: Owner.jane,
      purpose: 'Data Privacy Act rights: withdraw consent, delete data, correct data, or get a copy.',
      checklist: [
        'Explain each request type in plain words before submitting',
        'Choose the family member and the request type; optional note',
        'Confirmation step for \'Delete my data\' and \'Withdraw consent\'',
        'List of past requests with status: Pending, Done, Declined',
      ],
      database: ['data_privacy_requests (insert and read own)'],
      links: [],
    ),
  );
}
