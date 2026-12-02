import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Book an appointment (Fig. 3). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class BookAppointmentScreen extends StatelessWidget {
  const BookAppointmentScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Book an appointment',
      figures: 'Fig. 3',
      owner: Owner.jane,
      purpose: 'Choose who the booking is for, the service, the day and an open time slot, then confirm.',
      checklist: [
        'Step 1: who (account holder or a family member)',
        'Step 2: service (only active services that allow online booking; show the description)',
        'Step 3: date within system_settings (booking_window_days); weekends and closed days greyed out',
        'Step 4: time slot with seats left (capacity minus booked); full slots disabled',
        'Confirm screen, then show the reference number large with \'Present this at the front desk\'',
        'Errors from the appointments insert: slot just filled, already booked that day, slot closed',
        'Works on a small phone screen first',
      ],
      database: [
        'services, visit_purposes',
        'get_slot_availability(service_id, date)',
        'appointments (insert)',
        'system_settings',
      ],
      links: [PageLink('My appointments', Routes.patientAppointments)],
    ),
  );
}
