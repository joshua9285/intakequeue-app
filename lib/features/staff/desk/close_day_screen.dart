import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Close the day (Fig. 15). Owner: Mark Joshua B. Cajayon.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class CloseDayScreen extends StatelessWidget {
  const CloseDayScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Close the day',
      figures: 'Fig. 15',
      owner: Owner.mark,
      purpose: 'End-of-day clean-up so reports are correct.',
      checklist: [
        'Preview: bookings never checked in, visits still open, steps still waiting',
        'Confirm: bookings become No-show, open steps Not served, visits Incomplete',
        'Show the counts after closing; cannot be undone without an audit-logged correction',
      ],
      database: ['mark_no_shows(date)', 'close_day(date)'],
      links: [],
    ),
  );
}
