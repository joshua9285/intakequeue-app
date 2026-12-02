import 'package:material_ui/material_ui.dart';

import '../sample_data.dart';
import '../session.dart';
import '../widgets/patient_fields.dart';
import '../widgets/shells.dart';
import '../widgets/ui.dart';

/// Table with an Add button and a row action. [extra] may return null to add none.
class _ListSection extends StatelessWidget {
  const _ListSection(this.title, this.headers, this.rows, this.fields, {this.add = 'Add', this.extra, this.empty = 'No records.'});
  final String title, add, empty;
  final List<String> headers;
  final List<List<String>> rows;
  final List<Widget> Function() fields;
  final List<Widget> Function(List<String> row)? extra;

  @override
  Widget build(BuildContext context) => Section(
    title,
    [
      SimpleTable(
        headers,
        rows,
        empty: empty,
        actions: (r) => [
          TextButton(onPressed: () => openForm(context, 'Edit ${r.first}', fields()), child: const Text('Edit')),
          ...?extra?.call(r),
        ],
      ),
    ],
    action: FilledButton(onPressed: () => openForm(context, '$add: $title', fields()), child: Text(add)),
  );
}

class AdminStaffPage extends StatelessWidget {
  const AdminStaffPage({super.key});

  List<Widget> _access() => [
    AppSelect('Role', [for (final r in StaffRole.values) r.label], required: true),
    const FullWidth(MultiChoice('Stations (health staff)', stations)),
    const FullWidth(CheckItem('May record consultations and diagnosis categories')),
  ];

  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/staff',
    title: 'Staff accounts',
    children: [
      Section('Waiting for approval (sample)', [
        SimpleTable(
          const ['Name', 'Position', 'Username'],
          const [
            ['Sample Nurse', 'Nurse', 'sample.nurse'],
          ],
          actions: (r) => [
            TextButton(onPressed: () => openForm(context, 'Approve ${r[0]}', _access(), yes: 'Approve'), child: const Text('Approve')),
            TextButton(
              onPressed: () async {
                if (await askReason(context, 'Reject ${r[0]}') != null && context.mounted) notConnected(context, 'Reject');
              },
              child: const Text('Reject'),
            ),
          ],
        ),
      ]),
      _ListSection(
        'Accounts',
        const ['Name', 'Username', 'Role', 'Stations', 'Status'],
        const [
          ['Sample Desk', 'sample.desk', 'Front desk', '', 'Active'],
          ['Sample Doctor', 'sample.doctor', 'Health staff', 'Station 3', 'Active'],
        ],
        () => [
          AppField('Full name', required: true),
          AppField('Position', required: true),
          AppField('Username', required: true, validator: validUsername),
          AppField('Email', required: true, validator: validEmail),
          ..._access(),
        ],
        add: 'Create account',
        extra: (r) => [
          TextButton(
            onPressed: () async {
              if (await confirm(context, 'Reset password of ${r[0]}?', 'They must choose a new one at the next log in.') && context.mounted) {
                notConnected(context, 'Reset password');
              }
            },
            child: const Text('Reset password'),
          ),
          TextButton(
            onPressed: () async {
              if (await askReason(context, 'Deactivate ${r[0]}') != null && context.mounted) notConnected(context, 'Deactivate');
            },
            child: const Text('Deactivate'),
          ),
        ],
      ),
    ],
  );
}

class AdminServicesPage extends StatelessWidget {
  const AdminServicesPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/services',
    title: 'Services',
    subtitle: 'To be confirmed with the RHU.',
    children: [
      _ListSection(
        'Services',
        const ['ID', 'Letter', 'Service', 'Schedule'],
        [for (final s in services) [s.id, s.letter, s.name, s.schedule]],
        () => [
          AppField('Service ID', required: true),
          AppField('Name', required: true),
          AppField('Queue letter', required: true, hint: 'A', validator: (v) => RegExp(r'^[A-Z]{1,2}$').hasMatch(v ?? '') ? null : 'One or two capital letters'),
          AppField('Posted schedule'),
          AppField('Minimum age', number: true, min: 0, max: 130),
          AppField('Maximum age', number: true, min: 0, max: 130),
          FullWidth(AppField('Description', lines: 2)),
          const CheckItem('Can be booked online', initial: true),
          const CheckItem('Diagnosis required'),
          const CheckItem('Urgent service'),
          const CheckItem('Active', initial: true),
          FullWidth(AppField('Urgent message', hint: 'Please come to the RHU at once.')),
          const Choice('Status', ['To confirm', 'Confirmed']),
        ],
      ),
    ],
  );
}

class AdminStationsPage extends StatelessWidget {
  const AdminStationsPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/stations',
    title: 'Stations and routes',
    children: [
      _ListSection(
        'Stations',
        const ['ID', 'Station', 'Served at once'],
        [for (final (i, s) in stations.indexed) ['ST${i + 1}', s, '1']],
        () => [
          AppField('Station ID', required: true),
          AppField('Name', required: true),
          AppSelect('Kind', const ['Vital signs', 'Assessment', 'Consultation', 'Pharmacy', 'Other'], required: true),
          AppField('Order', required: true, number: true, min: 1, max: 99),
          AppField('Usual minutes per patient', number: true, min: 0.1, max: 999),
          AppField('Patients served at once', required: true, number: true, min: 1, max: 99),
          const CheckItem('Active', initial: true),
        ],
      ),
      _ListSection(
        'Service routes',
        const ['Service', 'Stations in order', 'Minutes at each'],
        [for (final s in services) [s.name, s.route, s.minutes]],
        () => [
          AppSelect('Service', serviceNames, required: true),
          AppSelect('Station', stations, required: true),
          AppField('Step order', required: true, number: true, min: 1, max: 99),
          AppField('Minutes for this service', number: true, min: 0.1, max: 999),
          const CheckItem('Optional step'),
        ],
        add: 'Add a step',
      ),
    ],
  );
}

class AdminSchedulesPage extends StatelessWidget {
  const AdminSchedulesPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/schedules',
    title: 'Schedules and slots',
    subtitle: 'Bookings affected by a change are marked Please reschedule.',
    children: [
      _ListSection(
        'Weekly schedules',
        const ['Service', 'Day', 'From', 'To', 'Walk-ins'],
        const [
          ['General Medicine / Consultation', 'Monday', '8:00 AM', '4:00 PM', '20'],
        ],
        () => [
          AppSelect('Service', serviceNames, required: true),
          AppSelect('Day', weekdays, required: true),
          AppField('From (HH:MM)', required: true),
          AppField('To (HH:MM)', required: true),
          AppField('Walk-in capacity', required: true, number: true, min: 1, max: 999),
          DateField('Effective from', future: true),
          DateField('Effective until', future: true),
        ],
      ),
      _ListSection(
        'Online slots',
        const ['Schedule', 'From', 'To', 'Online places'],
        const [
          ['General Medicine / Consultation, Monday', '8:00 AM', '9:00 AM', '6'],
        ],
        () => [
          AppField('Schedule', required: true),
          AppField('From (HH:MM)', required: true),
          AppField('To (HH:MM)', required: true),
          AppField('Online places', required: true, number: true, min: 1, max: 999),
        ],
      ),
      _ListSection(
        'Changes on one date',
        const ['Slot', 'Date', 'Open', 'Places', 'Reason'],
        const [],
        () => [
          AppField('Slot', required: true),
          DateField('Date', required: true, future: true),
          const CheckItem('Open', initial: true),
          AppField('Online places', number: true, min: 1, max: 999),
          FullWidth(AppField('Reason', required: true)),
        ],
        empty: 'None.',
      ),
    ],
  );
}

class AdminCalendarPage extends StatelessWidget {
  const AdminCalendarPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/calendar',
    title: 'Hours and holidays',
    children: [
      _ListSection(
        'RHU hours',
        const ['Day', 'Opens', 'Lunch', 'Closes'],
        [for (final d in weekdays) [d, '-', '-', '-']],
        () => [
          const FullWidth(CheckItem('Open', initial: true)),
          AppField('Opens (HH:MM)'),
          AppField('Closes (HH:MM)'),
          AppField('Lunch starts (HH:MM)'),
          AppField('Lunch ends (HH:MM)'),
        ],
        add: 'Set hours',
      ),
      _ListSection(
        'Holidays and closures',
        const ['Date', 'Type', 'Service', 'Reason'],
        const [],
        () => [
          DateField('Date', required: true, future: true),
          AppSelect('Type', const ['Holiday', 'Closed', 'Service suspended', 'Special hours'], required: true),
          AppSelect('Service', ['All services', ...serviceNames]),
          AppField('Opens (special hours)'),
          AppField('Closes (special hours)'),
          AppField('Reason', required: true),
        ],
        empty: 'None.',
      ),
    ],
  );
}

class AdminPurposesPage extends StatelessWidget {
  const AdminPurposesPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/purposes',
    title: 'Purposes of visit',
    subtitle: 'What patients choose when booking.',
    children: [
      _ListSection(
        'Purposes',
        const ['Purpose', 'Suggested service', 'Urgent', 'Asks details'],
        [
          for (final p in purposes)
            [p.label, p.serviceId == null ? 'Patient chooses' : serviceName(p.serviceId!), p.urgent ? 'Yes' : '', p.details ? 'Yes' : ''],
        ],
        () => [
          AppField('Code', required: true, helper: 'Small letters, numbers, underscore', validator: (v) => RegExp(r'^[a-z0-9_]+$').hasMatch(v ?? '') ? null : 'Small letters, numbers and underscore only'),
          AppField('Purpose', required: true),
          AppSelect('Suggested service', serviceNames),
          AppField('Order', number: true, min: 0, max: 999),
          const CheckItem('Urgent: tell the patient to come at once'),
          const CheckItem('Ask for details'),
          const CheckItem('Active', initial: true),
        ],
      ),
    ],
  );
}

class AdminRulesPage extends StatelessWidget {
  const AdminRulesPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/rules',
    title: 'Rules and priority',
    children: [
      _ListSection(
        'Rules',
        const ['Rule', 'Value', 'Status'],
        const [
          ['Booking window (days)', '-', 'To confirm'],
          ['No-show cutoff (minutes)', '-', 'To confirm'],
          ['Late grace (minutes)', '-', 'To confirm'],
          ['Recall limit', '-', 'To confirm'],
          ['Small count hidden below', '-', 'To confirm'],
          ['Minimum weeks to forecast', '-', 'To confirm'],
        ],
        () => [
          AppField('Value', required: true, number: true, min: 0, max: 9999),
          const Choice('Status', ['To confirm', 'Confirmed']),
        ],
        add: 'Set a rule',
      ),
      _ListSection(
        'Priority groups',
        const ['Group'],
        [for (final g in priorityGroups) [g]],
        () => [
          AppField('Label', required: true),
          AppField('Minimum age', number: true, min: 0, max: 130),
          AppField('Maximum age', number: true, min: 0, max: 130),
          const CheckItem('Active', initial: true),
        ],
      ),
    ],
  );
}

class AdminListsPage extends StatelessWidget {
  const AdminListsPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/lists',
    title: 'Reference lists',
    children: [
      _ListSection('Barangays', const ['Barangay'], [for (final b in barangayChoices) [b]], () => [
        AppField('PSGC code', required: true, validator: (v) => RegExp(r'^\d{10}$').hasMatch(v ?? '') ? null : '10 digits'),
        AppField('Name', required: true),
        AppField('RHU label'),
        const CheckItem('Active', initial: true),
      ]),
      _ListSection('Diagnosis categories (FHSIS)', const ['No.', 'Category'], const [], () => [
        AppField('FHSIS number', required: true, number: true, min: 1, max: 999),
        AppField('Category', required: true),
      ], empty: '42 categories are imported from the dataset.'),
      _ListSection('Medical conditions', const ['Condition'], [for (final c in conditions) [c]], () => [
        AppField('Code', required: true),
        AppField('Label', required: true),
      ]),
      _ListSection('Vaccines', const ['Group', 'Vaccine'], [for (final g in vaccines.entries) for (final v in g.value) [g.key, v]], () => [
        AppSelect('Group', vaccines.keys.toList(), required: true),
        AppField('Vaccine', required: true),
      ]),
      _ListSection('Exam findings', const ['Part', 'Finding'], [for (final g in examFindings.entries) for (final f in g.value) [g.key, f]], () => [
        AppSelect('Part', examFindings.keys.toList(), required: true),
        AppField('Finding', required: true),
      ]),
    ],
  );
}

class AdminNoticesPage extends StatelessWidget {
  const AdminNoticesPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/notices',
    title: 'Consent notices',
    subtitle: 'A new version keeps the old ones, so it is known which text each patient agreed to.',
    children: [
      Section('Current text', const [Text(consentText)]),
      Section(
        'Versions',
        const [SimpleTable(['Version', 'Language', 'Effective'], [], empty: 'None yet.')],
        action: FilledButton(
          onPressed: () => openForm(context, 'New version', [
            AppField('Version', required: true),
            AppField('Language', required: true),
            FullWidth(AppField('Text', required: true, lines: 8)),
          ]),
          child: const Text('New version'),
        ),
      ),
    ],
  );
}

/// Fig. 16.12 to 16.16.
class AdminDuplicatesPage extends StatelessWidget {
  const AdminDuplicatesPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/duplicates',
    title: 'Duplicate review',
    subtitle: 'A person decides. The system never merges records by itself.',
    children: [
      Section('Possible duplicate (sample)', [
        const SimpleTable(
          ['', 'Record 1', 'Record 2'],
          [
            ['Patient no.', 'P-000001', 'P-000009'],
            ['Name', 'Sample Patient', 'Sample Patient'],
            ['Birthdate', '1990-01-01', '1990-01-01'],
            ['Barangay', 'San Isidro', 'San Jose'],
            ['Contact', '0917 000 0001', '0917 000 0009'],
            ['Visits', '3', '1'],
          ],
        ),
        const Gap(),
        ButtonRow([
          for (final a in ['Different people', 'Same person: link under one patient ID'])
            OutlinedButton(
              onPressed: () async {
                if (await askReason(context, a) != null && context.mounted) notConnected(context, a);
              },
              child: Text(a),
            ),
        ]),
      ]),
    ],
  );
}

/// Fig. 17.8 to 17.12.
class AdminPrivacyPage extends StatelessWidget {
  const AdminPrivacyPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/privacy',
    title: 'Privacy requests',
    children: [
      Section(
        'Requests (sample)',
        [
          SimpleTable(
            const ['Patient', 'Request', 'Date', 'Status'],
            const [
              ['P-000001', 'Copy of data', 'Sample date', 'Received'],
            ],
            actions: (r) => [
              TextButton(
                onPressed: () async {
                  if (await confirm(context, 'Identity verified?', 'Confirm only after checking the patient or guardian in person.') && context.mounted) {
                    notConnected(context, 'Verify identity');
                  }
                },
                child: const Text('Verify identity'),
              ),
              for (final a in ['Complete', 'Reject'])
                TextButton(
                  onPressed: () async {
                    if (await askReason(context, '$a the request') != null && context.mounted) notConnected(context, a);
                  },
                  child: Text(a),
                ),
            ],
          ),
          const Text('Erasing removes personal information and keeps anonymous counts. It cannot be undone.'),
        ],
        action: FilledButton(
          onPressed: () => openForm(context, 'Record a request', [
            AppField('Patient number', required: true),
            AppSelect('Request', const ['Copy of data', 'Correct data', 'Withdraw consent', 'Erase data'], required: true),
            AppField('Requested by', required: true),
            AppField('Relationship'),
            FullWidth(AppField('Notes', lines: 2)),
          ]),
          child: const Text('Record a request'),
        ),
      ),
    ],
  );
}

/// Fig. 17.1 to 17.5.
class AdminSimulatedPage extends StatelessWidget {
  const AdminSimulatedPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/simulated',
    title: 'Simulated data',
    subtitle: 'Made-up data only, kept apart from real records.',
    children: [
      Section('Upload', [
        FormGrid([
          AppField('Dataset name', required: true),
          AppSelect('Kind', const ['Visits', 'Weekly counts'], required: true),
        ]),
        const Gap(),
        ButtonRow([OutlinedButton(onPressed: () => notConnected(context, 'Choose CSV file'), child: const Text('Choose CSV file'))]),
        const Gap(),
        const Text('Invalid rows are listed here to fix before uploading again.'),
      ]),
      const Section('Datasets', [
        SimpleTable(['Name', 'Kind', 'Rows', 'Active'], [], empty: 'None yet.'),
      ]),
    ],
  );
}

class AdminAuditPage extends StatelessWidget {
  const AdminAuditPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/admin/audit',
    title: 'Audit log',
    subtitle: 'Read only. Clinical values are hidden.',
    children: [
      Section('Filter', [
        FormGrid([
          DateField('From'),
          DateField('To'),
          AppField('Staff or user'),
          AppSelect('Action', const ['Insert', 'Update', 'Delete', 'Login', 'Login failed', 'Access denied', 'Export', 'Override']),
        ], columns: 4),
      ]),
      const Section('Entries (sample)', [
        SimpleTable(
          ['When', 'Who', 'Role', 'Action', 'Record', 'Changed', 'Reason'],
          [
            ['9:05 AM', 'Sample Desk', 'Front desk', 'Update', 'patients P-000001', 'contact_number', 'Wrong number'],
          ],
        ),
      ]),
    ],
  );
}
