import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Dashboard (Fig. 18). Owner: Daniel Alexander M. Virtusio.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Dashboard',
      figures: 'Fig. 18',
      owner: Owner.daniel,
      purpose: 'Patient volume and waiting time for the RHU, by day, service and station.',
      checklist: [
        'Date range filter (today, this week, this month, custom)',
        'Figures: patients today, average waiting time per station, average service time, completed vs left vs incomplete',
        'Chart: patients per day; table per station',
        'Excludes simulated data (dataset_id empty) unless a dataset is chosen',
        'CSV export of the counts',
      ],
      database: ['daily_visit_metrics(from, to)', 'v_queue_waiting_times, v_visit_total_times', 'report_exports'],
      links: [PageLink('Barangay map', Routes.reportsMap), PageLink('Possible trends', Routes.reportsPrediction)],
    ),
  );
}
