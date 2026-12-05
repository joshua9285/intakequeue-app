import '../../../core/utils/formatting.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/record_editor.dart';
import 'schedules_screen.dart' show rhuDateText;

/// Before a schedule change is saved: which upcoming bookings will the database mark Please reschedule?
///
/// The database decides this itself after every save (private.booking_problem in
/// supabase/migrations/20261204000000_queue_and_booking_gaps.sql). This file asks the same questions about the
/// one row being saved, so the admin sees "3 bookings on 6 Dec 2026 will be marked" before saving, not after.
/// Deleting the row later takes the marks away again, unless something else still blocks the booking.

/// The bookings in [bookings] (upcoming, booked, not marked yet) that saving [v] into [table] would mark.
/// [slots] and [schedules] are the schedule_slots and service_schedules rows, to find each booking's slot.
List<DbRow> bookingsMarkedBy(
  String table,
  DbRow v, {
  required List<DbRow> bookings,
  List<DbRow> slots = const [],
  List<DbRow> schedules = const [],
}) {
  DbRow? slotOf(DbRow b) => slots.where((s) => '${s['id']}' == '${b['slot_id']}').firstOrNull;
  DbRow? scheduleOf(DbRow? slot) =>
      slot == null ? null : schedules.where((s) => '${s['id']}' == '${slot['schedule_id']}').firstOrNull;
  bool after(String date, Object? limit) => limit != null && date.compareTo('$limit') > 0;
  bool before(String date, Object? limit) => limit != null && date.compareTo('$limit') < 0;
  // 1 = Monday ... 7 = Sunday, the same numbers the weekday columns use.
  String weekdayOf(String date) => '${DateTime.parse(date).weekday}';

  bool marks(DbRow b) {
    final date = '${b['appointment_date']}';
    final slot = slotOf(b);
    switch (table) {
      case 'calendar_exceptions':
        if (date != '${v['exception_date']}') return false;
        if (v['service_id'] != null && '${v['service_id']}' != '${b['service_id']}') return false;
        if (v['exception_type'] != 'special_hours') return true;
        // Special hours only touch the slots that fall outside them.
        final starts = minutesOf(slot?['starts_at'] ?? b['starts_at']), ends = minutesOf(slot?['ends_at']);
        final opens = minutesOf(v['opens_at']), closes = minutesOf(v['closes_at']);
        return (starts != null && opens != null && starts < opens) || (ends != null && closes != null && ends > closes);
      case 'slot_overrides':
        if ('${b['slot_id']}' != '${v['slot_id']}' || date != '${v['slot_date']}') return false;
        if (v['is_open'] != true) return true;
        return _beyond(b, v['online_capacity']);
      case 'schedule_slots':
        if (v['id'] == null || '${b['slot_id']}' != '${v['id']}') return false;
        return v['is_active'] != true ||
            minutesOf(v['starts_at']) != minutesOf(b['starts_at']) ||
            _beyond(b, v['online_capacity']);
      case 'service_schedules':
        final schedule = scheduleOf(slot);
        if (v['id'] == null || schedule == null || '${schedule['id']}' != '${v['id']}') return false;
        return v['is_active'] != true ||
            '${v['service_id']}' != '${b['service_id']}' ||
            '${v['weekday']}' != weekdayOf(date) ||
            before(date, v['effective_from']) ||
            after(date, v['effective_to']);
      case 'services':
        return v['is_active'] != true && '${b['service_id']}' == '${v['service_id']}';
      case 'rhu_hours':
        return v['is_open'] != true && '${v['weekday']}' == weekdayOf(date);
    }
    return false;
  }

  return [
    for (final b in bookings)
      if (marks(b)) b,
  ];
}

/// A booking whose place in the slot is past a smaller number of online places.
bool _beyond(DbRow booking, Object? places) {
  final position = booking['slot_position'] as num?;
  return places is num && position != null && position > places;
}

/// "3 upcoming bookings from 6 Dec 2026 to 13 Dec 2026 will be marked Please reschedule. …", or null for none.
String? rescheduleWarning(List<DbRow> marked) {
  if (marked.isEmpty) return null;
  final dates = {for (final b in marked) '${b['appointment_date']}'}.toList()..sort();
  String day(String d) => Fmt.date(DateTime.parse(d));
  final when = dates.length == 1 ? 'on ${day(dates.first)}' : 'from ${day(dates.first)} to ${day(dates.last)}';
  final one = marked.length == 1;
  return '${marked.length} upcoming ${one ? 'booking' : 'bookings'} $when will be marked Please reschedule. '
      '${one ? 'The patient sees' : 'Each patient sees'} it on My appointments and picks a new time. '
      'No SMS is sent.';
}

/// A [SaveWarning] for a form on [table]: reads the upcoming bookings and says which this save would mark.
SaveWarning rescheduleWarningFor(AdminSource source, String table) =>
    (values) => rescheduleWarningForAll(source, table, [values]);

/// The same for several rows saved at once, like one day's hours copied to other days. Each booking is
/// counted once.
Future<String?> rescheduleWarningForAll(AdminSource source, String table, List<DbRow> rows) async {
  final today = rhuDateText();
  final bookings = [
    // From today on only: past bookings never matter here, and a long history must not fill the read.
    for (final b in await source.rows(
      'appointments',
      equals: const {'status': 'booked'},
      between: ('appointment_date', today, null),
    ))
      if (b['needs_reschedule'] != true && '${b['appointment_date']}'.compareTo(today) >= 0) b,
  ];
  if (bookings.isEmpty) return null;
  final needsSlots = table != 'services' && table != 'rhu_hours';
  final slots = needsSlots ? await source.rows('schedule_slots') : const <DbRow>[];
  final schedules = table == 'service_schedules' ? await source.rows('service_schedules') : const <DbRow>[];
  final marked = <DbRow>{
    for (final v in rows) ...bookingsMarkedBy(table, v, bookings: bookings, slots: slots, schedules: schedules),
  };
  return rescheduleWarning(marked.toList());
}
