import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Services and routes (Fig. 16). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class ServicesScreen extends StatelessWidget {
  const ServicesScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Services and routes',
      figures: 'Fig. 16',
      owner: Owner.jane,
      purpose: 'The RHU programs patients can avail and the stations each one passes through.',
      checklist: [
        'Add, edit, deactivate services (code, name, description, online booking on/off)',
        'Route editor: ordered stations per service (drag to reorder)',
        'Placeholders until RHU Luisiana confirms the list',
      ],
      database: ['services', 'service_stations'],
      links: [],
    ),
  );
}
