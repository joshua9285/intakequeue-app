import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/patient_portal_repository.dart';

/// Pick a day and an open time slot for one service. Used by Book and by Reschedule.
/// Closed days (weekends, holidays) and days outside the booking window cannot be chosen;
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
      helpText: 'Choose a day',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = picked;
      _slot = null;
    });
    widget.onChanged(picked, null);
    _load(picked);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final date = _date;
    final open = _slots?.where((s) => !s.isFull).length ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today),
            label: Text(date == null ? 'Choose a day' : _dayLabel(date)),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Weekends, holidays and days beyond ${widget.catalog.windowDays} days from today are greyed out.',
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        if (date == null)
          Text('Choose a day to see the time slots.', style: text.bodyLarge)
        else if (_error != null)
          Text(_error!, style: text.bodyLarge?.copyWith(color: scheme.error))
        else if (_slots == null)
          const Center(child: CircularProgressIndicator())
        else if (_slots!.isEmpty || open == 0)
          Text(
            _slots!.isEmpty
                ? 'No time slots on this day. Please choose another day.'
                : 'All time slots are full on this day. Please choose another day.',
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
                    s.isFull ? '${slotRange(s)} (full)' : '${slotRange(s)} (${s.slotsLeft} left)',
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
          Text(
            _slot?.estimatedTime == null
                ? 'Full slots cannot be chosen.'
                : 'Estimated turn: ${Fmt.clock(_slot!.estimatedTime!)}',
            style: text.bodyLarge,
          ),
        ],
      ],
    );
  }
}

/// "Friday, 5 Dec 2026"
String _dayLabel(DateTime d) {
  const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  return '${days[d.weekday - 1]}, ${Fmt.date(d)}';
}

/// "9:00 AM to 10:00 AM"
String slotRange(SlotOption s) => '${Fmt.clock(s.startsAt)} to ${Fmt.clock(s.endsAt)}';

/// "Today", "Tomorrow" or "Friday, 5 Dec 2026", for lists of bookings.
String dayLabel(DateTime d, {DateTime? today}) {
  final t = today ?? rhuToday();
  final diff = DateTime(d.year, d.month, d.day).difference(t).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  return _dayLabel(d);
}
