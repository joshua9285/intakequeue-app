import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Exceptions (Fig. 13). Owner: Mark Joshua B. Cajayon.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class ExceptionsScreen extends StatelessWidget {
  const ExceptionsScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Exceptions',
      figures: 'Fig. 13',
      owner: Owner.mark,
      purpose: 'Situations outside the normal flow, each with a reason.',
      checklist: [
        'Emergency: serve now, register afterwards; visit marked Emergency (not in waiting time)',
        'Patient left: visit Left, open steps Not served',
        'Pause a station (reason; optionally move waiting numbers to another station) and resume it',
        'Desk booking for a patient without a phone',
      ],
      database: [
        'record_emergency(...)',
        'close_visit(visit_id, status, reason)',
        'start_disruption(...), update_disruption(...)',
        'station_pauses',
        'move_waiting_patients(from, to, reason)',
      ],
      links: [],
    ),
  );
}
