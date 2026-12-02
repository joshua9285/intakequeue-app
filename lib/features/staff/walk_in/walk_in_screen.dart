import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Walk-in (Fig. 9, 10). Owner: Mark Joshua B. Cajayon.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class WalkInScreen extends StatelessWidget {
  const WalkInScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Walk-in',
      figures: 'Fig. 9, 10',
      owner: Owner.mark,
      purpose: 'Register or find a patient without a booking and put them in the queue.',
      checklist: [
        'Search existing patients by name and birthdate first, to avoid duplicates',
        'New patient: read the consent notice to the patient, tick consent, then basic information only',
        'Guardian required for minors',
        'Choose the service; confirm priority if any',
        'Give the queue number; same as check-in from here',
      ],
      database: [
        'patients (insert, registration_channel front_desk)',
        'register_walk_in(patient_id, service_id, priority_group)',
        'set_visit_priority(visit_id, priority_group)',
        'services, ref_barangay',
      ],
      links: [],
    ),
  );
}
