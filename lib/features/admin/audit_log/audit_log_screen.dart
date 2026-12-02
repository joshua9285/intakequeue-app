import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Audit log (Fig. 14, 16, 17). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class AuditLogScreen extends StatelessWidget {
  const AuditLogScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Audit log',
      figures: 'Fig. 14, 16, 17',
      owner: Owner.jane,
      purpose: 'Who changed what, when and why. Read-only.',
      checklist: [
        'Filter by date, table, staff member, patient',
        'Show old and new values side by side and the reason',
        'Redacted entries (after a deletion request) show \'Redacted\'',
      ],
      database: ['audit_logs', 'audit_log_values'],
      links: [],
    ),
  );
}
