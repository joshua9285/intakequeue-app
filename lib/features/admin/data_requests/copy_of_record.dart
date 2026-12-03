import '../../../data/repositories/admin_repository.dart';

/// The text of a "copy of my data" answer (RA 10173, right of access). Owner: Jane Arianne A. Gaela.
///
/// Built only from what an admin may read: the person's basic information, appointments, visits and consents.
/// Clinical records (vitals, diagnoses, history) are not readable by the admin, so the text says the health staff give
/// those on request. Empty values are left out. No codes or internal ids: service and barangay names are written out.
String buildCopyOfRecord({
  required DbRow patient,
  required List<DbRow> appointments,
  required List<DbRow> visits,
  required List<DbRow> consents,
  required Map<String, String> serviceNames,
  required Map<String, String> barangayNames,
  required DateTime preparedAt,
}) {
  String? clean(Object? v) {
    if (v == null) return null;
    final t = '$v'.trim();
    return t.isEmpty ? null : t;
  }

  String day(Object? v) => (clean(v) ?? '').split('T').first;
  String yesNo(Object? v) => v == true ? 'Yes' : 'No';

  final out = StringBuffer()
    ..writeln('COPY OF PERSONAL DATA')
    ..writeln('Rural Health Unit of Luisiana, Laguna (IntakeQueue)')
    ..writeln('Prepared on ${day(preparedAt.toIso8601String())}')
    ..writeln()
    ..writeln('PERSONAL INFORMATION');

  void line(String label, String? value) {
    if (value != null) out.writeln('$label: $value');
  }

  line('Patient number', clean(patient['patient_no']));
  line(
    'Name',
    [
      patient['first_name'],
      patient['middle_name'],
      patient['last_name'],
      patient['suffix'],
    ].map(clean).whereType<String>().join(' '),
  );
  line('Birthdate', clean(patient['birthdate']));
  line(
    'Sex',
    clean(patient['sex']) == 'F' ? 'Female' : (clean(patient['sex']) == 'M' ? 'Male' : clean(patient['sex'])),
  );
  line('Civil status', clean(patient['civil_status']));
  line('Contact number', clean(patient['contact_number']));
  line('Email', clean(patient['email']));
  line('Barangay', barangayNames['${patient['barangay_psgc10']}']);
  line('Street or purok', clean(patient['street_purok']));
  line('Parent or guardian', clean(patient['guardian_name']));
  line('Guardian relationship', clean(patient['guardian_relationship']));
  line('Guardian contact number', clean(patient['guardian_contact_number']));
  line('PhilHealth number', clean(patient['philhealth_no']));
  if (patient['is_pwd'] != null) line('Person with disability', yesNo(patient['is_pwd']));

  out
    ..writeln()
    ..writeln('APPOINTMENTS (${appointments.length})');
  for (final a in appointments) {
    final parts = [
      day(a['appointment_date']),
      clean(a['starts_at'])?.substring(0, 5),
      serviceNames['${a['service_id']}'],
      clean(a['status']),
      clean(a['reference_no']) == null ? null : 'Reference ${a['reference_no']}',
    ].whereType<String>().where((p) => p.isNotEmpty);
    out.writeln('- ${parts.join(' · ')}');
  }

  out
    ..writeln()
    ..writeln('VISITS (${visits.length})');
  for (final v in visits) {
    final parts = [
      day(v['visit_date']),
      clean(v['queue_label']) == null ? null : 'Queue ${v['queue_label']}',
      clean(v['status']),
      clean(v['reason_for_consultation']),
    ].whereType<String>().where((p) => p.isNotEmpty);
    out.writeln('- ${parts.join(' · ')}');
  }

  out
    ..writeln()
    ..writeln('CONSENTS (${consents.length})');
  for (final c in consents) {
    final parts = [
      clean(c['consent_type']),
      c['is_granted'] == true ? 'given ${day(c['consented_at'])}' : 'not given',
      clean(c['granted_by_name']) == null ? null : 'by ${c['granted_by_name']}',
      clean(c['withdrawn_at']) == null ? null : 'withdrawn ${day(c['withdrawn_at'])}',
    ].whereType<String>();
    out.writeln('- ${parts.join(' · ')}');
  }

  out
    ..writeln()
    ..writeln('Clinical records (vital signs, diagnosis, history) are kept by the RHU health staff.')
    ..writeln('Ask the health staff if you also need a copy of them.');
  return out.toString();
}
