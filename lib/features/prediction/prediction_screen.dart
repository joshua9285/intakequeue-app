import 'package:material_ui/material_ui.dart';

import '../../core/widgets/placeholder_page.dart';

/// Possible disease trends (Fig. 19). Owner: Daniel Alexander M. Virtusio.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class PredictionScreen extends StatelessWidget {
  const PredictionScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Possible disease trends',
      figures: 'Fig. 19',
      owner: Owner.daniel,
      purpose: 'Weekly counts per barangay and diagnosis category, with a simple forecast for staff to review.',
      note: 'Simulated data · possible trend for staff review · not a diagnosis',
      checklist: [
        'Choose a simulated dataset, a barangay and a diagnosis category',
        'Chart: weekly counts with the forecast for the next weeks',
        'Method: moving-average baseline vs one simple model (e.g. linear regression); keep the one with the lower error (MAE) on the last settings.prediction_holdout_weeks weeks; show both errors',
        'Name the method honestly on screen; never call it AI diagnosis',
        'Counts, not rates; no outbreak declarations; no automatic patient prioritization',
        'Every chart carries the simulated-data label',
        'Staff review note: \'Reviewed by\' and date (optional)',
      ],
      database: [
        'weekly_case_counts(from, to)',
        'simulated_weekly_counts',
        'prediction_runs, prediction_run_barangays, prediction_points',
        'system_settings',
      ],
      links: [],
    ),
  );
}
