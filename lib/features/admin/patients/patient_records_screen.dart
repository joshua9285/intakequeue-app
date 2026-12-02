import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Patient records (Fig. 16). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class PatientRecordsScreen extends StatelessWidget {
  const PatientRecordsScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Patient records',
      figures: 'Fig. 16',
      owner: Owner.jane,
      purpose: 'Search patients and correct basic information. No clinical data here.',
      checklist: [
        'Search by name, birthdate, patient ID',
        'View basic information and visit history (dates, services, status)',
        'Correct basic information with a reason (audit-logged)',
      ],
      database: ['patients', 'visits', 'audit_logs'],
      links: [],
    ),
  );
}
