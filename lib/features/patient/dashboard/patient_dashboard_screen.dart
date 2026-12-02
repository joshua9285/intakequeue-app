import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Patient home (Fig. 3, 4, 5). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class PatientDashboardScreen extends StatelessWidget {
  const PatientDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Patient home',
      figures: 'Fig. 3, 4, 5',
      owner: Owner.jane,
      purpose: 'Everything the account holder needs today: upcoming bookings for each family member and, on the visit day, the live queue card.',
      checklist: [
        'Greeting and a family-member switcher (account holder and dependents)',
        'Next appointment per member: service, date, time slot, reference number, status',
        '\'Please reschedule\' banner when the RHU closed a slot (status needs_reschedule)',
        'Today, after check-in: the queue card from My queue',
        'Before check-in on the visit day: \'Present your reference number at the front desk\'',
        'Buttons: Book, My appointments, Family, Privacy requests',
        'No SMS anywhere: everything shows on this page',
      ],
      database: ['appointments (own family, via RLS)', 'my_queue_status (view)', 'my_queue_estimates()'],
      links: [
        PageLink('Book an appointment', Routes.patientBook),
        PageLink('My appointments', Routes.patientAppointments),
        PageLink('Privacy requests', Routes.patientPrivacy),
      ],
    ),
  );
}
