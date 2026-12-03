import '../../../core/utils/formatting.dart';
import '../../../data/repositories/admin_repository.dart';

/// The answer to a "copy of my data" request (RA 10173, right of access). Owner: Jane Arianne A. Gaela.
///
/// Built only from what an admin may read: the person's basic information, appointments, visits and consents.
/// Clinical records (vitals, diagnoses, history) are not readable by the admin, so the copy says the health staff give
/// those on request. No codes or internal ids: service and barangay names are written out.
/// `CopyOfRecordForm` shows it as a form; [asText] is the same content for the clipboard.
class CopyOfRecord {
  const CopyOfRecord({required this.preparedOn, required this.personal, required this.tables});

  final String preparedOn;

  /// Label and value; null when the person gave none.
  final List<(String, String?)> personal;
  final List<CopyTable> tables;

  static const title = 'Copy of personal data';
  static const office = 'Rural Health Unit of Luisiana, Laguna';
  static const clinicalNote =
      'Clinical records (vital signs, diagnosis, history) are kept by the RHU health staff. '
      'Ask the health staff if you also need a copy of them.';

  /// Plain text. Empty values are left out.
  String get asText {
    final out = StringBuffer()
      ..writeln(title.toUpperCase())
      ..writeln('$office (IntakeQueue)')
      ..writeln('Prepared on $preparedOn')
      ..writeln()
      ..writeln('PERSONAL INFORMATION');
    for (final (label, value) in personal) {
      if (value != null) out.writeln('$label: $value');
    }
    for (final t in tables) {
      out
        ..writeln()
        ..writeln('${t.title.toUpperCase()} (${t.rows.length})');
      for (final r in t.rows) {
        final parts = [
          for (final (i, v) in r.indexed)
            if (v != CopyTable.none) '${t.columns[i]}: $v',
        ];
        out.writeln('- ${parts.join(' · ')}');
      }
    }
    out
      ..writeln()
      ..writeln(clinicalNote);
    return out.toString();
  }
}

class CopyTable {
  const CopyTable(this.title, this.columns, this.rows);

  /// Fills a cell with no value.
  static const none = '—';

  final String title;
  final List<String> columns;
  final List<List<String>> rows;
}

CopyOfRecord buildCopyOfRecord({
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

  // A plain date stays that date; a time stamp is shown in local time.
  String? day(Object? v) {
    final t = clean(v);
    final d = t == null ? null : DateTime.tryParse(t);
    return d == null ? null : Fmt.date(d.toLocal());
  }

  String? words(Object? v) {
    final t = clean(v)?.replaceAll('_', ' ');
    return t == null ? null : t[0].toUpperCase() + t.substring(1);
  }

  List<String> row(List<String?> cells) => [for (final c in cells) c ?? CopyTable.none];

  final name = [
    patient['first_name'],
    patient['middle_name'],
    patient['last_name'],
    patient['suffix'],
  ].map(clean).whereType<String>().join(' ');
  final hasGuardian = [
    'guardian_name',
    'guardian_relationship',
    'guardian_contact_number',
  ].any((k) => clean(patient[k]) != null);

  return CopyOfRecord(
    preparedOn: Fmt.date(preparedAt),
    personal: [
      ('Patient number', clean(patient['patient_no'])),
      ('Name', clean(name)),
      ('Birthdate', day(patient['birthdate'])),
      (
        'Sex',
        switch (clean(patient['sex'])) {
          'F' => 'Female',
          'M' => 'Male',
          final s => s,
        },
      ),
      ('Civil status', words(patient['civil_status'])),
      ('Contact number', clean(patient['contact_number'])),
      ('Email', clean(patient['email'])),
      ('Barangay', barangayNames['${patient['barangay_psgc10']}']),
      ('Street or purok', clean(patient['street_purok'])),
      ('PhilHealth number', clean(patient['philhealth_no'])),
      ('Person with disability', patient['is_pwd'] == null ? null : (patient['is_pwd'] == true ? 'Yes' : 'No')),
      if (hasGuardian) ...[
        ('Parent or guardian', clean(patient['guardian_name'])),
        ('Guardian relationship', words(patient['guardian_relationship'])),
        ('Guardian contact number', clean(patient['guardian_contact_number'])),
      ],
    ],
    tables: [
      CopyTable(
        'Appointments',
        const ['Date', 'Time', 'Service', 'Status', 'Reference'],
        [
          for (final a in appointments)
            row([
              day(a['appointment_date']),
              clean(a['starts_at']) == null ? null : Fmt.clock('${a['starts_at']}'),
              serviceNames['${a['service_id']}'],
              words(a['status']),
              clean(a['reference_no']),
            ]),
        ],
      ),
      CopyTable(
        'Visits',
        const ['Date', 'Queue number', 'Status', 'Reason for visit'],
        [
          for (final v in visits)
            row([
              day(v['visit_date']),
              clean(v['queue_label']),
              words(v['status']),
              clean(v['reason_for_consultation']),
            ]),
        ],
      ),
      CopyTable(
        'Consents',
        const ['Consent', 'Answer', 'Given by', 'Withdrawn'],
        [
          for (final c in consents)
            row([
              words(c['consent_type']),
              c['is_granted'] == true ? ['Given', ?day(c['consented_at'])].join(' ') : 'Not given',
              clean(c['granted_by_name']),
              day(c['withdrawn_at']),
            ]),
        ],
      ),
    ],
  );
}
