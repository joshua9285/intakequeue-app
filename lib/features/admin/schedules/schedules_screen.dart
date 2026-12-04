import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_editor.dart';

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

  @override
  void initState() {
    super.initState();
    loadLookups();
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

  @override
  Widget build(BuildContext context) {
    final src = widget.source;
    return AdminPage(
      source: src,
      title: 'Schedules and slots',
      subtitle: 'Bookings affected by a change are marked Please reschedule.',
      children: [
        if (lookupError != null)
          PageError(lookupError!, onRetry: loadLookups)
        else if (lookups == null)
          const PageLoading()
        else ...[
          RecordSection(
            source: src,
            title: 'Weekly schedules',
            table: 'service_schedules',
            keyColumns: const ['id'],
            orderBy: const ['service_id', 'weekday', 'starts_at'],
            addLabel: 'Add a schedule',
            note: 'The days and hours a service runs, and how many walk-ins it takes each day.',
            initialForAdd: () => {'is_active': true, 'effective_from': rhuDateText()},
            onChanged: loadLookups,
            itemName: (r) => _scheduleName(r['id']),
            columns: [
              RecordColumn('Service', (r) => nameIn(lookups!['services']!, 'service_id', r['service_id'])),
              RecordColumn('Day', (r) => _day(r['weekday'])),
              RecordColumn('From', (r) => _clock(r['starts_at'])),
              RecordColumn('To', (r) => _clock(r['ends_at'])),
              RecordColumn('Walk-ins a day', (r) => '${r['walk_in_capacity']}'),
              RecordColumn(
                'Effective',
                (r) => '${r['effective_from']}${r['effective_to'] == null ? '' : ' to ${r['effective_to']}'}',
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
            onChanged: loadLookups,
            emptyText: 'No slots yet. Add a weekly schedule first, then its slots.',
            itemName: (r) => 'the ${_clock(r['starts_at'])} to ${_clock(r['ends_at'])} slot',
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
            itemName: (r) => 'the change on ${_date(r['slot_date'])} (${_slotName(r['slot_id'])})',
            columns: [
              RecordColumn('Slot', (r) => _slotName(r['slot_id'])),
              RecordColumn('Date', (r) => '${r['slot_date']}'),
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
            itemName: (r) =>
                '${(_types.where((t) => t.$1 == r['exception_type']).firstOrNull?.$2 ?? 'closure').toLowerCase()} '
                'on ${_date(r['exception_date'])}',
            columns: [
              RecordColumn('Date', (r) => '${r['exception_date']}'),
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

const _types = [
  ('holiday', 'Holiday'),
  ('closed', 'Closed'),
  ('service_suspended', 'Service suspended'),
  ('special_hours', 'Special hours'),
];

/// Today's date as YYYY-MM-DD in Philippine time, for the "effective from" field.
String rhuDateText() {
  final t = DateTime.now().toUtc().add(const Duration(hours: 8));
  return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
}
