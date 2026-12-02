import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Station queue (Fig. 10, 11). Owner: Mark Joshua B. Cajayon.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class StationQueueScreen extends StatelessWidget {
  const StationQueueScreen({super.key, required this.stationId});

  final String stationId;

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    ScreenSpec(
      title: 'Station $stationId queue',
      figures: 'Fig. 10, 11',
      owner: Owner.mark,
      purpose: 'One station\'s live queue: call the next number, recall, skip, re-queue and transfer.',
      checklist: [
        'Now serving card with Recall (count vs system_settings (recall_limit)), Skip, Start service',
        'Waiting list in call order: priority lane first, then arrival at this station',
        'Skipped list with \'Put back in queue\'',
        'Call next (disabled while the station is paused)',
        'Transfer a number to the correct station (same queue number)',
        'Live through Realtime; two staff can never call the same patient',
        'Open the service screen when service starts',
      ],
      database: [
        'call_next_patient(station_id)',
        'recall_patient, skip_patient, requeue_patient(entry_id, ...)',
        'start_service(entry_id)',
        'transfer_patient(entry_id, to_station_id, reason)',
        'queue_entries, visits (Realtime)',
      ],
      links: [PageLink('Open a visit (example)', Routes.stationVisit(stationId, 'sample-visit'))],
    ),
  );
}
