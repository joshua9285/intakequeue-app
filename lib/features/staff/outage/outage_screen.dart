import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Outage: paper log encoding (Fig. 21). Owner: Mark Joshua B. Cajayon.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class OutageScreen extends StatelessWidget {
  const OutageScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Outage: paper log encoding',
      figures: 'Fig. 21',
      owner: Owner.mark,
      purpose:
          'When the internet is down the RHU uses the printed paper log; afterwards the desk types the entries in.',
      checklist: [
        'Printable blank paper log (queue no., name, service, time in, station times)',
        'Banner telling staff to switch to paper after system_settings (outage_wait_minutes) offline',
        'Encode each paper entry: find or register the patient, service, paper queue number, times per station',
        'Saved visits are flagged \'Encoded after outage\' and excluded from live waiting-time figures if times are missing',
      ],
      database: [
        'system_outages',
        'encode_outage_visit(...)',
        'patients (insert, registration_channel outage_encoding)',
      ],
      links: [],
    ),
  );
}
