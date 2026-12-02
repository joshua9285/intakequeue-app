import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Possible duplicates (Fig. 16). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class DuplicatesScreen extends StatelessWidget {
  const DuplicatesScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Possible duplicates',
      figures: 'Fig. 16',
      owner: Owner.jane,
      purpose:
          'Records with the same name and birthdate, waiting for the admin\'s decision. Nothing merges automatically.',
      checklist: [
        'Side-by-side comparison of the two records',
        'Same person: link under one patient ID (history kept, audit-logged)',
        'Different people: clear the flag',
      ],
      database: ['patient_duplicate_flags (open, different_people, linked)', 'patients'],
      links: [],
    ),
  );
}
