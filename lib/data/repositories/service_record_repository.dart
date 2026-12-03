import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/service_record.dart';
import '../models/station_queue.dart' show QueueActionException;
import 'run_action.dart';
import 'service_record_source.dart';

/// The real "Serving a patient" data, from Supabase (Fig. 12). Clinical tables are read and written
/// under row level security (health staff of the visit; diagnosis only with `can_enter_diagnosis`);
/// route changes go through the `public` wrapper functions. The rules live in the database.
class SupabaseServiceRecordSource implements ServiceRecordSource {
  SupabaseServiceRecordSource(this._client);

  final SupabaseClient _client;

  static const notAuthor = 'Only the person who saved this record can change it. Ask the RHU admin.';

  @override
  bool get isSample => false;

  @override
  Future<ServiceRecord> record(int visitId, String stationId) => runAction(() async {
    final station = await _client
        .from('stations')
        .select('station_id, name, station_kind')
        .eq('station_id', stationId)
        .maybeSingle();
    if (station == null) throw const QueueActionException('This station does not exist.');
    final v = await _client
        .from('visits')
        .select(
          'id, status, queue_label, age_years, sex, priority_groups(label), ref_barangay(barangay_name), '
          'patients(first_name, last_name)',
        )
        .eq('id', visitId)
        .maybeSingle();
    if (v == null) throw const QueueActionException('This visit was not found, or your account cannot open it.');

    final steps = await _client
        .from('queue_entries')
        .select('id, station_id, step_order, status, status_reason, stations(name)')
        .eq('visit_id', visitId)
        .order('step_order', ascending: true)
        .order('id', ascending: true);
    final services = await _client
        .from('visit_services')
        .select('service_id, status, services(name, requires_diagnosis)')
        .eq('visit_id', visitId)
        .neq('status', 'cancelled')
        .order('sequence', ascending: true);

    // Row level security returns no row (not an error) to front desk and admin.
    final vitals = await _client.from('vital_signs').select().eq('visit_id', visitId).maybeSingle();
    final assessment = await _client.from('philhealth_assessments').select().eq('visit_id', visitId).maybeSingle();
    final consultation = await _client
        .from('consultations')
        .select('medicine_prescribed, consultation_diagnoses(morbidity_id, is_primary)')
        .eq('visit_id', visitId)
        .maybeSingle();
    final dispensing = await _client.from('dispensings').select('is_dispensed').eq('visit_id', visitId).maybeSingle();

    final patient = v['patients'] as Map?;
    final name = [patient?['first_name'], patient?['last_name']].where((p) => p != null && '$p'.isNotEmpty).join(' ');
    final diagnoses = (consultation?['consultation_diagnoses'] as List?) ?? const [];
    return ServiceRecord(
      visit: ServiceVisit(
        visitId: (v['id'] as num).toInt(),
        status: v['status'] as String,
        stationId: station['station_id'] as String,
        stationName: station['name'] as String,
        stationKind: StationKind.fromDb(station['station_kind'] as String?),
        queueLabel: v['queue_label'] as String?,
        patientName: name.isEmpty ? null : name,
        ageYears: (v['age_years'] as num?)?.toInt(),
        sex: v['sex'] as String?,
        barangay: (v['ref_barangay'] as Map?)?['barangay_name'] as String?,
        priorityLabel: (v['priority_groups'] as Map?)?['label'] as String?,
        route: [
          for (final r in steps)
            RouteStep(
              entryId: (r['id'] as num).toInt(),
              stationId: r['station_id'] as String,
              stationName: ((r['stations'] as Map?)?['name'] as String?) ?? r['station_id'] as String,
              stepOrder: (r['step_order'] as num).toInt(),
              status: r['status'] as String,
              statusReason: r['status_reason'] as String?,
            ),
        ],
        services: [
          for (final r in services)
            VisitService(
              serviceId: r['service_id'] as String,
              name: ((r['services'] as Map?)?['name'] as String?) ?? r['service_id'] as String,
              requiresDiagnosis: (r['services'] as Map?)?['requires_diagnosis'] == true,
            ),
        ],
      ),
      vitals: vitals == null
          ? null
          : VitalSigns(
              systolic: _int(vitals['bp1_systolic']),
              diastolic: _int(vitals['bp1_diastolic']),
              temperatureC: _num(vitals['temperature_c']),
              pulse: _int(vitals['heart_rate']),
              respiratoryRate: _int(vitals['respiratory_rate']),
              weightKg: _num(vitals['weight_kg']),
              heightCm: _num(vitals['height_cm']),
            ),
      assessment: assessment == null
          ? null
          : AssessmentRecord(
              membership: Membership.fromDb(assessment['membership_found'] as String?),
              verified: assessment['is_verified'] == true,
              assessmentDone: assessment['health_assessment_done'] == true,
              photoConsent: assessment['photo_consent_given'] as bool?,
            ),
      consultation: consultation == null
          ? null
          : ConsultationRecord(
              medicinePrescribed: consultation['medicine_prescribed'] as bool?,
              diagnosisId: diagnoses.where((d) => d['is_primary'] == true).firstOrNull?['morbidity_id'] as String?,
            ),
      medicineGiven: dispensing?['is_dispensed'] as bool?,
    );
  });

  static int? _int(Object? v) => (v as num?)?.toInt();
  static double? _num(Object? v) => v == null ? null : double.tryParse('$v');

  @override
  Future<List<DiagnosisCategory>> diagnosisCategories() => runAction(() async {
    final rows = await _client
        .from('ref_morbidity_fhsis42')
        .select('morbidity_id, disease_condition')
        .eq('is_active', true)
        .order('disease_condition', ascending: true);
    return [
      for (final r in rows) DiagnosisCategory(id: r['morbidity_id'] as String, name: r['disease_condition'] as String),
    ];
  });

  @override
  Future<List<ServiceOption>> services() => runAction(() async {
    final rows = await _client
        .from('services')
        .select('service_id, name, queue_prefix')
        .eq('is_active', true)
        .order('queue_prefix', ascending: true);
    return [
      for (final r in rows)
        ServiceOption(
          serviceId: r['service_id'] as String,
          letter: (r['queue_prefix'] as String?) ?? '',
          name: r['name'] as String,
        ),
    ];
  });

  /// Adds the row, or changes it with the reason. Row level security lets only the author change
  /// a record; for anyone else the update touches no row, so that is said in plain words.
  Future<int> _save(String table, String match, Object matchValue, Map<String, Object?> values, String? reason) async {
    final existing = await _client.from(table).select('id').eq(match, matchValue).maybeSingle();
    if (existing == null) {
      final added = await _client.from(table).insert({match: matchValue, ...values}).select('id').single();
      return (added['id'] as num).toInt();
    }
    final changed = await _client
        .from(table)
        .update({...values, 'correction_reason': reason})
        .eq('id', existing['id'] as Object)
        .select('id');
    if (changed.isEmpty) throw const QueueActionException(notAuthor);
    return (existing['id'] as num).toInt();
  }

  @override
  Future<void> saveVitals(int visitId, VitalSigns vitals, {String? correctionReason}) => runAction(
    () => _save('vital_signs', 'visit_id', visitId, {
      'bp1_systolic': vitals.systolic,
      'bp1_diastolic': vitals.diastolic,
      'temperature_c': vitals.temperatureC,
      'heart_rate': vitals.pulse,
      'respiratory_rate': vitals.respiratoryRate,
      'weight_kg': vitals.weightKg,
      'height_cm': vitals.heightCm,
    }, correctionReason),
  );

  @override
  Future<void> saveAssessment(int visitId, AssessmentRecord record, {String? correctionReason}) => runAction(
    () => _save('philhealth_assessments', 'visit_id', visitId, {
      'membership_found': record.membership.dbValue,
      'is_verified': record.verified,
      'health_assessment_done': record.assessmentDone,
      'photo_consent_given': record.photoConsent,
    }, correctionReason),
  );

  @override
  Future<void> saveConsultation(int visitId, ConsultationRecord record, {String? correctionReason}) =>
      runAction(() async {
        // The consultation row first, then its one primary diagnosis category.
        final saved = await _client
            .from('consultations')
            .select('id, medicine_prescribed')
            .eq('visit_id', visitId)
            .maybeSingle();
        final int consultationId;
        if (saved == null) {
          final added = await _client
              .from('consultations')
              .insert({'visit_id': visitId, 'medicine_prescribed': record.medicinePrescribed})
              .select('id')
              .single();
          consultationId = (added['id'] as num).toInt();
        } else {
          consultationId = (saved['id'] as num).toInt();
          if (saved['medicine_prescribed'] != record.medicinePrescribed) {
            final changed = await _client
                .from('consultations')
                .update({'medicine_prescribed': record.medicinePrescribed, 'correction_reason': correctionReason})
                .eq('id', consultationId)
                .select('id');
            if (changed.isEmpty) throw const QueueActionException(notAuthor);
          }
        }
        final diagnosis = record.diagnosisId;
        if (diagnosis == null) return;
        final primary = await _client
            .from('consultation_diagnoses')
            .select('id, morbidity_id')
            .eq('consultation_id', consultationId)
            .eq('is_primary', true)
            .maybeSingle();
        if (primary == null) {
          await _client.from('consultation_diagnoses').insert({
            'consultation_id': consultationId,
            'morbidity_id': diagnosis,
            'is_primary': true,
          });
        } else if (primary['morbidity_id'] != diagnosis) {
          final changed = await _client
              .from('consultation_diagnoses')
              .update({'morbidity_id': diagnosis, 'correction_reason': correctionReason})
              .eq('id', primary['id'] as Object)
              .select('id');
          if (changed.isEmpty) throw const QueueActionException(notAuthor);
        }
      });

  @override
  Future<void> saveMedicineGiven(int visitId, bool given, {String? correctionReason}) =>
      runAction(() => _save('dispensings', 'visit_id', visitId, {'is_dispensed': given}, correctionReason));

  @override
  Future<void> addService(int visitId, String serviceId) =>
      runAction(() => _client.rpc('add_visit_service', params: {'p_visit_id': visitId, 'p_service_id': serviceId}));

  @override
  Future<void> refer(int visitId, {required String facility, required String reason}) => runAction(
    () => _client.rpc(
      'refer_patient',
      params: {'p_visit_id': visitId, 'p_facility': facility.trim(), 'p_reason': reason.trim()},
    ),
  );

  @override
  Future<void> finishStep(int entryId) =>
      runAction(() => _client.rpc('complete_step', params: {'p_entry_id': entryId}));
}
