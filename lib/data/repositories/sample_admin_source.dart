import 'admin_repository.dart';

/// Made-up admin data in memory, for tests and previews. Nothing reaches the database.
class SampleAdminSource implements AdminSource {
  SampleAdminSource({Map<String, List<DbRow>>? tables}) : _tables = tables ?? _sample();

  final Map<String, List<DbRow>> _tables;

  @override
  bool get isSample => true;

  @override
  String? get userId => 'sample-admin';

  /// Calls made through [rpc], so tests can check them.
  final calls = <(String, DbRow)>[];

  @override
  Future<void> rpc(String name, DbRow params) async {
    calls.add((name, params));
    // The one call whose result a screen shows right away: the booking is marked called, as the database does.
    if (name == 'record_reschedule_call') {
      for (final a in _tables['appointments'] ?? const <DbRow>[]) {
        if (a['id'] == params['p_appointment_id']) {
          a['reschedule_called_at'] = DateTime.now().toUtc().toIso8601String();
          a['reschedule_called_by'] = userId;
        }
      }
    }
  }

  @override
  Future<List<DbRow>> rows(
    String table, {
    List<String> orderBy = const [],
    bool descending = false,
    int? limit,
    DbRow equals = const {},
    (String, List<Object>)? oneOf,
    (List<String>, String)? search,
    (String, Object?, Object?)? between,
  }) async {
    // Dates and timestamps are ISO text here, so comparing the text compares the moments.
    bool inRange(DbRow r) {
      if (between == null) return true;
      final (column, from, to) = between;
      final v = '${r[column]}';
      return (from == null || v.compareTo('$from') >= 0) && (to == null || v.compareTo('$to') < 0);
    }

    var list = [
      for (final r in _tables[table] ?? const <DbRow>[])
        if (inRange(r) &&
            equals.entries.every((e) => r[e.key] == e.value) &&
            (oneOf == null || oneOf.$2.contains(r[oneOf.$1])) &&
            (search == null ||
                searchWords(search.$2)
                    .every((w) => search.$1.any((c) => '${r[c] ?? ''}'.toLowerCase().contains(w.toLowerCase())))))
          DbRow.from(r),
    ];
    for (final c in orderBy.reversed) {
      list.sort((a, b) => Comparable.compare(a[c] as Comparable, b[c] as Comparable));
    }
    if (descending) list = list.reversed.toList();
    return limit == null || list.length <= limit ? list : list.sublist(0, limit);
  }

  @override
  Future<void> insert(String table, DbRow values) async => (_tables[table] ??= []).add(DbRow.from(values));

  /// The next free number id of [table], as the database would give it.
  int _nextId(String table) =>
      1 + (_tables[table] ?? const <DbRow>[]).map((r) => r['id']).whereType<int>().fold(0, (a, b) => a > b ? a : b);

  @override
  Future<DbRow> insertReturning(String table, DbRow values) async {
    final row = DbRow.from(values);
    row.putIfAbsent('id', () => _nextId(table));
    (_tables[table] ??= []).add(row);
    return DbRow.from(row);
  }

  @override
  Future<void> insertAll(String table, List<DbRow> values) async {
    for (final v in values) {
      final row = DbRow.from(v);
      row.putIfAbsent('id', () => _nextId(table));
      (_tables[table] ??= []).add(row);
    }
  }

  @override
  Future<void> update(String table, DbRow key, DbRow values) async {
    final row = _find(table, key);
    if (row == null) throw const AdminException('Nothing was changed.');
    row.addAll(values);
  }

  @override
  Future<void> delete(String table, DbRow key) async {
    final row = _find(table, key);
    if (row == null) throw const AdminException('Nothing was deleted. Reload the page; it may be gone already.');
    // As in the database: a schedule takes its slots with it, and a slot with bookings stays.
    final slots = switch (table) {
      'schedule_slots' => [row],
      'service_schedules' => [
        for (final s in _tables['schedule_slots'] ?? const <DbRow>[])
          if (s['schedule_id'] == row['id']) s,
      ],
      _ => const <DbRow>[],
    };
    final booked = (_tables['appointments'] ?? const <DbRow>[]).any((a) => slots.any((s) => s['id'] == a['slot_id']));
    if (booked) throw AdminException(explainWrite('23503', 'violates constraint "appointments_slot_id_fkey"'));
    _tables['schedule_slots']?.removeWhere(slots.contains);
    _tables['slot_overrides']?.removeWhere((o) => slots.any((s) => s['id'] == o['slot_id']));
    _tables[table]!.remove(row);
  }

  /// Always the same made-up password, so tests can look for it.
  @override
  Future<String> temporaryPassword(int patientId) async {
    final p = _find('patients', {'id': patientId});
    if (p == null || p['account_user_id'] == null || p['relationship_to_holder'] != 'self') {
      throw const AdminException('This patient has no account of their own to log in with.');
    }
    calls.add(('patient-password', {'patient_id': patientId}));
    return 'samplepw2468';
  }

  DbRow? _find(String table, DbRow key) {
    for (final r in _tables[table] ?? const <DbRow>[]) {
      if (key.entries.every((e) => r[e.key] == e.value)) return r;
    }
    return null;
  }
}

Map<String, List<DbRow>> _sample() => {
  'stations': [
    _station('ST1', 'Vital Signs', 'vital_signs', 1),
    _station('ST2', 'Assessment', 'assessment', 2),
    _station('ST3', 'Consultation', 'consultation', 3),
    _station('ST4', 'Pharmacy', 'pharmacy', 4),
  ],
  'services': [
    _service('SV01', 'General Consultation', 'A', 1),
    _service('SV02', 'Prenatal Care', 'B', 2),
    _service('SV03', 'Immunization', 'C', 3),
  ],
  'service_stations': [
    for (final s in ['SV01', 'SV02', 'SV03'])
      for (final (i, st) in ['ST1', 'ST2', 'ST3', 'ST4'].indexed)
        {'service_id': s, 'station_id': st, 'step_order': i + 1, 'is_optional': st == 'ST4', 'expected_minutes': null},
  ],
  'rhu_hours': [
    for (var d = 1; d <= 7; d++)
      {
        'weekday': d,
        'is_open': d <= 5,
        'opens_at': d <= 5 ? '08:00:00' : null,
        'closes_at': d <= 5 ? '17:00:00' : null,
        'lunch_start': d <= 5 ? '12:00:00' : null,
        'lunch_end': d <= 5 ? '13:00:00' : null,
      },
  ],
  'service_schedules': [
    {
      'id': 1,
      'service_id': 'SV01',
      'weekday': 1,
      'starts_at': '08:00:00',
      'ends_at': '16:00:00',
      'walk_in_capacity': 20,
      'effective_from': '2026-01-05',
      'effective_to': null,
      'is_active': true,
    },
  ],
  'schedule_slots': [
    {
      'id': 1,
      'schedule_id': 1,
      'starts_at': '08:00:00',
      'ends_at': '09:00:00',
      'online_capacity': 6,
      'is_active': true,
    },
    {
      'id': 2,
      'schedule_id': 1,
      'starts_at': '09:00:00',
      'ends_at': '10:00:00',
      'online_capacity': 6,
      'is_active': true,
    },
  ],
  'slot_overrides': <DbRow>[],
  'calendar_exceptions': <DbRow>[],
  'priority_groups': [
    {
      'priority_group_code': 'senior',
      'label': 'Senior citizen',
      'min_age_years': 60,
      'max_age_years': null,
      'status': 'to_confirm',
      'is_active': true,
    },
    {
      'priority_group_code': 'pwd',
      'label': 'Person with disability',
      'min_age_years': null,
      'max_age_years': null,
      'status': 'to_confirm',
      'is_active': true,
    },
    {
      'priority_group_code': 'pregnant',
      'label': 'Pregnant',
      'min_age_years': null,
      'max_age_years': null,
      'status': 'to_confirm',
      'is_active': true,
    },
  ],
  'ref_morbidity_fhsis42': [
    {
      'morbidity_id': 'M01',
      'fhsis_no': 1,
      'disease_condition': 'Acute respiratory infection',
      'icd10_code': null,
      'is_active': true,
    },
    {'morbidity_id': 'M02', 'fhsis_no': 2, 'disease_condition': 'Dengue', 'icd10_code': null, 'is_active': true},
  ],
  'ref_barangay': [
    {
      'psgc10': '0403415001',
      'barangay_name': 'Zone 1',
      'is_poblacion': true,
      'is_outside_luisiana': false,
      'sort_order': 1,
      'is_active': true,
    },
    {
      'psgc10': '0403415002',
      'barangay_name': 'San Jose',
      'is_poblacion': false,
      'is_outside_luisiana': false,
      'sort_order': 2,
      'is_active': true,
    },
  ],
  'visit_purposes': [
    {
      'purpose_code': 'checkup',
      'label': 'Check-up',
      'service_id': 'SV01',
      'asks_details': false,
      'is_urgent': false,
      'sort_order': 1,
      'is_active': true,
    },
  ],
  'patients': [
    _patient(1, 'P-0001', 'Sample', 'Juan', 'Cruz', '2015-04-02', '0403415001'),
    _patient(2, 'P-0002', 'Sample', 'Juan', 'Cruz', '2015-04-02', '0403415002'),
    {
      ..._patient(3, 'P-0003', 'Sample', 'Ana', 'Reyes', '1988-09-14', '0403415001'),
      'account_user_id': 'u-ana',
      'relationship_to_holder': 'self',
    },
  ],
  'visits': [
    {'id': 1, 'patient_id': 1, 'initial_service_id': 'SV01', 'visit_date': '2026-11-20', 'status': 'completed'},
    {'id': 2, 'patient_id': 2, 'initial_service_id': 'SV03', 'visit_date': '2026-11-27', 'status': 'completed'},
    // Today, for Admin home. Made-up numbers on records that belong to no patient of the sample.
    ..._todayVisits(),
  ],
  'queue_entries': _todayQueue(),
  'patient_duplicate_flags': [
    {'id': 1, 'patient_id': 1, 'possible_match_id': 2, 'status': 'open', 'detected_at': '2026-11-28T02:00:00Z'},
  ],
  'data_privacy_requests': [
    {
      'id': 1,
      'patient_id': 3,
      'request_type': 'withdraw_consent',
      'status': 'received',
      'requested_by_name': 'Sample Reyes',
      'requested_by_relationship': 'Self',
      'requested_at': '2026-11-30T03:00:00Z',
    },
    {
      'id': 2,
      'patient_id': 2,
      'request_type': 'erase_data',
      'status': 'identity_verified',
      'requested_by_name': 'Sample Cruz',
      'requested_by_relationship': 'Parent',
      'requested_at': '2026-12-01T05:00:00Z',
      'notes': 'Identity checked: PhilHealth ID.',
    },
  ],
  'audit_logs': [
    {
      'id': 1,
      'occurred_at': '2026-12-01T01:30:00Z',
      'actor_user_id': 'sample-admin',
      'actor_role': 'admin',
      'action': 'update',
      'table_name': 'system_settings',
      'record_id': 'booking_window_days',
      'patient_id': null,
      'changed_fields': ['setting_value'],
      'reason': null,
      'is_clinical': false,
    },
    {
      'id': 2,
      'occurred_at': '2026-12-01T02:10:00Z',
      'actor_user_id': 'u-doc',
      'actor_role': 'health_staff',
      'action': 'insert',
      'table_name': 'consultations',
      'record_id': '7',
      'patient_id': 3,
      'changed_fields': null,
      'reason': null,
      'is_clinical': true,
    },
  ],
  'audit_log_values': [
    {
      'audit_log_id': 1,
      'old_values': {'setting_value': 30},
      'new_values': {'setting_value': 45},
    },
  ],
  'staff_profiles': [
    _staff('sample-admin', 'Sample Admin', 'Administrative officer', 'admin', 'approved', '2026-11-01T00:00:00Z'),
    _staff('u-doc', 'Sample Doctor', 'Municipal health officer', 'health_staff', 'approved', '2026-11-02T00:00:00Z'),
    _staff('u-desk', 'Sample Clerk', 'Front desk clerk', 'front_desk', 'approved', '2026-11-03T00:00:00Z'),
    _staff('u-old', 'Sample Midwife', 'Midwife', 'health_staff', 'approved', '2026-11-04T00:00:00Z'),
    _staff('u-new', 'Sample Nurse', 'Public health nurse', null, 'pending', '2026-12-01T00:00:00Z'),
    _staff('u-rej', 'Sample Aide', 'Barangay health worker', null, 'rejected', '2026-11-25T00:00:00Z'),
  ],
  'user_profiles': [
    _login('sample-admin', 'sample.admin'),
    _login('u-doc', 'sample.doctor'),
    _login('u-desk', 'sample.clerk'),
    _login('u-old', 'sample.midwife', active: false),
    _login('u-new', 'sample.nurse'),
    _login('u-rej', 'sample.aide'),
  ],
  'staff_station_assignments': [
    {'id': 1, 'staff_id': 'u-doc', 'station_id': 'ST3', 'ended_at': null},
  ],
  // Two upcoming bookings marked Please reschedule; a past one and a cancelled one that need nothing.
  'appointments': [
    _booking(1, 3, 'SV01', 2, '08:00:00', reschedule: 'No doctor that morning'),
    _booking(2, 1, 'SV03', 5, '09:00:00', reschedule: 'Schedule changed by the RHU'),
    _booking(3, 2, 'SV01', -3, '08:00:00', reschedule: 'Holiday'),
    _booking(4, 2, 'SV01', 4, '10:00:00', status: 'cancelled', reschedule: 'Holiday'),
    // Next Monday, the day of its weekly schedule, so it is a booking no schedule change has touched yet.
    _booking(5, 1, 'SV01', _daysToMonday(), '08:00:00'),
  ],
  'simulated_datasets': [
    {
      'id': 1,
      'name': 'Sample weeks 2026',
      'kind': 'weekly_counts',
      'row_count': 52,
      'is_active': true,
      'uploaded_at': '2026-11-15T00:00:00Z',
    },
  ],
  'simulated_weekly_counts': <DbRow>[],
  'system_settings': [
    // The same five as supabase/samples/1_setup.sql. Whether a diagnosis is needed is set per service.
    _setting('booking_window_days', 30, 'How many days ahead a patient may book.'),
    _setting('late_grace_minutes', 15, 'Minutes a late patient still keeps the booked place.'),
    _setting('no_show_cutoff_minutes', 30, 'Minutes after the slot start when a booking counts as a no-show.'),
    _setting('recall_limit', 3, 'How many times a patient is recalled before being skipped.'),
    _setting('small_count_threshold', 0, 'Report counts below this number are hidden; 0 hides nothing.'),
  ],
};

/// Philippine clock time as the database writes it.
String _phStamp(DateTime ph) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${ph.year}-${two(ph.month)}-${two(ph.day)}T${two(ph.hour)}:${two(ph.minute)}:${two(ph.second)}+08:00';
}

/// A moment [minutesAgo] minutes back, but never before today began (Philippine time), so the sample stays on today.
String _todayStamp(int minutesAgo) {
  final ph = DateTime.now().toUtc().add(const Duration(hours: 8));
  final midnight = DateTime.utc(ph.year, ph.month, ph.day);
  final at = ph.subtract(Duration(minutes: minutesAgo));
  return _phStamp(at.isBefore(midnight) ? midnight.add(const Duration(minutes: 1)) : at);
}

List<DbRow> _todayVisits() {
  final today = _phStamp(DateTime.now().toUtc().add(const Duration(hours: 8))).substring(0, 10);
  return [
    {'id': 101, 'patient_id': 91, 'initial_service_id': 'SV01', 'visit_date': today, 'status': 'completed'},
    {'id': 102, 'patient_id': 92, 'initial_service_id': 'SV01', 'visit_date': today, 'status': 'active'},
    {'id': 103, 'patient_id': 93, 'initial_service_id': 'SV02', 'visit_date': today, 'status': 'active'},
    {'id': 104, 'patient_id': 94, 'initial_service_id': 'SV03', 'visit_date': today, 'status': 'cancelled'},
  ];
}

List<DbRow> _todayQueue() => [
  {'id': 201, 'visit_id': 102, 'station_id': 'ST1', 'status': 'waiting', 'original_queued_at': _todayStamp(18)},
  {'id': 202, 'visit_id': 103, 'station_id': 'ST3', 'status': 'waiting', 'original_queued_at': _todayStamp(7)},
  {'id': 203, 'visit_id': 101, 'station_id': 'ST2', 'status': 'in_service', 'original_queued_at': _todayStamp(30)},
];

DbRow _station(String id, String name, String kind, int order) => {
  'station_id': id,
  'name': name,
  'station_kind': kind,
  'step_order': order,
  'status': 'to_confirm',
  'expected_service_minutes': null,
  'servers': 1,
  'is_active': true,
  'is_paused': false,
};

DbRow _service(String id, String name, String prefix, int order) => {
  'service_id': id,
  'name': name,
  'description': null,
  'queue_prefix': prefix,
  'status': 'to_confirm',
  'min_age_years': null,
  'max_age_years': null,
  'is_online_bookable': true,
  'requires_diagnosis': id == 'SV01',
  'is_urgent': false,
  'urgent_message': null,
  'sort_order': order,
  'is_active': true,
};

DbRow _setting(String key, Object value, String description) => {
  'setting_key': key,
  'setting_value': value,
  'description': description,
  'status': 'to_confirm',
};

/// Days from today (Philippine time) to the next Monday, 1 to 7.
int _daysToMonday() {
  final today = DateTime.now().toUtc().add(const Duration(hours: 8)).weekday;
  return 8 - today;
}

/// A date [days] from today in Philippine time, as YYYY-MM-DD, so the sample bookings never go stale.
String _inDays(int days) {
  final t = DateTime.now().toUtc().add(Duration(hours: 8, days: days));
  return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
}

DbRow _booking(
  int id,
  int patient,
  String service,
  int days,
  String startsAt, {
  String status = 'booked',
  String? reschedule,
}) => {
  'id': id,
  'reference_no': 'IQ-${(100 + id).toString().padLeft(6, '0')}',
  'patient_id': patient,
  'service_id': service,
  'slot_id': 1,
  'appointment_date': _inDays(days),
  'starts_at': startsAt,
  'status': status,
  'needs_reschedule': reschedule != null,
  'needs_reschedule_reason': reschedule,
};

DbRow _patient(int id, String no, String note, String first, String last, String born, String barangay) => {
  'id': id,
  'patient_no': no,
  'first_name': first,
  'middle_name': null,
  'last_name': last,
  'suffix': null,
  'birthdate': born,
  'sex': 'M',
  'contact_number': '0900 000 0000',
  'barangay_psgc10': barangay,
  'guardian_name': null,
  'merged_into_patient_id': null,
  'anonymized_at': null,
};

DbRow _staff(String id, String name, String position, String? role, String status, String created) => {
  'user_id': id,
  'full_name': name,
  'requested_position': position,
  'role': role,
  'approval_status': status,
  'can_enter_diagnosis': role == 'health_staff',
  'created_at': created,
};

DbRow _login(String id, String username, {bool active = true}) => {
  'user_id': id,
  'username': username,
  'is_active': active,
  'deactivated_at': active ? null : '2026-11-20T00:00:00Z',
  'deactivation_reason': active ? null : 'Moved to another RHU',
};
