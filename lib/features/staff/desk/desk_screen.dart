import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Front desk (Fig. 8, 9, 13). Owner: Mark Joshua B. Cajayon.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class DeskScreen extends StatelessWidget {
  const DeskScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Front desk',
      figures: 'Fig. 8, 9, 13',
      owner: Owner.mark,
      purpose: 'Today\'s arrivals at the front desk: booked patients, walk-ins and desk bookings.',
      checklist: [
        'Today\'s appointments by time slot with status (Booked, Checked in, No-show)',
        'Search by reference number, name or patient ID',
        'Buttons: Check in, Walk-in, Book for a patient (desk booking, Fig. 13)',
        'Counters: checked in, waiting, completed today',
      ],
      database: ['appointments, visits (today)', 'appointments (insert, booking_channel front_desk)'],
      links: [
        PageLink('Check in', Routes.deskCheckIn),
        PageLink('Walk-in', Routes.deskWalkIn),
        PageLink('Close the day', Routes.deskCloseDay),
      ],
    ),
  );
}
