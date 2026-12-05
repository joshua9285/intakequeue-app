import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../patients/patient_records_screen.dart';
import '../widgets/admin_page.dart';
import '../widgets/escape_closes.dart';
import '../widgets/record_editor.dart';
import 'booking_impact.dart';
import '../../../core/widgets/paragraph.dart';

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
    'rhu_hours': ['weekday'],
  };

  /// Goes up after a change that can mark bookings Please reschedule, so their list reloads.
  int _changes = 0;

  /// Goes up after slots were made or copied elsewhere on the page, so the slot table reloads.
  int _slotsVersion = 0;

  /// Goes up after an Undo took weekly schedules away, so their table reloads.
  int _schedulesVersion = 0;

  /// The last Make slots or Copy to days, and how to take it back. It stays in the Weekly schedules card
  /// until the next one, so a mistake of dozens of slots is one click to undo, not one Delete per slot.
  /// The undo returns the slots it had to keep because patients booked them meanwhile. After an Undo that
  /// kept some, [undo] is null and [done] says which stayed.
  ({String done, Future<List<DbRow>> Function()? undo})? _undoable;
  String? _undoError;
  bool _undoing = false;

  /// The cards of this page, in order, for the jump links at the top.
  static const _sections = [
    'RHU hours',
    'Holidays and closures',
    'Changes on one date',
    'Weekly schedules',
    'Online time slots',
  ];
  final _at = {for (final name in _sections) name: GlobalKey()};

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

  /// After Copy to days or Make slots: the schedules, the slots and the lookups are all new. What was done
  /// stays in view with Undo.
  Future<void> _afterBulk(
    Future<void> Function() reloadSchedules,
    String done,
    Future<List<DbRow>> Function() undo,
  ) async {
    if (!mounted) return;
    setState(() {
      _undoable = (done: done, undo: undo);
      _undoError = null;
    });
    await reloadSchedules();
    await loadLookups();
    if (mounted) setState(() => _slotsVersion++);
  }

  /// Takes the last Make slots or Copy to days back. A slot that a patient booked meanwhile cannot be deleted
  /// (the booking needs it), so it stays and the rest is still taken back; the line then names what stayed.
  /// A retry after a failure part-way reads again and does only what is left.
  Future<void> _undo() async {
    final undo = _undoable?.undo;
    if (undo == null) return;
    setState(() {
      _undoing = true;
      _undoError = null;
    });
    String? error;
    var kept = const <DbRow>[];
    try {
      kept = await undo();
    } on AdminException catch (e) {
      error = 'Not undone. ${e.message}';
    } catch (_) {
      error = 'Not undone. Check your internet connection and try again.';
    }
    if (!mounted) return;
    setState(() {
      _undoing = false;
      _undoError = error;
      if (error == null) _undoable = kept.isEmpty ? null : (done: _keptText(kept), undo: null);
      _schedulesVersion++;
      _slotsVersion++;
    });
    if (error == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(kept.isEmpty ? 'Undone.' : 'Undone, except booked slots.')));
    }
    await loadLookups();
    _changed();
  }

  /// What an Undo kept, and how to move those patients if the slots must go.
  String _keptText(List<DbRow> kept) {
    final one = kept.length == 1;
    final names = [for (final s in kept) '${_scheduleName(s['schedule_id'])}, ${_clock(s['starts_at'])}'];
    return 'Undone, except ${kept.length} ${one ? 'slot' : 'slots'} that patients booked meanwhile: '
        '${names.join('; ')}. ${one ? 'It stays' : 'They stay'} so the bookings keep their time. To move those '
        'patients, turn the slot off under Online time slots: they are then asked to pick a new time.';
  }

  /// Deletes [slots], except those with a booking: a booking keeps its slot. Returns the slots kept.
  Future<List<DbRow>> _deleteUnbooked(List<DbRow> slots) async {
    if (slots.isEmpty) return const [];
    final booked = {
      for (final b in await widget.source.rows(
        'appointments',
        oneOf: ('slot_id', [for (final s in slots) s['id'] as Object]),
      ))
        '${b['slot_id']}',
    };
    final kept = <DbRow>[];
    for (final slot in slots) {
      if (booked.contains('${slot['id']}')) {
        kept.add(slot);
      } else {
        await widget.source.delete('schedule_slots', {'id': slot['id']});
      }
    }
    return kept;
  }

  /// "Made 14 slots." with Undo, in the Weekly schedules card.
  Widget? _undoLine() {
    final last = _undoable;
    if (last == null) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(liveRegion: true, child: Paragraph(last.done, style: Theme.of(context).textTheme.bodyLarge)),
            if (_undoing)
              const SavingLine(label: 'Undoing…')
            else ...[
              if (last.undo != null)
                TextButton.icon(onPressed: _undo, icon: const Icon(Icons.undo), label: const Text('Undo')),
              IconButton(
                tooltip: 'Hide this line',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() {
                  _undoable = null;
                  _undoError = null;
                }),
              ),
            ],
          ],
        ),
        if (_undoError != null) ...[const SizedBox(height: 8), AppNotice(_undoError!)],
      ],
    );
  }

  /// "8:00 AM, 8:30 AM, … 3:30 PM": every start time of a short list, the first and last of a long one.
  String _startTimes(List<DbRow> slots) {
    final times = [for (final s in slots) _clock(s['starts_at'])];
    return times.length <= 12
        ? times.join(', ')
        : '${times.take(6).join(', ')}, … ${times.skip(times.length - 2).join(', ')}';
  }

  /// "Monday, Tuesday and Friday"
  String _dayList(Iterable<String> days) {
    final names = [
      for (final (d, name) in _weekdays)
        if (days.contains(d)) name,
    ];
    return names.length < 2 ? names.join() : '${names.take(names.length - 1).join(', ')} and ${names.last}';
  }

  String _hhmm(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

  List<DbRow> _slotsOf(Object? scheduleId) =>
      lookups!['schedule_slots']!.where((s) => '${s['schedule_id']}' == '$scheduleId').toList();

  /// Copies a weekly schedule, with its slots, to other days: Monday to Friday is one form and one copy.
  /// A day that already has this service at the same start time is left out.
  Future<void> _copyToDays(DbRow schedule, Future<void> Function() reload) async {
    final service = schedule['service_id'];
    bool taken(List<DbRow> all, String day) => all.any(
      (o) =>
          '${o['service_id']}' == '$service' &&
          '${o['weekday']}' == day &&
          minutesOf(o['starts_at']) == minutesOf(schedule['starts_at']),
    );
    final slots = _slotsOf(schedule['id']);
    final picked = <String>{};
    var saving = false;
    String? error;
    // The days copied in full, kept across a retry so each is counted once.
    final copied = <String>{};
    // The weekly schedules this copy added (not ones that were there), for Undo.
    final madeIds = <Object>[];
    Future<void> write() async {
      // Read again, so a retry after a failure neither copies a day twice nor skips a day whose schedule was
      // saved but whose slots were not: that day gets its slots now.
      final now = await widget.source.rows('service_schedules');
      final nowSlots = slots.isEmpty ? const <DbRow>[] : await widget.source.rows('schedule_slots');
      for (final day in picked.where((d) => !copied.contains(d))) {
        final copy =
            now.where((o) => taken([o], day)).firstOrNull ??
            await _insertSchedule(madeIds, {
              for (final k in [
                'service_id',
                'starts_at',
                'ends_at',
                'walk_in_capacity',
                'effective_from',
                'effective_to',
              ])
                k: schedule[k],
              'is_active': schedule['is_active'],
              'weekday': int.parse(day),
            });
        if (slots.isNotEmpty && !nowSlots.any((s) => '${s['schedule_id']}' == '${copy['id']}')) {
          await widget.source.insertAll('schedule_slots', [
            for (final s in slots)
              {
                'schedule_id': copy['id'],
                'starts_at': s['starts_at'],
                'ends_at': s['ends_at'],
                'online_capacity': s['online_capacity'],
                'is_active': s['is_active'],
              },
          ]);
        }
        copied.add(day);
      }
    }

    final all = lookups!['service_schedules']!;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => EscapeCloses(
        hasChanges: () => picked.isNotEmpty,
        busy: () => saving,
        child: StatefulBuilder(
          builder: (c, set) => AlertDialog(
            title: Text('Copy ${_scheduleName(schedule['id'])}'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'The copies get the same hours, walk-ins and dates'
                      '${slots.isEmpty ? '' : ', and its ${slots.length} ${slots.length == 1 ? 'slot' : 'slots'}'}. '
                      'Each copy can be changed on its own afterwards.',
                    ),
                    const SizedBox(height: 8),
                    for (final (day, name) in _weekdays)
                      if (day != '${schedule['weekday']}')
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: picked.contains(day) || taken(all, day),
                          title: Text(name),
                          subtitle: taken(all, day) ? const Text('Already has this schedule') : null,
                          onChanged: taken(all, day) || saving
                              ? null
                              : (v) => set(() => v == true ? picked.add(day) : picked.remove(day)),
                        ),
                    // What Copy will add, before it is clicked.
                    if (picked.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Semantics(
                        liveRegion: true,
                        child: Paragraph(
                          'Adds ${picked.length} weekly ${picked.length == 1 ? 'schedule' : 'schedules'}'
                          '${slots.isEmpty ? '' : ' and ${picked.length * slots.length} slots'}: '
                          '${nameIn(lookups!['services']!, 'service_id', service)} on ${_dayList(picked)}, '
                          '${_clock(schedule['starts_at'])} to ${_clock(schedule['ends_at'])}. Undo takes them back.',
                          style: Theme.of(c).textTheme.bodyLarge,
                        ),
                      ),
                    ],
                    if (error != null) ...[const SizedBox(height: 12), AppNotice(error!)],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.pop(c, false), child: const Text('Cancel')),
              FilledButton(
                onPressed: picked.isEmpty || saving
                    ? null
                    : () async {
                        set(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await write();
                          if (c.mounted) Navigator.pop(c, true);
                        } catch (e) {
                          if (c.mounted) {
                            set(() {
                              saving = false;
                              error = e is AdminException ? e.message : notSavedOffline;
                            });
                          }
                        }
                      },
                child: Text(
                  saving
                      ? 'Saving…'
                      : picked.isEmpty
                      ? 'Copy'
                      : 'Copy to ${picked.length} ${picked.length == 1 ? 'day' : 'days'}',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // A failure part-way still copied some days, or added a schedule without its slots, so the tables are
    // reloaded and Undo is offered either way.
    if (ok == true || copied.isNotEmpty || madeIds.isNotEmpty) {
      final n = copied.length;
      final done = n == 0 ? 'A schedule was added without its slots.' : 'Copied to $n ${n == 1 ? 'day' : 'days'}.';
      await _afterBulk(reload, done, () async {
        // Read again, so a retry only does what the last try left. A copy keeps its schedule only while a
        // booked slot of it stays.
        final now = await widget.source.rows('service_schedules');
        final kept = <DbRow>[];
        for (final id in madeIds.where((id) => now.any((r) => r['id'] == id))) {
          final keptHere = await _deleteUnbooked(
            await widget.source.rows('schedule_slots', equals: {'schedule_id': id}),
          );
          if (keptHere.isEmpty) {
            await widget.source.delete('service_schedules', {'id': id});
          } else {
            kept.addAll(keptHere);
          }
        }
        return kept;
      });
    }
  }

  /// Adds one weekly schedule and notes its id in [madeIds].
  Future<DbRow> _insertSchedule(List<Object> madeIds, DbRow values) async {
    final row = await widget.source.insertReturning('service_schedules', values);
    madeIds.add(row['id'] as Object);
    return row;
  }

  /// The slots that fit a schedule at [minutes] each: from its start to its end, around the RHU lunch break
  /// of that weekday, and around the slots it already has.
  List<DbRow> _newSlots(DbRow schedule, int minutes, int places) {
    final from = minutesOf(schedule['starts_at']), to = minutesOf(schedule['ends_at']);
    if (from == null || to == null || minutes <= 0) return const [];
    final hours = lookups!['rhu_hours']!.where((h) => '${h['weekday']}' == '${schedule['weekday']}').firstOrNull;
    final lunchFrom = minutesOf(hours?['lunch_start']), lunchTo = minutesOf(hours?['lunch_end']);
    final existing = _slotsOf(schedule['id']);
    return [
      for (var t = from; t + minutes <= to; t += minutes)
        if (!(lunchFrom != null && lunchTo != null && t < lunchTo && t + minutes > lunchFrom) &&
            !existing.any((e) => t < minutesOf(e['ends_at'])! && t + minutes > minutesOf(e['starts_at'])!))
          {
            'schedule_id': schedule['id'],
            'starts_at': _hhmm(t),
            'ends_at': _hhmm(t + minutes),
            'online_capacity': places,
            'is_active': true,
          },
    ];
  }

  /// Makes a schedule's slots in one step, every so many minutes, instead of one form per slot.
  Future<void> _makeSlots(DbRow schedule, Future<void> Function() reload) async {
    final hours = lookups!['rhu_hours']!.where((h) => '${h['weekday']}' == '${schedule['weekday']}').firstOrNull;
    final lunch = hours?['lunch_start'] == null
        ? ''
        : ', around lunch (${_clock(hours!['lunch_start'])} to ${_clock(hours['lunch_end'])})';
    final had = _slotsOf(schedule['id']).length;
    var made = const <DbRow>[];
    final saved = await showRecordForm(
      context,
      title: 'Make slots: ${_scheduleName(schedule['id'])}',
      saveLabel: 'Make slots',
      initial: {'minutes': 30, 'places': 5},
      fields: [
        FieldSpec(
          'minutes',
          'Minutes per slot',
          kind: FieldKind.integer,
          required: true,
          min: 10,
          max: 240,
          helper:
              'From ${_clock(schedule['starts_at'])} to ${_clock(schedule['ends_at'])}$lunch'
              '${had == 0 ? '' : ', and around the $had ${had == 1 ? 'slot' : 'slots'} it already has'}.',
        ),
        const FieldSpec('places', 'Online places per slot', kind: FieldKind.integer, required: true, min: 1, max: 999),
      ],
      check: (v, _) => _newSlots(schedule, v['minutes'] as int, v['places'] as int).isEmpty
          ? ('minutes', 'No new slot of this length fits. Try fewer minutes.')
          : null,
      // How many slots, at what times, before any is made.
      preview: (v) {
        final slots = _newSlots(schedule, v['minutes'] as int, v['places'] as int);
        if (slots.isEmpty) return null;
        final n = slots.length;
        return 'Makes $n ${n == 1 ? 'slot' : 'slots'}, ${v['places']} online places each, starting at '
            '${_startTimes(slots)}. Undo takes them back.';
      },
      onSave: (v) async {
        final slots = _newSlots(schedule, v['minutes'] as int, v['places'] as int);
        await widget.source.insertAll('schedule_slots', slots);
        made = slots;
      },
    );
    if (saved == null) return;
    final n = made.length;
    await _afterBulk(reload, 'Made $n ${n == 1 ? 'slot' : 'slots'}.', () async {
      // Read again, so a retry only does what the last try left.
      final now = await widget.source.rows('schedule_slots', equals: {'schedule_id': schedule['id']});
      return _deleteUnbooked([
        for (final slot in now)
          if (made.any((m) => minutesOf(m['starts_at']) == minutesOf(slot['starts_at']))) slot,
      ]);
    });
  }

  /// "Open 8:00 AM to 5:00 PM, lunch 12:00 PM to 1:00 PM" or "Closed", for one row of RHU hours.
  String _hoursText(DbRow? h) {
    if (h == null) return 'Not set yet';
    if (h['is_open'] != true) return 'Closed';
    final lunch = h['lunch_start'] == null ? '' : ', lunch ${_clock(h['lunch_start'])} to ${_clock(h['lunch_end'])}';
    return 'Open ${_clock(h['opens_at'])} to ${_clock(h['closes_at'])}$lunch';
  }

  /// Gives other weekdays the same hours as [day]: Monday to Friday is one form, not five. Saving the same
  /// hours twice changes nothing, so a retry after a failure is safe. Closing days warns about bookings first.
  Future<void> _copyHours(DbRow day, Future<void> Function() reload) async {
    final all = lookups!['rhu_hours']!;
    final picked = <String>{};
    var saving = false;
    String? error;
    DbRow hoursFor(String d) => {
      for (final k in ['is_open', 'opens_at', 'closes_at', 'lunch_start', 'lunch_end']) k: day[k],
      'weekday': int.parse(d),
    };
    Future<void> write() async {
      final now = await widget.source.rows('rhu_hours');
      for (final d in picked) {
        final values = hoursFor(d);
        if (now.any((h) => '${h['weekday']}' == d)) {
          await widget.source.update('rhu_hours', {'weekday': int.parse(d)}, values);
        } else {
          await widget.source.insert('rhu_hours', values);
        }
      }
    }

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => EscapeCloses(
        hasChanges: () => picked.isNotEmpty,
        busy: () => saving,
        child: StatefulBuilder(
          builder: (c, set) => AlertDialog(
            title: Text('Copy the hours of ${_day(day['weekday'])}'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('${_hoursText(day)}. The days picked get these hours in place of their own.'),
                    const SizedBox(height: 8),
                    for (final (d, name) in _weekdays)
                      if (d != '${day['weekday']}')
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: picked.contains(d),
                          title: Text(name),
                          subtitle: Text('Now: ${_hoursText(all.where((h) => '${h['weekday']}' == d).firstOrNull)}'),
                          onChanged: saving ? null : (v) => set(() => v == true ? picked.add(d) : picked.remove(d)),
                        ),
                    if (error != null) ...[const SizedBox(height: 12), AppNotice(error!)],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.pop(c, false), child: const Text('Cancel')),
              FilledButton(
                onPressed: picked.isEmpty || saving
                    ? null
                    : () async {
                        set(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          final warning = await rescheduleWarningForAll(widget.source, 'rhu_hours', [
                            for (final d in picked) hoursFor(d),
                          ]);
                          if (warning != null && c.mounted) {
                            final go = await confirmAction(
                              c,
                              'Bookings will need a new time',
                              warning,
                              yes: 'Save anyway',
                              no: 'Go back',
                            );
                            if (!go) {
                              if (c.mounted) set(() => saving = false);
                              return;
                            }
                          }
                          await write();
                          if (c.mounted) Navigator.pop(c, true);
                        } catch (e) {
                          if (c.mounted) {
                            set(() {
                              saving = false;
                              error = e is AdminException ? e.message : notSavedOffline;
                            });
                          }
                        }
                      },
                child: Text(
                  saving
                      ? 'Saving…'
                      : picked.isEmpty
                      ? 'Copy'
                      : 'Copy to ${picked.length} ${picked.length == 1 ? 'day' : 'days'}',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true && mounted) {
      final n = picked.length;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Hours copied to $n ${n == 1 ? 'day' : 'days'}.')));
      await reload();
      await loadLookups();
      _changed();
    }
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
    // One row per day: a second Monday would fail to save with a database error.
    if (v['weekday'] != null && others.any((o) => '${o['weekday']}' == '${v['weekday']}')) {
      return ('weekday', '${_day(v['weekday'])} already has hours. Edit that row instead.');
    }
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

  /// A change on one date is for a date the slot runs: its weekly schedule's weekday, within its dates.
  /// Otherwise it would save and change nothing, since no booking of that slot falls on that date.
  /// And one change per slot and date.
  (String, String)? _checkSlotChange(DbRow v, List<DbRow> others) {
    final date = DateTime.tryParse('${v['slot_date'] ?? ''}');
    final slot = lookups!['schedule_slots']!.where((s) => '${s['id']}' == '${v['slot_id']}').firstOrNull;
    final schedule = slot == null
        ? null
        : lookups!['service_schedules']!.where((s) => '${s['id']}' == '${slot['schedule_id']}').firstOrNull;
    if (date != null && schedule != null) {
      final day = '${v['slot_date']}'.substring(0, 10);
      if ('${date.weekday}' != '${schedule['weekday']}') {
        return (
          'slot_date',
          'This slot runs on ${_day(schedule['weekday'])}s; ${_date(day)} is a ${_day(date.weekday)}. '
              'Pick a ${_day(schedule['weekday'])}',
        );
      }
      final from = schedule['effective_from'], to = schedule['effective_to'];
      if ((from != null && day.compareTo('$from') < 0) || (to != null && day.compareTo('$to') > 0)) {
        return ('slot_date', 'Its weekly schedule does not run on ${_date(day)}');
      }
    }
    return others.any((o) => '${o['slot_id']}' == '${v['slot_id']}' && '${o['slot_date']}' == '${v['slot_date']}')
        ? ('slot_date', 'This slot already has a change on that date. Edit that one instead.')
        : null;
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
          _JumpLinks(
            names: _sections,
            onPick: (name) => Scrollable.ensureVisible(
              _at[name]!.currentContext!,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            ),
          ),
          _RescheduleSection(src, lookups!['services']!, key: ValueKey(_changes)),
          KeyedSubtree(
            key: _at['RHU hours'],
            child: RecordSection(
              source: src,
              title: 'RHU hours',
              table: 'rhu_hours',
              keyColumns: const ['weekday'],
              orderBy: const ['weekday'],
              addLabel: 'Set hours for a day',
              note:
                  'Closed days are greyed out for patients booking online. Set one day, then More, Copy hours to days.',
              extraActions: (r, reload) => [
                RowMenu(
                  tooltip: 'More for ${_day(r['weekday'])}',
                  items: [(Icons.content_copy, 'Copy hours to days', () => _copyHours(r, reload))],
                ),
              ],
              columns: [
                RecordColumn('Day', (r) => _day(r['weekday']), sortBy: (r) => r['weekday']),
                RecordColumn('Open', (r) => yesNo(r['is_open'])),
                RecordColumn(
                  'Opens',
                  (r) => _clock(r['opens_at']),
                  sortBy: (r) => shortTime(r['opens_at']).nullIfBlank,
                ),
                RecordColumn(
                  'Closes',
                  (r) => _clock(r['closes_at']),
                  sortBy: (r) => shortTime(r['closes_at']).nullIfBlank,
                ),
                RecordColumn(
                  'Lunch',
                  (r) => r['lunch_start'] == null ? '' : '${_clock(r['lunch_start'])} to ${_clock(r['lunch_end'])}',
                  sortBy: (r) => shortTime(r['lunch_start']).nullIfBlank,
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
                  lockedNote: 'Each day has its own row. Edit that day instead.',
                  numericChoice: true,
                  choices: _weekdays,
                ),
                const FieldSpec('is_open', 'Open on this day', kind: FieldKind.flag),
                // A closed day has no hours, so they are asked only for an open one.
                const FieldSpec('opens_at', 'Opens', kind: FieldKind.time, shownWhen: ('is_open', true)),
                const FieldSpec('closes_at', 'Closes', kind: FieldKind.time, shownWhen: ('is_open', true)),
                const FieldSpec(
                  'lunch_start',
                  'Lunch starts (optional)',
                  kind: FieldKind.time,
                  shownWhen: ('is_open', true),
                ),
                const FieldSpec(
                  'lunch_end',
                  'Lunch ends (optional)',
                  kind: FieldKind.time,
                  shownWhen: ('is_open', true),
                ),
              ],
            ),
          ),
          KeyedSubtree(
            key: _at['Holidays and closures'],
            child: RecordSection(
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
                RecordColumn('Date', (r) => _date(r['exception_date']), sortBy: (r) => '${r['exception_date']}'),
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
                  sortBy: (r) => shortTime(r['opens_at']).nullIfBlank,
                ),
                RecordColumn('Reason', (r) => '${r['reason']}'),
              ],
              fields: () => [
                const FieldSpec('exception_date', 'Date', kind: FieldKind.date, required: true),
                const FieldSpec('exception_type', 'Type', kind: FieldKind.choice, required: true, choices: _types),
                FieldSpec(
                  'service_id',
                  'Applies to',
                  kind: FieldKind.choice,
                  emptyChoice: 'Whole RHU',
                  choices: choicesFrom('services', 'service_id'),
                  helper: 'Whole RHU, or one service. Service suspended needs the service.',
                ),
                // Hours only mean something for Special hours, so they appear only then.
                const FieldSpec(
                  'opens_at',
                  'Opens',
                  kind: FieldKind.time,
                  shownWhen: ('exception_type', 'special_hours'),
                ),
                const FieldSpec(
                  'closes_at',
                  'Closes',
                  kind: FieldKind.time,
                  shownWhen: ('exception_type', 'special_hours'),
                ),
                const FieldSpec('reason', 'Reason', required: true, kind: FieldKind.multiline),
              ],
            ),
          ),
          KeyedSubtree(
            key: _at['Changes on one date'],
            child: RecordSection(
              source: src,
              title: 'Changes on one date',
              table: 'slot_overrides',
              keyColumns: const ['slot_id', 'slot_date'],
              orderBy: const ['slot_date'],
              addLabel: 'Close or change a slot',
              canDelete: true,
              note:
                  'Close one slot, or change its places, on one date. For a whole morning or day, add Special hours '
                  'or a closure under Holidays and closures instead.',
              emptyText: 'No changes. Every slot runs as scheduled.',
              onChanged: _changed,
              warnBeforeSave: rescheduleWarningFor(src, 'slot_overrides'),
              deleteNote: _unmarkNote,
              itemName: (r) => 'the change on ${_date(r['slot_date'])} (${_slotName(r['slot_id'])})',
              check: _checkSlotChange,
              columns: [
                RecordColumn('Slot', (r) => _slotName(r['slot_id'])),
                RecordColumn('Date', (r) => _date(r['slot_date']), sortBy: (r) => '${r['slot_date']}'),
                RecordColumn('Slot is', (r) => r['is_open'] == true ? 'Open' : 'Closed'),
                RecordColumn(
                  'Online places',
                  (r) => r['is_open'] != true
                      ? '—'
                      : r['online_capacity'] == null
                      ? 'Usual'
                      : '${r['online_capacity']}',
                ),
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
                  lockedNote: 'For another slot or date, delete this change and add a new one.',
                  helper: 'Each slot shows its service, day and time. In a long list, type part of one to narrow it.',
                  choices: [for (final s in lookups!['schedule_slots']!) ('${s['id']}', _slotName(s['id']))],
                ),
                const FieldSpec(
                  'slot_date',
                  'Date',
                  kind: FieldKind.date,
                  required: true,
                  lockedWhenEditing: true,
                  lockedNote: 'For another slot or date, delete this change and add a new one.',
                ),
                const FieldSpec('is_open', 'Slot stays open on this date', kind: FieldKind.flag),
                const FieldSpec(
                  'online_capacity',
                  'Online places on this date',
                  kind: FieldKind.integer,
                  min: 1,
                  max: 999,
                  helper: 'Leave empty to keep the usual places.',
                  // A closed slot has no places to change.
                  shownWhen: ('is_open', true),
                ),
                const FieldSpec('reason', 'Reason', required: true, kind: FieldKind.multiline),
              ],
            ),
          ),
          KeyedSubtree(
            key: _at['Weekly schedules'],
            child: RecordSection(
              key: ValueKey('schedules-$_schedulesVersion'),
              source: src,
              title: 'Weekly schedules',
              table: 'service_schedules',
              keyColumns: const ['id'],
              orderBy: const ['service_id', 'weekday', 'starts_at'],
              addLabel: 'Add a schedule',
              canDelete: true,
              deleteNote:
                  'Its slots are deleted with it. If any slot has bookings, nothing is deleted: untick Active instead.',
              lead: _undoLine(),
              note: 'The days and hours each service runs. Add one day, then More, Copy to days.',
              initialForAdd: () => {'is_active': true, 'effective_from': rhuDateText()},
              onChanged: _reloadAll,
              warnBeforeSave: rescheduleWarningFor(src, 'service_schedules'),
              // One "More" menu, so the table keeps its columns in view on a laptop.
              extraActions: (r, reload) => [
                RowMenu(
                  tooltip: 'More for ${_scheduleName(r['id'])}',
                  items: [
                    (Icons.content_copy, 'Copy to days', () => _copyToDays(r, reload)),
                    (Icons.view_agenda_outlined, 'Make slots', () => _makeSlots(r, reload)),
                  ],
                ),
              ],
              itemName: (r) => _scheduleName(r['id']),
              check: (v, _) =>
                  _endsAfterStarts(v) ??
                  (v['effective_to'] != null && '${v['effective_to']}'.compareTo('${v['effective_from']}') < 0
                      ? ('effective_to', 'Effective until cannot be before Effective from')
                      : null),
              columns: [
                RecordColumn('Service', (r) => nameIn(lookups!['services']!, 'service_id', r['service_id'])),
                RecordColumn('Day', (r) => _day(r['weekday']), sortBy: (r) => r['weekday']),
                RecordColumn('From', (r) => _clock(r['starts_at']), sortBy: (r) => shortTime(r['starts_at'])),
                RecordColumn('To', (r) => _clock(r['ends_at']), sortBy: (r) => shortTime(r['ends_at'])),
                RecordColumn('Walk-ins a day', (r) => '${r['walk_in_capacity']}'),
                RecordColumn(
                  'Effective',
                  (r) =>
                      '${_date(r['effective_from'])}${r['effective_to'] == null ? '' : ' to ${_date(r['effective_to'])}'}',
                  sortBy: (r) => '${r['effective_from']}',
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
          ),
          KeyedSubtree(
            key: _at['Online time slots'],
            child: RecordSection(
              key: ValueKey('slots-$_slotsVersion'),
              source: src,
              title: 'Online time slots',
              table: 'schedule_slots',
              keyColumns: const ['id'],
              orderBy: const ['schedule_id', 'starts_at'],
              addLabel: 'Add a slot',
              canDelete: true,
              deleteNote: 'A slot that has bookings cannot be deleted: untick Active instead.',
              foldsAs: 'slots',
              note: 'The times patients can book, with online places per date. To make many: More, Make slots.',
              initialForAdd: () => {'is_active': true},
              onChanged: _reloadAll,
              warnBeforeSave: rescheduleWarningFor(src, 'schedule_slots'),
              emptyText: 'No slots yet. Add a weekly schedule first, then its slots.',
              itemName: (r) => 'the ${_clock(r['starts_at'])} to ${_clock(r['ends_at'])} slot',
              check: _checkSlot,
              columns: [
                RecordColumn('Schedule', (r) => _scheduleName(r['schedule_id'])),
                RecordColumn('From', (r) => _clock(r['starts_at']), sortBy: (r) => shortTime(r['starts_at'])),
                RecordColumn('To', (r) => _clock(r['ends_at']), sortBy: (r) => shortTime(r['ends_at'])),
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
                  lockedNote: 'To put a slot on another schedule, delete it and add a new one there.',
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
          ),
        ],
      ],
    );
  }
}

/// "Go to: RHU hours · Holidays and closures · …" at the top of the page, since it has six cards.
class _JumpLinks extends StatelessWidget {
  const _JumpLinks({required this.names, required this.onPick});

  final List<String> names;
  final void Function(String name) onPick;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Paragraph('Go to:', style: Theme.of(context).textTheme.bodyLarge),
        for (final name in names) TextButton(onPressed: () => onPick(name), child: Text(name)),
      ],
    ),
  );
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
    between: ('appointment_date', today, null),
    orderBy: const ['appointment_date', 'starts_at'],
  );
  return [
    for (final r in rows)
      if ('${r['appointment_date']}'.compareTo(today) >= 0) r,
  ];
}

/// True when nobody has phoned the patient about this booking's Please reschedule yet. Admin home counts these.
bool notCalledYet(DbRow booking) => booking['reschedule_called_at'] == null;

/// The bookings a schedule change affected, so the admin sees what a closure did. The patient picks a new time
/// on My appointments and the desk sees the mark at check-in; the admin can only note that the patient was
/// phoned (Mark called), so Admin home stops listing it. Hidden when there are none.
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

  /// The booking whose call is being saved; every Mark called waits until it is done.
  Object? _saving;

  /// Why the last Mark called did not save. It stays in the card until the next one.
  String? _error;

  Future<void> _markCalled(DbRow b) async {
    setState(() {
      _saving = b['id'];
      _error = null;
    });
    try {
      await widget.source.rpc('record_reschedule_call', {'p_appointment_id': b['id']});
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Marked called: ${_patient(b['patient_id'])}.')));
      }
    } on AdminException catch (e) {
      if (mounted) setState(() => _error = 'Not saved. ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _error = notSavedOffline);
    }
    await _load();
    if (mounted) setState(() => _saving = null);
  }

  /// "Called 5 Dec, 9:12 AM", or the Mark called button.
  Widget _called(DbRow b) {
    final at = DateTime.tryParse('${b['reschedule_called_at'] ?? ''}')?.toLocal();
    if (at != null) return Text('Called ${Fmt.date(at)}, ${Fmt.time(at)}');
    if (_saving == b['id']) return const SavingLine();
    return Tooltip(
      message: 'Mark that ${_patient(b['patient_id'])} was phoned',
      child: OutlinedButton(onPressed: _saving == null ? () => _markCalled(b) : null, child: const Text('Mark called')),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Mark called ends here after the rpc; the admin may have left the page by then.
    if (!mounted) return;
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

  /// The number to call: the guardian's when the record has one (a child's own number may be the child's
  /// phone or the same as the guardian's), else the patient's own. No SMS is sent, so a call is how a patient
  /// who does not open My appointments hears about it.
  String _contact(Object? id) {
    final p = _patients[id];
    final guardian = '${p?['guardian_contact_number'] ?? ''}'.trim();
    if (guardian.isNotEmpty) return '$guardian (guardian)';
    final own = '${p?['contact_number'] ?? ''}'.trim();
    return own.isEmpty ? '—' : own;
  }

  /// The patient's name as a link to their record on Patient records.
  Widget _patientLink(Object? id) {
    final p = _patients[id];
    if (p == null) return Text(_patient(id));
    return Tooltip(
      message: 'Open the record of ${p['first_name']} ${p['last_name']}',
      child: TextButton(
        style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 40)),
        onPressed: () => context.go(patientRecordLink(p['patient_no'], from: Routes.adminSchedules)),
        child: Text(_patient(id)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return PageError('The bookings to reschedule could not be loaded.', onRetry: _load);
    final list = _bookings;
    if (list == null || list.isEmpty) return const SizedBox.shrink();
    final muted = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SectionCard(
      title: switch (list.where(notCalledYet).length) {
        0 => 'Bookings to reschedule (${list.length}, all called)',
        final n when n == list.length => 'Bookings to reschedule (${list.length})',
        final n => 'Bookings to reschedule (${list.length}, $n not called yet)',
      },
      children: [
        Text(
          'These bookings fall on a slot, day or service that was closed or changed. The patient sees '
          'Please reschedule on My appointments and picks a new time; the front desk sees it at check-in. '
          'No SMS is sent: call those who may not check, like older patients, then Mark called. A booking '
          'leaves this list when the patient picks a new time.',
          style: muted,
        ),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!)],
        const SizedBox(height: 12),
        // The same table look as the other sections of this page, and as wide as the card.
        LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: box.maxWidth),
              child: DataTable(
                columnSpacing: 28,
                horizontalMargin: 16,
                columns: const [
                  DataColumn(label: Text('Date')),
                  DataColumn(label: Text('Time')),
                  DataColumn(label: Text('Service')),
                  DataColumn(label: Text('Patient')),
                  DataColumn(label: Text('Contact')),
                  DataColumn(label: Text('Called')),
                  DataColumn(label: Text('Why'), columnWidth: IntrinsicColumnWidth(flex: 1)),
                ],
                rows: [
                  for (final b in list)
                    DataRow(
                      cells: [
                        DataCell(Text(_date(b['appointment_date']))),
                        DataCell(Text(_clock(b['starts_at']))),
                        DataCell(Text(nameIn(widget.services, 'service_id', b['service_id']))),
                        DataCell(_patientLink(b['patient_id'])),
                        DataCell(Text(_contact(b['patient_id']))),
                        DataCell(_called(b)),
                        DataCell(Text('${b['needs_reschedule_reason'] ?? 'Schedule changed by the RHU'}')),
                      ],
                    ),
                ],
              ),
            ),
          ),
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

extension on String {
  /// Null for an empty time, so rows without one sort last.
  String? get nullIfBlank => isEmpty ? null : this;
}
