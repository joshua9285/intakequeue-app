import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Data privacy requests (Fig. 17). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class DataRequestsScreen extends StatelessWidget {
  const DataRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Data privacy requests',
      figures: 'Fig. 17',
      owner: Owner.jane,
      purpose: 'Handle patients\' Data Privacy Act requests.',
      checklist: [
        'Pending list with patient, type, date',
        'Withdraw consent: deactivate the patient (no new data collected)',
        'Delete: anonymize the patient and blank their audit-log values; anonymous counts stay',
        'Correct: open the patient record; Copy: export their data',
        'Decline with a note',
      ],
      database: ['data_privacy_requests', 'complete_privacy_request(request_id, notes)'],
      links: [],
    ),
  );
}
