import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/widgets/placeholder_page.dart';

/// Public queue display (Fig. 15). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class DisplayPickerScreen extends StatelessWidget {
  const DisplayPickerScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    ScreenSpec(
      title: 'Public queue display',
      figures: 'Fig. 15',
      owner: Owner.jane,
      purpose: 'Pick which station this TV shows. Opens full screen without any login.',
      checklist: [
        'List the stations from queue_board (or a fixed list of station codes)',
        'Remember the choice on this device (optional)',
        'Button \'Open full screen\'',
      ],
      database: ['stations', 'queue_board (view, readable without login)'],
      links: [
        PageLink('Vital Signs display', Routes.displayFor('VITALS')),
        PageLink('Consultation display', Routes.displayFor('CONSULT')),
      ],
    ),
  );
}
