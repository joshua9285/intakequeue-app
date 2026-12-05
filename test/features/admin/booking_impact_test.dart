import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/data/repositories/admin_repository.dart';
import 'package:intakequeue_app/features/admin/schedules/booking_impact.dart';

/// Before a schedule change is saved, the admin is told which bookings it will mark Please reschedule.
void main() {
  // 2026-12-07 is a Monday.
  final slots = <DbRow>[
    {'id': 1, 'schedule_id': 1, 'starts_at': '08:00:00', 'ends_at': '09:00:00', 'online_capacity': 6},
    {'id': 2, 'schedule_id': 1, 'starts_at': '15:00:00', 'ends_at': '16:00:00', 'online_capacity': 6},
    {'id': 3, 'schedule_id': 2, 'starts_at': '08:00:00', 'ends_at': '09:00:00', 'online_capacity': 6},
  ];
  final schedules = <DbRow>[
    {'id': 1, 'service_id': 'SV01', 'weekday': 1, 'effective_from': '2026-01-05', 'is_active': true},
    {'id': 2, 'service_id': 'SV02', 'weekday': 1, 'effective_from': '2026-01-05', 'is_active': true},
  ];
  DbRow booking(int id, String date, int slot, {String service = 'SV01', int place = 1}) => {
    'id': id,
    'appointment_date': date,
    'slot_id': slot,
    'service_id': service,
    'starts_at': slot == 2 ? '15:00:00' : '08:00:00',
    'slot_position': place,
  };
  final bookings = [
    booking(1, '2026-12-07', 1),
    booking(2, '2026-12-07', 2, place: 5),
    booking(3, '2026-12-14', 1),
    booking(4, '2026-12-07', 3, service: 'SV02'),
  ];
  List<Object?> ids(String table, DbRow v) => [
    for (final b in bookingsMarkedBy(table, v, bookings: bookings, slots: slots, schedules: schedules)) b['id'],
  ];

  test('a closure marks the bookings on its date, of its service or of all', () {
    expect(ids('calendar_exceptions', {'exception_date': '2026-12-07', 'exception_type': 'holiday'}), [1, 2, 4]);
    expect(
      ids('calendar_exceptions', {'exception_date': '2026-12-07', 'exception_type': 'closed', 'service_id': 'SV02'}),
      [4],
    );
  });

  test('special hours mark only the slots outside them', () {
    expect(
      ids('calendar_exceptions', {
        'exception_date': '2026-12-07',
        'exception_type': 'special_hours',
        'opens_at': '08:00',
        'closes_at': '12:00',
      }),
      [2],
    );
  });

  test('a closed slot on one date, or fewer places, marks its bookings that date', () {
    expect(ids('slot_overrides', {'slot_id': 1, 'slot_date': '2026-12-07', 'is_open': false}), [1]);
    expect(ids('slot_overrides', {'slot_id': 2, 'slot_date': '2026-12-07', 'is_open': true, 'online_capacity': 3}), [
      2,
    ]);
    expect(ids('slot_overrides', {'slot_id': 2, 'slot_date': '2026-12-07', 'is_open': true}), isEmpty);
  });

  test('switching off a slot, a schedule or a service marks every upcoming booking of it', () {
    expect(ids('schedule_slots', {'id': 1, 'starts_at': '08:00', 'online_capacity': 6, 'is_active': false}), [1, 3]);
    expect(ids('schedule_slots', {'id': 1, 'starts_at': '08:00', 'online_capacity': 6, 'is_active': true}), isEmpty);
    expect(ids('services', {'service_id': 'SV02', 'is_active': false}), [4]);
    expect(ids('services', {'service_id': 'SV02', 'is_active': true}), isEmpty);
  });

  test('a schedule that ends earlier marks only the bookings after its last day', () {
    final ending = {...schedules.first, 'effective_to': '2026-12-10'};
    expect(ids('service_schedules', ending), [3]);
    expect(ids('service_schedules', schedules.first), isEmpty);
    expect(ids('service_schedules', {...schedules.first, 'weekday': 2}), [1, 2, 3]);
  });

  test('closing a weekday marks the bookings on that weekday', () {
    expect(ids('rhu_hours', {'weekday': 1, 'is_open': false}), [1, 2, 3, 4]);
    expect(ids('rhu_hours', {'weekday': 2, 'is_open': false}), isEmpty);
  });

  test('the warning gives the count and the dates in plain words', () {
    expect(rescheduleWarning(const []), isNull);
    expect(
      rescheduleWarning([booking(1, '2026-12-07', 1)]),
      '1 upcoming booking on 7 Dec 2026 will be marked Please reschedule. '
      'The patient sees it on My appointments and picks a new time. No SMS is sent.',
    );
    expect(
      rescheduleWarning([booking(1, '2026-12-14', 1), booking(2, '2026-12-07', 1)]),
      startsWith('2 upcoming bookings from 7 Dec 2026 to 14 Dec 2026 will be marked'),
    );
  });
}
