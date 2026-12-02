import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Lists (Fig. 16). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class ListsScreen extends StatelessWidget {
  const ListsScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Lists',
      figures: 'Fig. 16',
      owner: Owner.jane,
      purpose: 'Reference lists the RHU confirms: priority groups, diagnosis categories and barangays.',
      checklist: [
        'Priority groups (senior citizen, PWD, pregnant…)',
        'Diagnosis categories (code, name, active) used at Consultation and in prediction',
        'Barangays: names and map keys (23 + Outside Luisiana)',
      ],
      database: ['priority_groups', 'ref_morbidity_fhsis (diagnosis categories)', 'ref_barangay', 'visit_purposes'],
      links: [],
    ),
  );
}
