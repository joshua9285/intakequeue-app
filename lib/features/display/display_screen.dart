import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/widgets/placeholder_page.dart';

/// Now serving (Fig. 15). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class DisplayScreen extends StatelessWidget {
  const DisplayScreen({super.key, required this.stationCode});

  final String stationCode;

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    ScreenSpec(
      title: 'Now serving · $stationCode',
      figures: 'Fig. 15',
      owner: Owner.jane,
      purpose: 'Waiting-area TV for one station: the number now serving and the next numbers. Never patient names.',
      checklist: [
        'Dark high-contrast theme (AppTheme.display), numbers readable from across the room',
        'Now serving: the called number, large, with a short chime and a highlight when it changes',
        'Next: the next system_settings (display_next_count) waiting numbers; priority numbers marked P',
        'Live through Supabase Realtime; clock and \'Offline\' badge when the connection drops',
        'Reads only queue_board: queue number, priority yes/no, station, status, call time',
        'No login, no buttons except a hidden way back to the picker',
      ],
      database: ['queue_board (view)', 'Realtime: public_queue_board'],
      links: [PageLink('Choose another station', Routes.display)],
    ),
  );
}
