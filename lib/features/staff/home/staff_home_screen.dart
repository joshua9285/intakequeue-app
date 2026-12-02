import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Choose your station (Fig. 7). Owner: Mark Joshua B. Cajayon.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class StaffHomeScreen extends StatelessWidget {
  const StaffHomeScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    ScreenSpec(
      title: 'Choose your station',
      figures: 'Fig. 7',
      owner: Owner.mark,
      purpose: 'After login, health workers pick the station they are working at today. Front desk and admin start elsewhere.',
      checklist: [
        'Station cards from the stations table in RHU order: 1 Vital Signs, 2 PhilHealth / Assessment / Consent, 3 Consultation, 4 Pharmacy',
        'Offer only the stations assigned in staff_station_assignments',
        'Show waiting count per station and whether it is paused',
        'Open the station queue',
      ],
      database: ['stations', 'staff_station_assignments', 'queue_entries (waiting counts)'],
      links: [
        PageLink('Vital signs queue', Routes.station('VITALS')),
        PageLink('Consultation queue', Routes.station('CONSULT')),
      ],
    ),
  );
}
