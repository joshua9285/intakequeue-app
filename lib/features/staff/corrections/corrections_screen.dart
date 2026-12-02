import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Corrections (Fig. 14). Owner: Mark Joshua B. Cajayon.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class CorrectionsScreen extends StatelessWidget {
  const CorrectionsScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Corrections',
      figures: 'Fig. 14',
      owner: Owner.mark,
      purpose: 'Fix queue mistakes. Every correction needs a reason and is written to the audit log.',
      checklist: [
        'Find today\'s visit by queue number',
        'Restore a wrongly skipped number to Waiting at its original position',
        'Reopen a wrongly completed station step',
        'Show the audit entry after saving (who, when, old and new values, reason)',
      ],
      database: [
        'reopen_step(entry_id, reason)',
        'requeue_patient(entry_id, original_position, reason)',
        'close_visit(visit_id, status, reason)',
        'audit_logs',
      ],
      links: [],
    ),
  );
}
