import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Barangay health service map (Fig. 18). Owner: Daniel Alexander M. Virtusio.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class BarangayMapScreen extends StatelessWidget {
  const BarangayMapScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Barangay health service map',
      figures: 'Fig. 18',
      owner: Owner.daniel,
      purpose: 'Objective 2: where patients come from, by barangay and service availed. Descriptive only.',
      checklist: [
        'Map of the 23 Luisiana barangays from assets/luisiana_barangays.geojson; colour by patient count',
        'Filters: service, month or date range',
        'Outside Luisiana shown as a separate count beside the map',
        'Counts below system_settings (small_count_threshold) shown as \'<5\'',
        'Table view of the same numbers and CSV export',
        'No prediction on this map (prediction is its own panel)',
      ],
      database: [
        'barangay_service_counts(from, to)',
        'ref_barangay',
        'v_simulated_barangay_counts',
        'system_settings (small_count_threshold)',
      ],
      links: [PageLink('Dashboard', Routes.reports)],
    ),
  );
}
