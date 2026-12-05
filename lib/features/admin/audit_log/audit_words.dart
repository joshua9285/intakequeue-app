import '../../../core/utils/formatting.dart';
import '../../../data/repositories/admin_repository.dart';
import '../settings/setting_rules.dart';

/// Turns what the audit log stores (table, column and code names) into words the admin can read.
/// Pure functions, so they are tested without a screen.

/// Names for the ids stored in the log.
class AuditNames {
  const AuditNames({
    this.people = const {},
    this.services = const {},
    this.stations = const {},
    this.barangays = const {},
  });

  final Map<String, String> people, services, stations, barangays;
}

const _tables = {
  'appointments': 'Appointment',
  'calendar_exceptions': 'Holiday or closure',
  'consent_notices': 'Consent notice',
  'consultation_diagnoses': 'Diagnosis',
  'consultations': 'Consultation',
  'data_privacy_requests': 'Data privacy request',
  'dispensings': 'Medicine given',
  'fhsis_2024_luisiana': 'FHSIS 2024 figure',
  'patient_consents': 'Patient consent',
  'patient_duplicate_flags': 'Possible duplicate',
  'patients': 'Patient record',
  'priority_groups': 'Priority group',
  'queue_entries': 'Queue step',
  'ref_barangay': 'Barangay',
  'ref_data_source': 'Data source',
  'ref_facility': 'Facility',
  'ref_morbidity_fhsis42': 'Diagnosis category',
  'prediction_reviews': 'Trend review',
  'report_exports': 'Report export',
  'rhu_hours': 'RHU hours of a day',
  'schedule_slots': 'Online time slot',
  'service_disruptions': 'Service delay',
  'service_schedules': 'Weekly schedule',
  'service_stations': 'Step of a route',
  'services': 'Service',
  'simulated_datasets': 'Simulated dataset',
  'simulation_parameters': 'Simulation parameter',
  'slot_overrides': 'Change to a slot on one date',
  'staff_profiles': 'Staff account',
  'staff_station_assignments': 'Staff station',
  'stations': 'Station',
  'system_settings': 'System setting',
  'user_profiles': 'User account',
  'visit_purposes': 'Visit purpose',
  'visit_services': 'Service of a visit',
  'visits': 'Visit',
  'vital_signs': 'Vital signs',
};

const _fields = {
  'age_years': 'Age',
  'atc_code': 'ATC code',
  'boundary_geojson': 'Map shape',
  'contact_number': 'Contact number',
  'fhsis_no': 'FHSIS number',
  'icd10_code': 'ICD-10 code',
  'identity_verified_at': 'Identity verified on',
  'identity_verified_by': 'Identity verified by',
  'initial_service_id': 'Service',
  'interviewer_staff_id': 'Interviewed by',
  'is_pwd': 'Person with disability',
  'line_at': 'Place in line from',
  'merged_into_patient_id': 'Linked to patient ID',
  'must_change_password': 'Must set a new password',
  'philhealth_no': 'PhilHealth number',
  'possible_match_id': 'Possible match (patient ID)',
  'pwd_id_no': 'PWD ID number',
  'relationship_to_holder': 'Relationship to the account holder',
  'served_by': 'Served by',
  'service_id': 'Service',
  'staff_id': 'Staff member',
  'station_id': 'Station',
  'user_id': 'Account',
};

/// Fields that store a code, so "received" is shown as "Received". Text a person typed is left as typed.
bool _isCode(String field) =>
    field == 'status' ||
    field == 'role' ||
    field == 'kind' ||
    field == 'civil_status' ||
    field == 'relationship_to_holder' ||
    RegExp(r'_(status|type|channel|source|kind|membership)$').hasMatch(field);

String _sentence(String code) {
  final t = code.replaceAll('_', ' ').trim();
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

/// `data_privacy_requests` -> "Data privacy request".
String tableWords(Object? table) => _tables['$table'] ?? _sentence('$table');

/// `completed_at` -> "Completed at", `patient_no` -> "Patient number".
String fieldWords(String field) {
  final known = _fields[field];
  if (known != null) return known;
  if (field.endsWith('psgc10')) return 'Barangay';
  var f = field.startsWith('is_') ? field.substring(3) : field;
  if (f.endsWith('_no')) f = '${f}_number'.replaceFirst('_no_number', '_number');
  if (f.endsWith('_id')) f = '${f.substring(0, f.length - 3)} ID';
  return f == 'id' ? 'ID' : _sentence(f);
}

/// The tables of the clinical entries health staff make, from the audit trigger's list (integrity_rules.sql).
const _clinical = [
  'service_encounters',
  'vital_signs',
  'pedia_measurements',
  'patient_health_profiles',
  'patient_menstrual_histories',
  'patient_pregnancy_histories',
  'patient_immunizations',
  'philhealth_assessments',
  'ncd_assessments',
  'physical_exams',
  'physical_exam_findings',
  'consultations',
  'consultation_diagnoses',
  'referrals',
  'dispensings',
  'patient_medical_history',
  'patient_medications',
];

/// The Where filter of the audit log: the pages of the staff site, by their menu names, and the tables each one
/// changes. A dozen choices the admin knows from the menu, instead of every table by its own name.
const auditAreas = <(String, List<String>)>[
  ('Patient records', ['patients', 'patient_consents']),
  ('Possible duplicates', ['patient_duplicate_flags']),
  ('Data privacy requests', ['data_privacy_requests']),
  ('Appointments', ['appointments']),
  ('Queue and visits', ['visits', 'visit_services', 'queue_entries', 'service_disruptions']),
  ('Clinical entries (health staff)', _clinical),
  ('Staff accounts', ['staff_profiles', 'staff_station_assignments', 'user_profiles']),
  ('Services and routes', ['services', 'service_stations']),
  ('Stations', ['stations']),
  (
    'Schedules and slots',
    ['service_schedules', 'schedule_slots', 'slot_overrides', 'rhu_hours', 'calendar_exceptions'],
  ),
  ('Lists', ['priority_groups', 'ref_morbidity_fhsis42', 'ref_barangay', 'visit_purposes']),
  ('Settings', ['system_settings', 'consent_notices']),
  ('Simulated datasets', ['simulated_datasets', 'simulation_parameters']),
  ('Reports and reference figures', ['report_exports', 'prediction_reviews', 'fhsis_2024_luisiana', 'ref_data_source', 'ref_facility']),
];

/// "#2" for a numbered record, the words of a code, nothing for an account's long id.

/// The record named after the table, in the words the admin pages use: "Booking window" for a setting,
/// "General Consultation" for SV01. Internal numbers and ids say nothing to the admin, so they are left out;
/// the screen adds the patient number when there is one.
String recordWords(Object? id, {Object? table, AuditNames names = const AuditNames()}) {
  if (id == null || _uuid.hasMatch('$id')) return '';
  final t = '$id';
  if (int.tryParse(t) != null) return '';
  final named = switch ('$table') {
    'system_settings' => settingTitle(t),
    'services' => names.services[t],
    'stations' => names.stations[t],
    'ref_barangay' => names.barangays[t],
    _ => null,
  };
  return ': ${named ?? (t.contains('_') ? _sentence(t) : t)}';
}

final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);
final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _stamp = RegExp(r'^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}');
final _clock = RegExp(r'^\d{2}:\d{2}:\d{2}');
const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// One stored value in words. Null and empty values read "Empty".
String valueWords(String field, Object? value, [AuditNames names = const AuditNames()]) {
  if (_empty(value)) return 'Empty';
  if (field == 'boundary_geojson') return 'Map shape (not shown)';
  if (value is bool) return value ? 'Yes' : 'No';
  if (value is List) return value.map((v) => valueWords(field, v, names)).join(', ');
  if (value is Map) {
    if (value['redacted'] == true) return 'Redacted';
    return [for (final e in value.entries) '${fieldWords('${e.key}')}: ${valueWords('${e.key}', e.value, names)}']
        .join(', ');
  }
  final t = '$value'.trim();
  if (field.endsWith('service_id')) return names.services[t] ?? t;
  if (field.endsWith('station_id')) return names.stations[t] ?? t;
  if (field.endsWith('psgc10')) return names.barangays[t] ?? t;
  if (field == 'weekday' && value is int && value >= 1 && value <= 7) return _days[value - 1];
  if (field == 'sex') return t == 'F' ? 'Female' : (t == 'M' ? 'Male' : t);
  if (_uuid.hasMatch(t)) return names.people[t] ?? 'Account ${t.substring(0, 8)}';
  if (_date.hasMatch(t)) return Fmt.date(DateTime.parse(t));
  if (_stamp.hasMatch(t)) {
    final at = DateTime.tryParse(t)?.toLocal();
    return at == null ? t : '${Fmt.date(at)}, ${Fmt.time(at)}';
  }
  if (_clock.hasMatch(t)) return Fmt.clock(t);
  return _isCode(field) ? _sentence(t) : t;
}

bool _empty(Object? v) =>
    v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty) || (v is Map && v.isEmpty);

/// What changed: field, before, after. Only the fields that are different; the time of saving is left out.
List<List<String>> changeRows(DbRow? before, DbRow? after, [AuditNames names = const AuditNames()]) => [
  for (final f in {...?before?.keys, ...?after?.keys})
    if (f != 'updated_at' && '${before?[f]}' != '${after?[f]}')
      [fieldWords(f), valueWords(f, before?[f], names), valueWords(f, after?[f], names)],
];

/// The filled fields of a record that was added or deleted, as form cells.
List<(String, String?)> recordCells(DbRow record, [AuditNames names = const AuditNames()]) => [
  for (final e in record.entries)
    if (!_empty(e.value) && !const {'id', 'created_at', 'updated_at'}.contains(e.key))
      (fieldWords(e.key), valueWords(e.key, e.value, names)),
];
