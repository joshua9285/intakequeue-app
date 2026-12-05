import 'package:material_ui/material_ui.dart';

import '../widgets/report_document.dart';
import '../widgets/report_export.dart';
import '../widgets/report_page.dart';

/// What IntakeQueue collects, who can see it and how it is protected (RA 10173, the Data Privacy Act of 2012).
/// A printable page for the RHU's data protection officer and for the pilot. It describes the system's rules and
/// holds no patient data, so it is the same for every dataset and nothing about it is logged as an export.
class PrivacySummaryScreen extends StatelessWidget {
  const PrivacySummaryScreen({super.key});

  /// Item, then the plain-words answer. The same lines feed the screen, the CSV and the PDF.
  static const collected = [
    ['Patient', 'Name, birthdate, sex, barangay, contact number, a guardian for minors, and the PhilHealth and PWD details kept at the front desk. No medical history.'],
    [
      'Visit',
      'The queue number, the service, and the time the patient arrived, was called, was served and finished at each station.',
    ],
    [
      'Health staff only',
      'A diagnosis category chosen at consultation, and optional vital signs. No medical history, no full record.',
    ],
    ['Not collected', 'No photos, no payment details, and nothing sent by SMS. The system does not connect to DOH systems.'],
  ];

  static const whoSees = [
    ['Patient', 'Only their own bookings, queue number and basic information.'],
    ['Front desk', 'Patient registration and the queue. No diagnosis categories.'],
    ['Health worker', 'The queue and the diagnosis categories they record, and reports of counts.'],
    ['Admin', 'Everything above, accounts, the audit log and data privacy requests.'],
    ['Public display', 'Queue numbers, stations and status only. Never a name.'],
  ];

  static const protections = [
    [
      'Access',
      'Row level security in the database: every table checks who is asking. A patient account can never open the staff site, and a new staff account has no access until an admin approves it.',
    ],
    [
      'Reports',
      'Counts and times only, never names. A count below the privacy limit set in Settings is hidden, also after the sex and age filters are applied.',
    ],
    [
      'Audit',
      'Changes to patient and clinical records are written to the audit log with who and when. Every report export is recorded too, with its filters.',
    ],
    ['Sessions', 'Staff are signed out after 60 minutes without activity, patients after 30.'],
    ['Consent', 'Registration shows a data privacy notice before the patient gives any information.'],
    [
      'Requests',
      'A patient can ask to see, correct or delete their data. Admin handles these on the Data privacy requests page.',
    ],
    ['Test data', 'During development and testing only made-up patients and simulated datasets are used.'],
  ];

  static ReportDocument get document => ReportDocument(
    title: 'IntakeQueue privacy summary',
    period: 'Not for a period',
    dataName: 'No patient data in this document',
    simulated: false,
    banner: 'How IntakeQueue treats personal data · RA 10173 · for review by the RHU data protection officer',
    notes: const [
      'This describes how the pilot system is set up. It does not replace the RHU\'s own data privacy policy.',
    ],
    tables: [
      ExportTable(heading: 'What is collected', columns: const ['Item', 'What'], rows: collected),
      ExportTable(heading: 'Who can see what', columns: const ['Who', 'What they can see'], rows: whoSees),
      ExportTable(heading: 'How it is protected', columns: const ['Topic', 'What the system does'], rows: protections),
    ],
    signatures: const ['Reviewed by (data protection officer)', 'Approved by'],
  );

  Future<void> _export(BuildContext context, ExportFormat format) =>
      exportReport(context, doc: document, fileName: 'intakequeue-privacy-summary', format: format, log: (_) async {});

  @override
  Widget build(BuildContext context) => ReportPage(
    title: 'Privacy summary',
    subtitle:
        'What the system collects, who can see it, and how it is protected. Print it for the data protection officer.',
    actions: exportButtons(enabled: true, onExport: (f) => _export(context, f)),
    filters: const [],
    children: [
      for (final t in document.tables) ...[
        ReportPanel(
          title: t.heading!,
          child: ReportTable(
            columns: [for (final c in t.columns) '$c'],
            rows: [
              for (final r in t.rows) [for (final c in r) '$c'],
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    ],
  );
}
