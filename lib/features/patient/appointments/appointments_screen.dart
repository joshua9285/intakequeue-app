import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// My appointments (Fig. 4). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class AppointmentsScreen extends StatelessWidget {
  const AppointmentsScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'My appointments',
      figures: 'Fig. 4',
      owner: Owner.jane,
      purpose: 'See, cancel or reschedule bookings for the account holder and family members.',
      checklist: [
        'Upcoming and past lists, grouped by family member',
        'Status words: Booked, Checked in, Cancelled, No-show, Please reschedule',
        'Cancel with an optional reason and a confirmation step',
        'Reschedule: pick a new slot of the same service; the reference number stays the same',
        'Only \'Booked\' or \'Please reschedule\' bookings can be changed',
      ],
      database: ['appointments (own family; cancel = update status)', 'get_slot_availability(service_id, date)'],
      links: [PageLink('Book another', Routes.patientBook)],
    ),
  );
}
