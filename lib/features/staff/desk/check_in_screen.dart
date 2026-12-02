import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Check in (Fig. 8, 10). Owner: Mark Joshua B. Cajayon.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class CheckInScreen extends StatelessWidget {
  const CheckInScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Check in',
      figures: 'Fig. 8, 10',
      owner: Owner.mark,
      purpose: 'The patient presents a reference number; the desk confirms identity and gives today\'s queue number.',
      checklist: [
        'Enter or scan the reference number',
        'Show the booking: patient, service, slot; confirm identity (name and birthdate)',
        'Too early, wrong day or past the no-show cutoff: explain and offer walk-in',
        'Ask about priority (senior, PWD, pregnant) and confirm it (staff-confirmed only)',
        'Check in: show the queue number large to tell the patient; it is kept for the whole visit',
        'Already checked in today: show the existing number',
      ],
      database: [
        'check_in_appointment(appointment_id, priority_group)',
        'set_visit_priority(visit_id, priority_group)',
        'priority_groups',
      ],
      links: [],
    ),
  );
}
