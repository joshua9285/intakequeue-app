import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Stations (Fig. 16). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class StationsScreen extends StatelessWidget {
  const StationsScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Stations',
      figures: 'Fig. 16',
      owner: Owner.jane,
      purpose: 'Where patients wait, in RHU order.',
      checklist: ['Edit station names and order (1 Vital Signs to 4 Pharmacy)', 'Activate / deactivate a station'],
      database: ['stations', 'station_pauses'],
      links: [],
    ),
  );
}
