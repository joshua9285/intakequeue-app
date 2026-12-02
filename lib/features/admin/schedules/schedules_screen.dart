import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/placeholder_page.dart';

/// Schedules and slots (Fig. 16). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class SchedulesScreen extends StatelessWidget {
  const SchedulesScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Schedules and slots',
      figures: 'Fig. 16',
      owner: Owner.jane,
      purpose: 'Bookable time slots per service and their capacity.',
      checklist: [
        'Calendar of slots per service with booked / capacity',
        'Generate slots for a date range (weekdays, start times, length, capacity)',
        'Close a slot (holiday, no doctor): its bookings become \'Please reschedule\' (no SMS)',
      ],
      database: ['service_schedules, schedule_slots', 'slot_overrides', 'calendar_exceptions', 'rhu_hours'],
      links: [],
    ),
  );
}
