import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/new_account.dart';
import '../models/patient_portal.dart';
import 'patient_repository.dart';

/// Written by Jane for J5 and J7; Daniel reviews.
///
/// Where the patient's own pages get their data and send their changes: Home, Book, My appointments,
/// Family and Account. Same idea as `MyQueueSource`: the screens only talk to this interface.
/// [SupabasePatientPortalSource] is the real one; `SamplePatientPortalSource` is made-up data for demos and tests.
/// Every method works under RLS, so a patient only ever reads and changes their own login's people and bookings.
abstract class PatientPortalSource {
  /// True while the data is made up. The pages then say "Sample data".
  bool get isSample;

  /// The account holder first, then family members.
  Future<List<Person>> family();
  Future<List<Barangay>> barangays();
  Future<BookingCatalog> catalog();

  /// Open time slots of a service on a date, with seats left (`get_slot_availability`).
  Future<List<SlotOption>> slots(String serviceId, DateTime date);

  /// Books online. Throws [PortalException] with the reason when the database refuses.
  Future<AppointmentItem> book({
    required Person person,
    required String serviceId,
    required String purposeCode,
    required SlotOption slot,
    required DateTime date,
    String? details,
  });

  /// Newest first.
  Future<List<AppointmentItem>> appointments();
  Future<void> cancel(AppointmentItem appointment);

  /// Moves a booked appointment. The reference number stays; a new date gives a new queue number.
  Future<void> reschedule(AppointmentItem appointment, {required SlotOption slot, required DateTime date});

  /// Adds a dependent under this login. The account holder consents for them (RA 10173).
  Future<Person> addFamilyMember(Map<String, dynamic> details, {required String consentBy});
  Future<void> updatePerson(int id, Map<String, dynamic> details);

  /// Visits of the account holder and family, newest first.
  Future<List<PastVisit>> pastVisits();

  /// Data Privacy Act requests made under this login, newest first.
  Future<List<PrivacyRequest>> privacyRequests();

  /// Sends a request for [person]. The RHU admin verifies identity before anything is done.
  Future<void> submitPrivacyRequest({
    required Person person,
    required String type,
    String? note,
    required Person holder,
  });

  Future<AccountInfo> account();
  Future<void> updateLogin({String? username, String? mobileNumber});

  /// Changes the password after checking the current one, so a borrowed, unlocked browser cannot take over the account.
  /// Throws [PortalException] with a plain message when the current password is wrong.
  Future<void> changePassword({required String currentPassword, required String newPassword});

  /// True while the RHU has an open outage and works on paper (the patient site then says so).
  Future<bool> workingOnPaper();
}

/// Reads and writes the signed-in patient's own rows in Supabase.
class SupabasePatientPortalSource implements PatientPortalSource {
  SupabasePatientPortalSource(this._client) : _patients = PatientRepository(_client);

  final SupabaseClient _client;
  final PatientRepository _patients;

  @override
  bool get isSample => false;

  List<Map<String, dynamic>> _rows(Object? data) => List<Map<String, dynamic>>.from(data as List);

  /// Turns database and network errors into a sentence the patient can act on.
  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PortalException {
      rethrow;
    } on PostgrestException catch (e) {
      throw PortalException(_friendly(e));
    } on AuthException catch (e) {
      throw PortalException(e.message);
    } catch (_) {
      throw const PortalException('Something went wrong. Check your internet connection and try again.');
    }
  }

  static String _friendly(PostgrestException e) {
    final text = '${e.message} ${e.details ?? ''}';
    if (text.contains('appointments_one_active_per_service_day')) {
      return 'This person already has a booking for that service on that day.';
    }
    if (text.contains('appointments_one_per_place') || text.contains('full')) {
      return 'That time slot was just filled. Please choose another one.';
    }
    if (text.contains('visits_one_per_day')) return 'This person already has a visit that day.';
    if (text.contains('user_profiles_username_key')) return 'That username is already taken.';
    if (text.contains('user_profiles_mobile_key')) return 'That mobile number is already used by another login.';
    // The database words its own rule errors for patients ("That time has already passed", ...).
    // Anything else is technical text (a constraint or column name) that would mean nothing to them.
    final technical = RegExp(
      'violates|constraint|permission denied|row-level security|column|relation |function |JSON',
    );
    final ownWords = const {'P0001', 'P0002', '23514', '42501'}.contains(e.code) && !technical.hasMatch(e.message);
    return ownWords ? e.message : 'Something went wrong. Refresh the page and try again.';
  }

  @override
  Future<List<Person>> family() => _run(() async {
    final data = await _client.from('patients').select().isFilter('archived_at', null).order('id', ascending: true);
    final rows = _rows(data);
    final ids = {for (final r in rows) r['id']};
    // The same person registered twice and linked by the RHU shows once, under the record that was kept.
    final people = [
      for (final r in rows)
        if (!ids.contains(r['merged_into_patient_id'])) Person.fromRow(r),
    ];
    people.sort((a, b) => a.isHolder == b.isHolder ? a.id.compareTo(b.id) : (a.isHolder ? -1 : 1));
    return people;
  });

  @override
  Future<List<Barangay>> barangays() => _run(_patients.barangays);

  @override
  Future<BookingCatalog> catalog() => _run(() async {
    final services = _rows(
      await _client
          .from('services')
          .select(
            'service_id, name, description, schedule_note, is_urgent, urgent_message, min_age_years, max_age_years',
          )
          .eq('is_active', true)
          .eq('is_online_bookable', true)
          .order('sort_order', ascending: true),
    );
    final purposes = _rows(
      await _client
          .from('visit_purposes')
          .select('purpose_code, label, service_id, asks_details, is_urgent')
          .eq('is_active', true)
          .order('sort_order', ascending: true),
    );
    final hours = _rows(await _client.from('rhu_hours').select('weekday, is_open'));
    final today = rhuToday();
    final closures = _rows(
      await _client
          .from('calendar_exceptions')
          .select('exception_date')
          .inFilter('exception_type', ['holiday', 'closed'])
          .isFilter('service_id', null)
          .gte('exception_date', BookingCatalog.dateKey(today)),
    );
    // Patients cannot read system_settings under RLS (staff only), so this stays empty for them.
    // The booking page then uses BookingCatalog.defaultWindowDays and the database still enforces the real one.
    final setting = _rows(
      await _client.from('system_settings').select('setting_value').eq('setting_key', 'booking_window_days'),
    );
    final window = setting.isEmpty ? null : int.tryParse('${setting.first['setting_value']}');
    return BookingCatalog(
      services: [
        for (final s in services)
          BookableService(
            id: s['service_id'] as String,
            name: s['name'] as String,
            description: s['description'] as String?,
            scheduleNote: s['schedule_note'] as String?,
            isUrgent: s['is_urgent'] == true,
            urgentMessage: s['urgent_message'] as String?,
            minAge: (s['min_age_years'] as num?)?.toInt(),
            maxAge: (s['max_age_years'] as num?)?.toInt(),
          ),
      ],
      purposes: [
        for (final p in purposes)
          VisitPurpose(
            code: p['purpose_code'] as String,
            label: p['label'] as String,
            serviceId: p['service_id'] as String?,
            asksDetails: p['asks_details'] == true,
            isUrgent: p['is_urgent'] == true,
          ),
      ],
      windowDays: window ?? BookingCatalog.defaultWindowDays,
      closedWeekdays: {
        for (final h in hours)
          if (h['is_open'] == false) (h['weekday'] as num).toInt(),
      },
      closedDates: {for (final c in closures) '${c['exception_date']}'},
    );
  });

  @override
  Future<List<SlotOption>> slots(String serviceId, DateTime date) => _run(() async {
    final data = await _client.rpc(
      'get_slot_availability',
      params: {'p_service_id': serviceId, 'p_date': BookingCatalog.dateKey(date)},
    );
    return [for (final r in _rows(data)) SlotOption.fromRow(r)];
  });

  static const _appointmentColumns =
      'id, reference_no, patient_id, service_id, appointment_date, starts_at, status, queue_label, '
      'needs_reschedule, needs_reschedule_reason, is_urgent, service:services(name)';

  @override
  Future<AppointmentItem> book({
    required Person person,
    required String serviceId,
    required String purposeCode,
    required SlotOption slot,
    required DateTime date,
    String? details,
  }) => _run(() async {
    final row = await _client
        .from('appointments')
        .insert({
          'patient_id': person.id,
          'service_id': serviceId,
          'slot_id': slot.slotId,
          'appointment_date': BookingCatalog.dateKey(date),
          'purpose_code': purposeCode,
          if ((details ?? '').trim().isNotEmpty) 'reason_for_consultation': details!.trim(),
        })
        .select(_appointmentColumns)
        .single();
    return AppointmentItem.fromRow(row, personName: person.firstName);
  });

  @override
  Future<List<AppointmentItem>> appointments() => _run(() async {
    // Every record, also a linked one: its bookings stay in the list.
    final names = {
      for (final r in _rows(await _client.from('patients').select('id, first_name')))
        (r['id'] as num).toInt(): '${r['first_name'] ?? ''}',
    };
    final data = await _client
        .from('appointments')
        .select(_appointmentColumns)
        .order('appointment_date', ascending: false)
        .order('starts_at', ascending: true);
    return [
      for (final r in _rows(data))
        AppointmentItem.fromRow(r, personName: names[(r['patient_id'] as num).toInt()] ?? ''),
    ];
  });

  @override
  Future<void> cancel(AppointmentItem appointment) => _run(() async {
    await _client
        .from('appointments')
        .update({'status': 'cancelled', 'cancellation_reason': 'Cancelled by the patient online'})
        .eq('id', appointment.id);
  });

  @override
  Future<void> reschedule(AppointmentItem appointment, {required SlotOption slot, required DateTime date}) =>
      _run(() async {
        await _client
            .from('appointments')
            .update({'slot_id': slot.slotId, 'appointment_date': BookingCatalog.dateKey(date)})
            .eq('id', appointment.id);
      });

  @override
  Future<Person> addFamilyMember(Map<String, dynamic> details, {required String consentBy}) => _run(() async {
    final row = await _client
        .from('patients')
        .insert({...details, 'account_user_id': _client.auth.currentUser!.id, 'registration_channel': 'online'})
        .select()
        .single();
    final person = Person.fromRow(row);
    // The account holder consents for the member. If this fails the member exists without consent and cannot book.
    await grantPrivacyConsent(_client, person.id, consentBy: consentBy, isGuardian: true);
    return person;
  });

  @override
  Future<void> updatePerson(int id, Map<String, dynamic> details) => _run(() async {
    await _client.from('patients').update(details).eq('id', id);
  });

  @override
  Future<List<PastVisit>> pastVisits() => _run(() async {
    final data = await _client
        .from('visits')
        .select(
          'id, visit_date, status, queue_label, patients(first_name, last_name), service:services!initial_service_id(name)',
        )
        .order('visit_date', ascending: false)
        .limit(100);
    return [for (final r in _rows(data)) PastVisit.fromRow(r)];
  });

  @override
  Future<List<PrivacyRequest>> privacyRequests() => _run(() async {
    final data = await _client
        .from('data_privacy_requests')
        .select('id, request_type, status, requested_at, notes, patients(first_name, last_name)')
        .order('requested_at', ascending: false);
    return [for (final r in _rows(data)) PrivacyRequest.fromRow(r)];
  });

  @override
  Future<void> submitPrivacyRequest({
    required Person person,
    required String type,
    String? note,
    required Person holder,
  }) => _run(() async {
    await _client.from('data_privacy_requests').insert({
      'patient_id': person.id,
      'request_type': type,
      'requested_by': _client.auth.currentUser!.id,
      'requested_by_name': holder.fullName,
      'requested_by_relationship': person.isHolder ? 'Self' : 'Parent or guardian',
      if ((note ?? '').trim().isNotEmpty) 'notes': note!.trim(),
    });
  });

  @override
  Future<AccountInfo> account() => _run(() async {
    final user = _client.auth.currentUser!;
    final rows = _rows(await _client.from('user_profiles').select('username, mobile_number').eq('user_id', user.id));
    return AccountInfo(
      email: user.email ?? '',
      username: rows.isEmpty ? null : rows.first['username'] as String?,
      mobileNumber: rows.isEmpty ? null : rows.first['mobile_number'] as String?,
    );
  });

  @override
  Future<void> updateLogin({String? username, String? mobileNumber}) => _run(() async {
    final mobile = (mobileNumber ?? '').trim();
    await _client.rpc(
      'update_my_login',
      params: {'p_username': (username ?? '').trim(), 'p_mobile_number': mobile.isEmpty ? null : toLoginMobile(mobile)},
    );
  });

  @override
  Future<bool> workingOnPaper() async => (await _client.rpc('rhu_working_on_paper')) == true;

  @override
  Future<void> changePassword({required String currentPassword, required String newPassword}) => _run(() async {
    final email = _client.auth.currentUser?.email;
    if (email == null) throw const PortalException('Please log in again.');
    // Check the current password by signing in with it again (same person, so the session simply renews).
    try {
      await _client.auth.signInWithPassword(email: email, password: currentPassword);
    } on AuthException catch (e) {
      if (e.statusCode == '429') {
        throw const PortalException('Too many tries. Please wait a few minutes and try again.');
      }
      throw const PortalException('Your current password is not correct.');
    }
    await _client.auth.updateUser(UserAttributes(password: newPassword));
  });
}
