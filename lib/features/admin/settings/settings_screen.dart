import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Settings (Fig. 16). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Settings',
      figures: 'Fig. 16',
      owner: Owner.jane,
      purpose: 'Rules that are placeholders until the RHU confirms them, editable without changing code.',
      checklist: [
        'booking_window_days, no_show_cutoff_minutes, recall_limit, requeue_position',
        'require_diagnosis_at_consult, small_count_threshold, display_next_count, outage_wait_minutes',
        'prediction_holdout_weeks, prediction_moving_average_weeks, consent_version',
        'Each change is audit-logged',
      ],
      database: ['system_settings'],
      links: [],
    ),
  );
}
