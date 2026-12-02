import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Simulated datasets (Fig. 17, 22). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class SimulatedDataScreen extends StatelessWidget {
  const SimulatedDataScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Simulated datasets',
      figures: 'Fig. 17, 22',
      owner: Owner.jane,
      purpose:
          'Generate and manage the simulated datasets used by the prediction panel. Kept apart from pilot records.',
      note: 'Simulated data · possible trend for staff review · not a diagnosis',
      checklist: [
        'List datasets: name, weeks, seed, created',
        'Generate a new dataset (name, weeks, seed)',
        'Every dataset is labelled as simulated everywhere it appears',
      ],
      database: ['simulated_datasets, simulation_parameters', 'simulated_visits, simulated_weekly_counts'],
      links: [],
    ),
  );
}
