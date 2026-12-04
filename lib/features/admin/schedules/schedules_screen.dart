import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_cells.dart';
import '../widgets/record_editor.dart';
import 'booking_impact.dart';

const _weekdays = [
  ('1', 'Monday'),
  ('2', 'Tuesday'),
  ('3', 'Wednesday'),
  ('4', 'Thursday'),
  ('5', 'Friday'),
  ('6', 'Saturday'),
  ('7', 'Sunday'),
];

String _day(Object? n) => _weekdays.where((d) => d.$1 == '$n').firstOrNull?.$2 ?? '$n';
String _clock(Object? t) => t == null ? '' : Fmt.clock('$t');

/// "2026-12-25" -> "25 Dec 2026"
String _date(Object? d) {
  final parsed = DateTime.tryParse('$d');
  return parsed == null ? '$d' : Fmt.date(parsed);
}

/// Schedules and slots (Fig. 16). Owner: Jane Arianne A. Gaela.
///
/// Weekly schedule of each service, its bookable time slots, changes on one date, RHU hours and holidays.
/// When the admin closes a slot, a day or a service, the database marks the affected bookings
/// "Please reschedule" (no SMS); the patient sees it on My appointments.
class SchedulesScreen extends StatefulWidget {
  const SchedulesScreen({super.key, required this.source});

  final AdminSource source;

  @override
  State<SchedulesScreen> createState() => _SchedulesScreenState();
}

class _SchedulesScreenState extends State<SchedulesScreen> with LookupLoader {
  @override
  AdminSource get lookupSource => widget.source;

  @override
  Map<String, List<String>> get lookupTables => const {
    'services': ['sort_order'],
    'service_schedules': ['service_id', 'weekday', 'starts_at'],
    'schedule_slots': ['schedule_id', 'starts_at'],
  };

  /// Goes up after a change that can mark bookings Please reschedule, so their list reloads.
  int _changes = 0;

  @override
  void initState() {
    super.initState();
    loadLookups();
  }

  void _changed() => setState(() => _changes++);

  void _reloadAll() {
    loadLookups();
    _changed();
  }

  /// "General Consultation, Monday 8:00 AM to 4:00 PM"
  String _scheduleName(Object? id) {
    final s = lookups!['service_schedules']!.where((r) => r['id'] == id).firstOrNull;
    if (s == null) return '$id';
    return '${nameIn(lookups!['services']!, 'service_id', s['service_id'])}, ${_day(s['weekday'])} ${_clock(s['starts_at'])}';
  }

  String _slotName(Object? id) {
    final s = lookups!['schedule_slots']!.where((r) => r['id'] == id).firstOrNull;
    if (s == null) return '$id';
    return '${_scheduleName(s['schedule_id'])} · slot ${_clock(s['starts_at'])} to ${_clock(s['ends_at'])}';
  }

  /// A schedule or slot must end after it starts.
  (String, String)? _endsAfterStarts(DbRow v) {
    final from = minutesOf(v['starts_at']), to = minutesOf(v['ends_at']);
    return from != null && to != null && to <= from ? ('ends_at', 'Ends at must be after Starts at') : null;
  }

  /// A slot ends after it starts, fits inside its weekly schedule, and is the only one at that time.
  (String, String)? _checkSlot(DbRow v, List<DbRow> others) {
    final order = _endsAfterStarts(v);
    if (order != null) return order;
    final schedule = lookups!['service_schedules']!.where((s) => '${s['id']}' == '${v['schedule_id']}').firstOrNull;
    if (schedule != null) {
      final hours = '${_clock(schedule['starts_at'])} to ${_clock(schedule['ends_at'])}';
      if (minutesOf(v['starts_at'])! < minutesOf(schedule['starts_at'])!) {
        return ('starts_at', 'The slot must be within its schedule, $hours');
      }
      if (minutesOf(v['ends_at'])! > minutesOf(schedule['ends_at'])!) {
        return ('ends_at', 'The slot must be within its schedule, $hours');
      }
    }
    final same = others.any(
      (o) => '${o['schedule_id']}' == '${v['schedule_id']}' && minutesOf(o['starts_at']) == minutesOf(v['starts_at']),
    );
    return same ? ('starts_at', 'This schedule already has a slot at ${_clock(v['starts_at'])}') : null;
  }

  /// An open day has both hours, in order; lunch has both ends, in order, inside the opening hours.
  (String, String)? _checkHours(DbRow v, List<DbRow> others) {
    final opens = minutesOf(v['opens_at']), closes = minutesOf(v['closes_at']);
    if (v['is_open'] == true) {
      if (opens == null) return ('opens_at', 'An open day needs Opens');
      if (closes == null) return ('closes_at', 'An open day needs Closes');
      if (closes <= opens) return ('closes_at', 'Closes must be after Opens');
    }
    final lunchFrom = minutesOf(v['lunch_start']), lunchTo = minutesOf(v['lunch_end']);
    if ((lunchFrom == null) != (lunchTo == null)) {
      return (lunchFrom == null ? 'lunch_start' : 'lunch_end', 'Give both Lunch starts and Lunch ends, or neither');
    }
    if (lunchFrom != null && lunchTo! <= lunchFrom) return ('lunch_end', 'Lunch ends must be after Lunch starts');
    if (lunchFrom != null && opens != null && closes != null && (lunchFrom < opens || lunchTo! > closes)) {
      return ('lunch_start', 'Lunch must be within the opening hours');
    }
    return null;
  }

  /// Service suspended names the service; special hours have both times, in order; one entry per date.
  (String, String)? _checkClosure(DbRow v, List<DbRow> others) {
    if (v['exception_type'] == 'service_suspended' && v['service_id'] == null) {
      return ('service_id', 'Choose the service that is suspended');
    }
    if (v['exception_type'] == 'special_hours') {
      final opens = minutesOf(v['opens_at']), closes = minutesOf(v['closes_at']);
      if (opens == null) return ('opens_at', 'Special hours need Opens');
      if (closes == null) return ('closes_at', 'Special hours need Closes');
      if (closes <= opens) return ('closes_at', 'Closes must be after Opens');
    }
    final same = others.any(
      (o) => '${o['exception_date']}' == '${v['exception_date']}' && '${o['service_id']}' == '${v['service_id']}',
    );
    return same ? ('exception_date', 'There is already an entry for this date. Edit that one instead.') : null;
  }

  @override
  Widget build(BuildContext context) {
    final src = widget.source;
    return AdminPage(
      source: src,
      title: 'Schedules and slots',
      subtitle: 'Bookings affected by a change are marked Please reschedule and listed at the top.',
      children: [
        if (lookupError != null)
          PageError(lookupError!, onRetry: loadLookups)
        else if (lookups == null)
          const PageLoading()
        else ...[
          _RescheduleSection(src, lookups!['services']!, key: ValueKey(_changes)),
          RecordSection(
            source: src,
            title: 'Weekly schedules',
            table: 'service_schedules',
            keyColumns: const ['id'],
            orderBy: const ['service_id', 'weekday', 'starts_at'],
            addLabel: 'Add a schedule',
            note: 'The days and hours a service runs, and how many walk-ins it takes each day.',
            initialForAdd: () => {'is_active': true, 'effective_from': rhuDateText()},
            onChanged: _reloadAll,
            warnBeforeSave: rescheduleWarningFor(src, 'service_schedules'),
            itemName: (r) => _scheduleName(r['id']),
            check: (v, _) =>
                _endsAfterStarts(v) ??
                (v['effective_to'] != null && '${v['effective_to']}'.compareTo('${v['effective_from']}') < 0
                    ? ('effective_to', 'Effective until cannot be before Effective from')
                    : null),
            columns: [
              RecordColumn('Service', (r) => nameIn(lookups!['services']!, 'service_id', r['service_id'])),
              RecordColumn('Day', (r) => _day(r['weekday'])),
              RecordColumn('From', (r) => _clock(r['starts_at'])),
              RecordColumn('To', (r) => _clock(r['ends_at'])),
              RecordColumn('Walk-ins a day', (r) => '${r['walk_in_capacity']}'),
              RecordColumn(
                'Effective',
                (r) =>
                    '${_date(r['effective_from'])}${r['effective_to'] == null ? '' : ' to ${_date(r['effective_to'])}'}',
              ),
              RecordColumn('Active', (r) => r['is_active'] == true ? 'Yes' : 'No'),
            ],
            fields: () => [
              FieldSpec(
                'service_id',
                'Service',
                kind: FieldKind.choice,
                required: true,
                choices: choicesFrom('services', 'service_id'),
              ),
              const FieldSpec(
                'weekday',
                'Day',
                kind: FieldKind.choice,
                required: true,
                numericChoice: true,
                choices: _weekdays,
              ),
              const FieldSpec('starts_at', 'Starts at', kind: FieldKind.time, required: true),
              const FieldSpec('ends_at', 'Ends at', kind: FieldKind.time, required: true),
              const FieldSpec(
                'walk_in_capacity',
                'Walk-ins a day',
                kind: FieldKind.integer,
                required: true,
                min: 1,
                max: 999,
              ),
              const FieldSpec('effective_from', 'Effective from', kind: FieldKind.date, required: true),
              const FieldSpec('effective_to', 'Effective until (optional)', kind: FieldKind.date),
              const FieldSpec('is_active', 'Active', kind: FieldKind.flag),
            ],
          ),
          RecordSection(
            source: src,
            title: 'Online time slots',
            table: 'schedule_slots',
            keyColumns: const ['id'],
            orderBy: const ['schedule_id', 'starts_at'],
            addLabel: 'Add a slot',
            note: 'The time slots patients can book. Online places are per slot, per date.',
            initialForAdd: () => {'is_active': true},
            onChanged: _reloadAll,
            warnBeforeSave: rescheduleWarningFor(src, 'schedule_slots'),
            emptyText: 'No slots yet. Add a weekly schedule first, then its slots.',
            itemName: (r) => 'the ${_clock(r['starts_at'])} to ${_clock(r['ends_at'])} slot',
            check: _checkSlot,
            columns: [
              RecordColumn('Schedule', (r) => _scheduleName(r['schedule_id'])),
              RecordColumn('From', (r) => _clock(r['starts_at'])),
              RecordColumn('To', (r) => _clock(r['ends_at'])),
              RecordColumn('Online places', (r) => '${r['online_capacity']}'),
              RecordColumn('Active', (r) => r['is_active'] == true ? 'Yes' : 'No'),
            ],
            fields: () => [
              FieldSpec(
                'schedule_id',
                'Weekly schedule',
                numericChoice: true,
                kind: FieldKind.choice,
                required: true,
                lockedWhenEditing: true,
                choices: [for (final s in lookups!['service_schedules']!) ('${s['id']}', _scheduleName(s['id']))],
              ),
              const FieldSpec('starts_at', 'Starts at', kind: FieldKind.time, required: true),
              const FieldSpec('ends_at', 'Ends at', kind: FieldKind.time, required: true),
              const FieldSpec(
                'online_capacity',
                'Online places',
                kind: FieldKind.integer,
                required: true,
                min: 1,
                max: 999,
              ),
              const FieldSpec('is_active', 'Active', kind: FieldKind.flag),
            ],
          ),
          RecordSection(
            source: src,
            title: 'Changes on one date',
            table: 'slot_overrides',
            keyColumns: const ['slot_id', 'slot_date'],
            orderBy: const ['slot_date'],
            addLabel: 'Close or change a slot',
            canDelete: true,
            note: 'Close one slot, or change its places, on one date only, for example when there is no doctor that morning. Whole-day closures go under Hours and holidays.',
            emptyText: 'No changes. Every slot runs as scheduled.',
            onChanged: _changed,
            warnBeforeSave: rescheduleWarningFor(src, 'slot_overrides'),
            deleteNote: _unmarkNote,
            itemName: (r) => 'the change on ${_date(r['slot_date'])} (${_slotName(r['slot_id'])})',
            check: (v, others) =>
                others.any((o) => '${o['slot_id']}' == '${v['slot_id']}' && '${o['slot_date']}' == '${v['slot_date']}')
                ? ('slot_date', 'This slot already has a change on that date. Edit that one instead.')
                : null,
            columns: [
              RecordColumn('Slot', (r) => _slotName(r['slot_id'])),
              RecordColumn('Date', (r) => _date(r['slot_date'])),
              RecordColumn('Slot is', (r) => r['is_open'] == true ? 'Open' : 'Closed'),
              RecordColumn('Online places', (r) => r['online_capacity'] == null ? 'Usual' : '${r['online_capacity']}'),
              RecordColumn('Reason', (r) => '${r['reason']}'),
            ],
            initialForAdd: () => {'is_open': false},
            fields: () => [
              FieldSpec(
                'slot_id',
                'Slot',
                numericChoice: true,
                kind: FieldKind.choice,
                required: true,
                lockedWhenEditing: true,
                choices: [for (final s in lookups!['schedule_slots']!) ('${s['id']}', _slotName(s['id']))],
              ),
              const FieldSpec('slot_date', 'Date', kind: FieldKind.date, required: true, lockedWhenEditing: true),
              const FieldSpec('is_open', 'Slot stays open on this date', kind: FieldKind.flag),
              const FieldSpec(
                'online_capacity',
                'Online places on this date',
                kind: FieldKind.integer,
                min: 1,
                max: 999,
                helper: 'Leave empty to keep the usual places.',
              ),
              const FieldSpec('reason', 'Reason', required: true, kind: FieldKind.multiline),
            ],
          ),
          RecordSection(
            source: src,
            title: 'RHU hours',
            table: 'rhu_hours',
            keyColumns: const ['weekday'],
            orderBy: const ['weekday'],
            addLabel: 'Set hours for a day',
            note: 'Opening hours for each weekday. Closed days are greyed out for patients booking online.',
            columns: [
              RecordColumn('Day', (r) => _day(r['weekday'])),
              RecordColumn('Open', (r) => r['is_open'] == true ? 'Yes' : 'Closed'),
              RecordColumn('Opens', (r) => _clock(r['opens_at'])),
              RecordColumn('Closes', (r) => _clock(r['closes_at'])),
              RecordColumn(
                'Lunch',
                (r) => r['lunch_start'] == null ? '' : '${_clock(r['lunch_start'])} to ${_clock(r['lunch_end'])}',
              ),
            ],
            initialForAdd: () => {'is_open': true},
            check: _checkHours,
            onChanged: _changed,
            warnBeforeSave: rescheduleWarningFor(src, 'rhu_hours'),
            fields: () => [
              const FieldSpec(
                'weekday',
                'Day',
                kind: FieldKind.choice,
                required: true,
                lockedWhenEditing: true,
                numericChoice: true,
                choices: _weekdays,
              ),
              const FieldSpec('is_open', 'Open on this day', kind: FieldKind.flag),
              const FieldSpec('opens_at', 'Opens', kind: FieldKind.time),
              const FieldSpec('closes_at', 'Closes', kind: FieldKind.time),
              const FieldSpec('lunch_start', 'Lunch starts', kind: FieldKind.time),
              const FieldSpec('lunch_end', 'Lunch ends', kind: FieldKind.time),
            ],
          ),
          RecordSection(
            source: src,
            title: 'Holidays and closures',
            table: 'calendar_exceptions',
            keyColumns: const ['id'],
            orderBy: const ['exception_date'],
            addLabel: 'Add a holiday or closure',
            canDelete: true,
            note: 'A holiday or closure applies to the whole RHU, unless one service is chosen.',
            emptyText: 'No holidays or closures recorded.',
            onChanged: _changed,
            warnBeforeSave: rescheduleWarningFor(src, 'calendar_exceptions'),
            deleteNote: _unmarkNote,
            itemName: (r) =>
                '${(_types.where((t) => t.$1 == r['exception_type']).firstOrNull?.$2 ?? 'closure').toLowerCase()} '
                'on ${_date(r['exception_date'])}',
            check: _checkClosure,
            columns: [
              RecordColumn('Date', (r) => _date(r['exception_date'])),
              RecordColumn(
                'Type',
                (r) => _types.where((t) => t.$1 == r['exception_type']).firstOrNull?.$2 ?? '${r['exception_type']}',
              ),
              RecordColumn(
                'Applies to',
                (r) => r['service_id'] == null
                    ? 'Whole RHU'
                    : nameIn(lookups!['services']!, 'service_id', r['service_id']),
              ),
              RecordColumn(
                'Hours',
                (r) => r['opens_at'] == null ? '' : '${_clock(r['opens_at'])} to ${_clock(r['closes_at'])}',
              ),
              RecordColumn('Reason', (r) => '${r['reason']}'),
            ],
            fields: () => [
              const FieldSpec('exception_date', 'Date', kind: FieldKind.date, required: true),
              const FieldSpec('exception_type', 'Type', kind: FieldKind.choice, required: true, choices: _types),
              FieldSpec(
                'service_id',
                'Service (empty = whole RHU)',
                kind: FieldKind.choice,
                choices: choicesFrom('services', 'service_id'),
                helper: 'Required for Service suspended.',
              ),
              const FieldSpec('opens_at', 'Opens (special hours only)', kind: FieldKind.time),
              const FieldSpec('closes_at', 'Closes (special hours only)', kind: FieldKind.time),
              const FieldSpec('reason', 'Reason', required: true, kind: FieldKind.multiline),
            ],
          ),
        ],
      ],
    );
  }
}

/// Said when a closure or a change on one date is deleted: the database takes its marks away again.
const _unmarkNote = 'Bookings it marked Please reschedule go back to normal, unless something else still blocks them.';

const _types = [
  ('holiday', 'Holiday'),
  ('closed', 'Closed'),
  ('service_suspended', 'Service suspended'),
  ('special_hours', 'Special hours'),
];

/// Bookings the database marked Please reschedule that are still booked for today or later.
/// Past and cancelled bookings need nothing, so they are left out. Admin home counts the same list.
Future<List<DbRow>> bookingsToReschedule(AdminSource source) async {
  final today = rhuDateText();
  final rows = await source.rows(
    'appointments',
    equals: const {'needs_reschedule': true, 'status': 'booked'},
    orderBy: const ['appointment_date', 'starts_at'],
  );
  return [
    for (final r in rows)
      if ('${r['appointment_date']}'.compareTo(today) >= 0) r,
  ];
}

/// The bookings a schedule change affected, so the admin sees what a closure did. Read-only: the patient
/// picks a new time on My appointments and the desk sees the mark at check-in. Hidden when there are none.
class _RescheduleSection extends StatefulWidget {
  const _RescheduleSection(this.source, this.services, {super.key});

  final AdminSource source;
  final List<DbRow> services;

  @override
  State<_RescheduleSection> createState() => _RescheduleSectionState();
}

class _RescheduleSectionState extends State<_RescheduleSection> {
  List<DbRow>? _bookings;
  Map<Object?, DbRow> _patients = const {};
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final bookings = await bookingsToReschedule(widget.source);
      final ids = <Object>{for (final b in bookings) b['patient_id'] as Object}.toList();
      final patients = ids.isEmpty ? <DbRow>[] : await widget.source.rows('patients', oneOf: ('id', ids));
      if (!mounted) return;
      setState(() {
        _bookings = bookings;
        _patients = {for (final p in patients) p['id']: p};
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  String _patient(Object? id) {
    final p = _patients[id];
    return p == null ? 'Record not found' : '${p['patient_no']} · ${p['first_name']} ${p['last_name']}';
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return PageError('The bookings to reschedule could not be loaded.', onRetry: _load);
    final list = _bookings;
    if (list == null || list.isEmpty) return const SizedBox.shrink();
    final muted = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SectionCard(
      title: 'Bookings to reschedule (${list.length})',
      children: [
        Text(
          'These bookings fall on a slot, day or service that was closed or changed. The patient sees '
          'Please reschedule on My appointments and picks a new time; the front desk sees it at check-in.',
          style: muted,
        ),
        const SizedBox(height: 12),
        RecordTable(
          columns: const ['Date', 'Time', 'Service', 'Patient', 'Why'],
          rows: [
            for (final b in list)
              [
                _date(b['appointment_date']),
                _clock(b['starts_at']),
                nameIn(widget.services, 'service_id', b['service_id']),
                _patient(b['patient_id']),
                '${b['needs_reschedule_reason'] ?? 'Schedule changed by the RHU'}',
              ],
          ],
        ),
      ],
    );
  }
}

/// Today's date as YYYY-MM-DD in Philippine time, for the "effective from" field.
String rhuDateText() {
  final t = DateTime.now().toUtc().add(const Duration(hours: 8));
  return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
}
