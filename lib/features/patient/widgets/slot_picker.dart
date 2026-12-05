import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../core/utils/formatting.dart';
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/patient_portal_repository.dart';
import '../../../core/widgets/paragraph.dart';

/// Pick a day and an open time slot for one service. Used by Book and by Reschedule.
/// The next open days are shown as large buttons, so most people never need a calendar; "Another day" opens the
/// calendar for later days. Closed days (weekends, holidays) and days outside the booking window cannot be chosen;
/// full slots are shown but cannot be chosen.
class SlotPicker extends StatefulWidget {
  const SlotPicker({
    super.key,
    required this.source,
    required this.catalog,
    required this.serviceId,
    required this.onChanged,
    this.date,
    this.slot,
  });

  final PatientPortalSource source;
  final BookingCatalog catalog;
  final String serviceId;
  final DateTime? date;
  final SlotOption? slot;

  /// Called with the chosen day and slot; the slot is null until one is picked.
  final void Function(DateTime? date, SlotOption? slot) onChanged;

  @override
  State<SlotPicker> createState() => _SlotPickerState();
}

class _SlotPickerState extends State<SlotPicker> {
  List<SlotOption>? _slots;
  String? _error;
  DateTime? _date;
  SlotOption? _slot;

  @override
  void initState() {
    super.initState();
    _date = widget.date;
    _slot = widget.slot;
    if (_date != null) _load(_date!);
  }

  Future<void> _load(DateTime date) async {
    setState(() {
      _slots = null;
      _error = null;
    });
    try {
      final slots = await widget.source.slots(widget.serviceId, date);
      if (mounted && _date == date) setState(() => _slots = slots);
    } on PortalException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The time slots could not be loaded. Please try again.');
    }
  }

  /// How many open days are offered as buttons before "Another day".
  static const quickDays = 6;

  /// The next open days, from today, within the booking window.
  List<DateTime> _nextOpenDays() {
    final today = rhuToday();
    final last = today.add(Duration(days: widget.catalog.windowDays));
    final days = <DateTime>[];
    for (var d = today; !d.isAfter(last) && days.length < quickDays; d = DateTime(d.year, d.month, d.day + 1)) {
      if (widget.catalog.isOpenDate(d, today)) days.add(d);
    }
    return days;
  }

  void _choose(DateTime day) {
    setState(() {
      _date = day;
      _slot = null;
    });
    widget.onChanged(day, null);
    _load(day);
  }

  Future<void> _pickDate() async {
    final today = rhuToday();
    final last = today.add(Duration(days: widget.catalog.windowDays));
    // The first open day, so the calendar never opens on a closed one.
    var first = today;
    while (first.isBefore(last) && !widget.catalog.isOpenDate(first, today)) {
      first = first.add(const Duration(days: 1));
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? first,
      firstDate: today,
      lastDate: last,
      selectableDayPredicate: (d) => widget.catalog.isOpenDate(d, today),
      helpText: context.tr('Choose a day'),
    );
    if (picked == null || !mounted) return;
    _choose(picked);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final date = _date;
    final open = _slots?.where((s) => !s.isFull).length ?? 0;
    final days = _nextOpenDays();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(context.tr('Choose a day'), style: text.titleMedium)),
        const SizedBox(height: 4),
        Paragraph(
          context.tr('Only days the RHU is open are shown.'),
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, d) in days.indexed)
              _DayButton(key: ValueKey('open-day-$i'), day: d, selected: _sameDay(d, date), onTap: () => _choose(d)),
            // A later day chosen in the calendar shows as a button too, so the choice stays in view.
            if (date != null && !days.any((d) => _sameDay(d, date)))
              _DayButton(day: date, selected: true, onTap: () {}),
          ],
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(context.tr('Another day')),
          ),
        ),
        const SizedBox(height: 16),
        if (date == null)
          Paragraph(context.tr('Choose a day to see the time slots.'), style: text.bodyLarge)
        else if (_error != null)
          Paragraph(context.tr(_error!), style: text.bodyLarge?.copyWith(color: scheme.error))
        else if (_slots == null)
          const Center(child: CircularProgressIndicator())
        else if (_slots!.isEmpty || open == 0)
          Paragraph(
            _slots!.isEmpty
                ? context.tr('No time slots on this day. Please choose another day.')
                : context.tr('All time slots are full on this day. Please choose another day.'),
            style: text.bodyLarge,
          )
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in _slots!)
                ChoiceChip(
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  label: Text(
                    context.tr(s.isFull ? '${slotRange(s)} (full)' : '${slotRange(s)} (${s.slotsLeft} left)'),
                    style: const TextStyle(fontSize: 16),
                  ),
                  selected: _slot?.slotId == s.slotId,
                  onSelected: s.isFull
                      ? null
                      : (_) {
                          setState(() => _slot = s);
                          widget.onChanged(date, s);
                        },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Paragraph(
            // A turn to the minute is only honest for today.
            _slot?.estimatedTime == null || date != rhuToday()
                ? context.tr('Full slots cannot be chosen.')
                : context.tr('Estimated turn: ${Fmt.clock(_slot!.estimatedTime!)}'),
            style: text.bodyLarge,
          ),
        ],
      ],
    );
  }
}

bool _sameDay(DateTime a, DateTime? b) => b != null && a.year == b.year && a.month == b.month && a.day == b.day;

/// One open day: the weekday (or Today, Tomorrow) large, the date under it.
class _DayButton extends StatelessWidget {
  const _DayButton({super.key, required this.day, required this.selected, required this.onTap});

  final DateTime day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final diff = day.difference(rhuToday()).inDays;
    const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final name = translate(switch (diff) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => weekdays[day.weekday - 1],
    });
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(148, 64)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
      alignment: Alignment.centerLeft,
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    );
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        Text(Fmt.date(day), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400)),
      ],
    );
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: selected
          ? FilledButton(onPressed: onTap, style: style, child: label)
          : OutlinedButton(onPressed: onTap, style: style, child: label),
    );
  }
}

/// "Friday, 5 Dec 2026"
String _dayLabel(DateTime d) {
  const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  return '${translate(days[d.weekday - 1])}, ${Fmt.date(d)}';
}

/// "9:00 AM to 10:00 AM"
String slotRange(SlotOption s) =>
    translate('{start} to {end}', values: {'start': Fmt.clock(s.startsAt), 'end': Fmt.clock(s.endsAt)});

/// "Today", "Tomorrow" or "Friday, 5 Dec 2026", for lists of bookings.
String dayLabel(DateTime d, {DateTime? today}) {
  final t = today ?? rhuToday();
  final diff = DateTime(d.year, d.month, d.day).difference(t).inDays;
  if (diff == 0) return translate('Today');
  if (diff == 1) return translate('Tomorrow');
  return _dayLabel(d);
}
