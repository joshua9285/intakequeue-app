import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/desk.dart';
import '../models/patient_portal.dart';
import '../models/queue_fix.dart';
import '../models/station_queue.dart';
import 'desk_source.dart';
import 'patient_portal_repository.dart';
import 'patient_repository.dart';
import 'run_action.dart';

/// The real front desk data, from Supabase. Reads and writes tables under RLS (front desk and
/// admin only) and calls the `public` wrapper functions; the rules live in the database.
class SupabaseDeskSource extends DeskSource {
  SupabaseDeskSource(this._client);

  final SupabaseClient _client;
  RealtimeChannel? _channel;
  StreamController<void>? _changes;

  /// Today's date at the RHU (Philippine time), as `yyyy-mm-dd`.
  static String get _today => BookingCatalog.dateKey(rhuToday());

  @override
  bool get isSample => false;

  @override
  Future<List<DeskPatient>> findPatients(String name, {DateTime? birthdate}) => runAction(() async {
    var query = _client
        .from('patients')
        .select(DeskPatient.columns)
        .isFilter('archived_at', null)
        .isFilter('merged_into_patient_id', null);
    // Commas, brackets and wildcards would break the filter.
    final words = [
      for (final w in name.trim().toLowerCase().split(RegExp(r'\s+')))
        if (w.replaceAll(RegExp(r'[,()%*]'), '') case final clean when clean.isNotEmpty) clean,
    ];
    if (words.isEmpty) return <DeskPatient>[];
    // The server matches the first word; the other words are checked here.
    final first = words.first;
    query = query.or('first_name.ilike.%$first%,last_name.ilike.%$first%,patient_no.ilike.%$first%');
    if (birthdate != null) query = query.eq('birthdate', birthdate.toIso8601String().substring(0, 10));
    final rows = await query.order('last_name', ascending: true).order('first_name', ascending: true).limit(100);
    final found = [for (final r in rows) DeskPatient.fromRow(r)].where((p) {
      final hay = '${p.firstName} ${p.lastName} ${p.patientNo}'.toLowerCase();
      return words.skip(1).every(hay.contains);
    });
    return found.take(20).toList();
  });

  @override
  Future<DeskPatient> addPatient(NewPatient patient, {String channel = 'front_desk'}) => runAction(() async {
    final row = await _client.from('patients').insert(patient.toRow(channel)).select(DeskPatient.columns).single();
    return DeskPatient.fromRow(row);
  });

  @override
  Future<void> recordConsent(
    int patientId, {
    required String grantedBy,
    required bool isGuardian,
    String channel = 'front_desk',
  }) => runAction(() async {
    final notices = await _client
        .from('consent_notices')
        .select('id')
        .eq('consent_type', 'data_privacy')
        .eq('language', 'en')
        .isFilter('effective_to', null)
        .order('effective_from', ascending: false)
        .limit(1);
    await _client.from('patient_consents').insert({
      'patient_id': patientId,
      'notice_id': notices.isEmpty ? null : notices.first['id'],
      'consent_type': 'data_privacy',
      'is_granted': true,
      'granted_by_name': grantedBy,
      'granted_by_relationship': isGuardian ? 'guardian' : 'self',
      'channel': channel,
      'interviewer_staff_id': _client.auth.currentUser?.id,
    });
  });

  @override
  Future<void> saveCards(int patientId, CardDetails cards) =>
      runAction(() => _client.from('patients').update(cards.toRow()).eq('id', patientId));

  @override
  Future<List<PriorityGroup>> priorityGroups() => runAction(() async {
    final rows = await _client
        .from('priority_groups')
        .select('priority_group_code, label, min_age_years')
        .eq('is_active', true)
        .order('min_age_years', ascending: true, nullsFirst: false)
        .order('label', ascending: true);
    return [
      for (final r in rows)
        PriorityGroup(
          code: r['priority_group_code'] as String,
          label: r['label'] as String,
          minAge: (r['min_age_years'] as num?)?.toInt(),
        ),
    ];
  });

  @override
  Future<List<Barangay>> barangays() => runAction(PatientRepository(_client).barangays);

  @override
  Stream<void> changes() {
    return (_changes ??= StreamController<void>.broadcast(
      onListen: () {
        var channel = _client.channel('front-desk');
        for (final table in ['appointments', 'visits', 'service_disruptions']) {
          channel = channel.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => _changes?.add(null),
          );
        }
        _channel = channel.subscribe();
      },
      onCancel: () {
        final channel = _channel;
        if (channel != null) _client.removeChannel(channel);
        _channel = null;
      },
    )).stream;
  }

  @override
  Future<List<DeskBooking>> todaysBookings() => runAction(() async {
    final rows = await _client
        .from('appointments')
        .select(DeskBooking.columns)
        .eq('appointment_date', _today)
        .order('starts_at', ascending: true)
        .order('reference_no', ascending: true);
    return [for (final r in rows) DeskBooking.fromRow(r)];
  });

  @override
  Future<DeskCounts> todaysCounts() => runAction(() async {
    final rows = await _client
        .from('visits')
        .select('status, queue_entries(status)')
        .eq('visit_date', _today)
        .neq('status', 'cancelled');
    bool inQueue(Map<String, dynamic> v) =>
        v['status'] == 'active' &&
        (v['queue_entries'] as List).any((e) => const {'waiting', 'called', 'in_service'}.contains(e['status']));
    return DeskCounts(
      checkedIn: rows.length,
      waiting: rows.where(inQueue).length,
      completed: rows.where((v) => v['status'] == 'completed').length,
    );
  });

  /// The patient pages' catalog and slots, with their messages kept.
  Future<T> _portal<T>(Future<T> Function(SupabasePatientPortalSource portal) action) => runAction(() async {
    try {
      return await action(SupabasePatientPortalSource(_client));
    } on PortalException catch (e) {
      throw QueueActionException(e.message);
    }
  });

  @override
  Future<BookingCatalog> catalog() => _portal((portal) => portal.catalog());

  @override
  Future<List<SlotOption>> slots(String serviceId, DateTime date) => _portal((portal) => portal.slots(serviceId, date));

  @override
  Future<DeskBooking> book({
    required int patientId,
    required String serviceId,
    required String purposeCode,
    required int slotId,
    required DateTime date,
  }) => runAction(() async {
    final row = await _client
        .from('appointments')
        .insert({
          'patient_id': patientId,
          'service_id': serviceId,
          'slot_id': slotId,
          'appointment_date': BookingCatalog.dateKey(date),
          'purpose_code': purposeCode,
          'booking_channel': 'front_desk',
        })
        .select(DeskBooking.columns)
        .single();
    return DeskBooking.fromRow(row);
  });

  @override
  Future<DeskBooking?> findBooking(String referenceNo) => runAction(() async {
    final row = await _client
        .from('appointments')
        .select(DeskBooking.columns)
        .eq('reference_no', DeskSource.normaliseReference(referenceNo))
        .maybeSingle();
    return row == null ? null : DeskBooking.fromRow(row);
  });

  @override
  Future<DeskPatient> patient(int id) => runAction(() async {
    final row = await _client.from('patients').select(DeskPatient.columns).eq('id', id).single();
    return DeskPatient.fromRow(row);
  });

  @override
  Future<IssuedNumber> checkIn(int appointmentId, {String? priority}) => runAction(() async {
    final visit = await _client.rpc(
      'check_in_appointment',
      params: {'p_appointment_id': appointmentId, 'p_priority_group': priority},
    );
    return _issued(visit as Map<String, dynamic>);
  });

  /// The number a new visit got, and the station it waits at first.
  Future<IssuedNumber> _issued(Map<String, dynamic> visit) async {
    final id = (visit['id'] as num).toInt();
    final first = await _client
        .from('queue_entries')
        .select('station:stations(name)')
        .eq('visit_id', id)
        .eq('status', 'waiting')
        .order('step_order', ascending: true)
        .limit(1)
        .maybeSingle();
    return IssuedNumber(
      visitId: id,
      queueLabel: visit['queue_label'] as String?,
      firstStation: (first?['station'] as Map?)?['name'] as String?,
      isPriority: visit['is_priority'] == true,
    );
  }

  @override
  Future<List<DeskService>> servicesToday() => runAction(() async {
    final today = rhuToday();
    final services = await _client
        .from('services')
        .select(
          'service_id, name, queue_prefix, service_schedules(weekday, effective_from, effective_to, is_active, walk_in_capacity)',
        )
        .eq('is_active', true)
        .order('sort_order', ascending: true);
    final closures = await _client
        .from('calendar_exceptions')
        .select('service_id')
        .eq('exception_date', _today)
        .neq('exception_type', 'special_hours');
    final closed = {for (final c in closures) c['service_id'] as String?};
    bool scheduled(Map<String, dynamic> row) {
      final from = DateTime.tryParse('${row['effective_from']}');
      final to = DateTime.tryParse('${row['effective_to']}');
      return row['is_active'] == true &&
          row['walk_in_capacity'] != null &&
          row['weekday'] == today.weekday &&
          (from == null || !today.isBefore(from)) &&
          (to == null || !today.isAfter(to));
    }

    if (closed.contains(null)) return const [];
    return [
      for (final s in services)
        if (!closed.contains(s['service_id']) &&
            (s['service_schedules'] as List).cast<Map<String, dynamic>>().any(scheduled))
          DeskService(
            serviceId: s['service_id'] as String,
            name: s['name'] as String,
            letter: (s['queue_prefix'] as String?) ?? '',
          ),
    ];
  });

  @override
  Future<IssuedNumber> walkIn(int patientId, String serviceId, {String? priority, String? visitType, String? reason}) =>
      runAction(() async {
        try {
          final visit = await _client.rpc(
            'register_walk_in',
            params: {
              'p_patient_id': patientId,
              'p_service_id': serviceId,
              'p_priority_group': priority,
              'p_visit_type': visitType,
              'p_reason': (reason ?? '').trim().isEmpty ? null : reason!.trim(),
            },
          );
          return await _issued(visit as Map<String, dynamic>);
        } on PostgrestException catch (e) {
          if (e.code != '23505' || !e.message.contains('visit_services')) rethrow;
          throw QueueActionException(await _alreadyInService(patientId));
        }
      });

  /// The patient already has this service today: says which number, so the desk can tell them again.
  Future<String> _alreadyInService(int patientId) async {
    final visit = await _client
        .from('visits')
        .select('queue_label')
        .eq('patient_id', patientId)
        .eq('visit_date', _today)
        .eq('is_emergency', false)
        .neq('status', 'cancelled')
        .limit(1)
        .maybeSingle();
    final label = visit?['queue_label'] as String?;
    return label == null
        ? 'This patient is already registered for this service today.'
        : 'This patient is already registered for this service today. Their queue number is $label.';
  }

  @override
  Future<List<DeskService>> services() => runAction(() async {
    final rows = await _client
        .from('services')
        .select('service_id, name, queue_prefix')
        .eq('is_active', true)
        .order('sort_order', ascending: true);
    return [
      for (final s in rows)
        DeskService(
          serviceId: s['service_id'] as String,
          name: s['name'] as String,
          letter: (s['queue_prefix'] as String?) ?? '',
        ),
    ];
  });

  @override
  Future<CloseDayPreview> closeDayPreview() async {
    final bookings = await todaysBookings();
    final rows = await runAction(
      () => _client.from('visits').select(TodayVisit.columns).eq('visit_date', _today).eq('status', 'active'),
    );
    final visits = [for (final r in rows) TodayVisit.fromRow(r)];
    return CloseDayPreview(
      toNoShow: [
        for (final b in bookings)
          if (b.status == 'booked' && !b.needsReschedule) b,
      ],
      keptForReschedule: [
        for (final b in bookings)
          if (b.status == 'booked' && b.needsReschedule) b,
      ],
      toIncomplete: [
        for (final v in visits)
          if (!v.isEmergency) v,
      ],
      emergencies: [
        for (final v in visits)
          if (v.isEmergency) v,
      ],
      inService: [
        for (final v in visits)
          if (v.steps.any((s) => s.status == 'in_service')) v.queueLabel ?? 'Emergency',
      ],
    );
  }

  @override
  Future<int> closeDay() => runAction(() async {
    final closed = await _client.rpc('close_day', params: {'p_date': _today});
    return (closed as num).toInt();
  });

  @override
  Future<List<Outage>> outages() => runAction(() async {
    final rows = await _client
        .from('system_outages')
        .select('id, started_at, ended_at, reason')
        .order('started_at', ascending: false)
        .limit(20);
    return [for (final r in rows) Outage.fromRow(r)];
  });

  @override
  Future<Outage> recordOutage({required DateTime startedAt, required DateTime endedAt, String? reason}) =>
      runAction(() async {
        final row = await _client
            .from('system_outages')
            .insert({
              'started_at': startedAt.toUtc().toIso8601String(),
              'ended_at': endedAt.toUtc().toIso8601String(),
              'reason': (reason ?? '').trim().isEmpty ? null : reason!.trim(),
              'recorded_by': _client.auth.currentUser?.id,
            })
            .select('id, started_at, ended_at, reason')
            .single();
        return Outage.fromRow(row);
      });

  @override
  Future<List<EncodedVisit>> encodedVisits(int outageId) => runAction(() async {
    final rows = await _client
        .from('visits')
        .select(EncodedVisit.columns)
        .eq('outage_id', outageId)
        .order('arrived_at', ascending: true);
    return [for (final r in rows) EncodedVisit.fromRow(r)];
  });

  @override
  Future<EncodedVisit> encode({
    required int patientId,
    required String serviceId,
    required int outageId,
    required DateTime visitDate,
    required String paperNo,
    required DateTime arrivedAt,
    DateTime? completedAt,
  }) => runAction(() async {
    final visit = await _client.rpc(
      'encode_outage_visit',
      params: {
        'p_patient_id': patientId,
        'p_service_id': serviceId,
        'p_outage_id': outageId,
        'p_visit_date': BookingCatalog.dateKey(visitDate),
        'p_paper_queue_no': paperNo.trim(),
        'p_arrived_at': arrivedAt.toUtc().toIso8601String(),
        'p_completed_at': completedAt?.toUtc().toIso8601String(),
      },
    );
    final row = await _client
        .from('visits')
        .select(EncodedVisit.columns)
        .eq('id', (visit as Map<String, dynamic>)['id'] as Object)
        .single();
    return EncodedVisit.fromRow(row);
  });
}
