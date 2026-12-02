import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// My queue (Fig. 5). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class QueueStatusScreen extends StatelessWidget {
  const QueueStatusScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'My queue',
      figures: 'Fig. 5',
      owner: Owner.jane,
      purpose: 'The live queue card on the patient\'s phone during the visit. No names are called out loud.',
      checklist: [
        'Large queue number (Fmt.queueNumber), current station, patients ahead',
        'Status with its colour (QueueStatusColors): Waiting, Called, In service, Skipped, Completed',
        'Called: full-width alert \'Now serving, proceed to [station]\'',
        'Skipped: \'Number skipped, please see the station staff\'',
        'Completed: \'Visit completed\'',
        'Live updates through Supabase Realtime; show \'Reconnecting…\' when offline',
        'No check-in yet today: show the appointment and \'Present your reference number at the front desk\'',
      ],
      database: ['my_queue_status (view)', 'my_queue_estimates()', 'Realtime: queue_entries, visits'],
      links: [],
    ),
  );
}
