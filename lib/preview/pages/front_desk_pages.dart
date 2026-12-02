import 'package:material_ui/material_ui.dart';

import '../sample_data.dart';
import '../session.dart';
import '../widgets/patient_fields.dart';
import '../widgets/shells.dart';
import '../widgets/ui.dart';

class StaffDashboardPage extends StatelessWidget {
  const StaffDashboardPage({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: previewRole,
    builder: (context, role, _) => StaffPage(
      route: '/staff',
      title: 'Dashboard',
      subtitle: '${role.label} · Sample data',
      children: [
        FormGrid(const [
          StatBox('Waiting now', '12'),
          StatBox('Booked today', '18'),
          StatBox('Served today', '21'),
          StatBox('Average queue wait', '18 min'),
        ], columns: 4, minWidth: 160),
        const Gap(),
        if (role != StaffRole.healthStaff)
          Section('Front desk', [
            ButtonRow([
              FilledButton(onPressed: () => go(context, '/staff/checkin'), child: const Text('Check in a booked patient')),
              FilledButton(onPressed: () => go(context, '/staff/walkin'), child: const Text('Add walk-in')),
              OutlinedButton(onPressed: () => go(context, '/staff/book'), child: const Text('Book for a patient')),
            ]),
          ]),
        if (role == StaffRole.healthStaff)
          Section('My station', [
            ButtonRow([FilledButton(onPressed: () => go(context, '/staff/station'), child: const Text('Open my station'))]),
          ]),
        if (role == StaffRole.admin)
          const Section('Needs attention', [
            SimpleTable(
              ['Item', 'Count'],
              [
                ['Staff accounts to approve', '1'],
                ['Possible duplicate records', '1'],
                ['Privacy requests', '1'],
                ['Bookings marked Please reschedule', '1'],
              ],
            ),
          ]),
        const Section('Queue by station', [
          SimpleTable(['Station', 'Now serving', 'Next', 'Note'], board),
        ]),
        const Section('Urgent bookings today', [
          SimpleTable(['Reference', 'Patient', 'Purpose'], [], empty: 'None. Urgent bookings appear here so staff can expect them.'),
        ]),
      ],
    ),
  );
}

/// Fig. 8.
class CheckInPage extends StatefulWidget {
  const CheckInPage({super.key});
  @override
  State<CheckInPage> createState() => _CheckInPageState();
}

class _CheckInPageState extends State<CheckInPage> {
  final _form = GlobalKey<FormState>();
  final _ref = TextEditingController(), _name = TextEditingController();
  bool _searched = false, _selected = false, _name1 = false, _birth = false, _guardian = false, _minor = false;

  @override
  void dispose() {
    _ref.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/checkin',
    title: 'Appointment check-in',
    children: [
      Form(
        key: _form,
        child: Section('1. Find the booking', [
          FormGrid([
            AppField('Reference number', hint: 'IQ-000000', controller: _ref),
            AppField('Or patient name', controller: _name),
            DateField('Birthdate (with the name)'),
          ], columns: 3),
          const Gap(),
          ButtonRow([
            FilledButton(
              onPressed: () {
                if (_ref.text.trim().isEmpty && _name.text.trim().isEmpty) {
                  return toast(context, 'Enter a reference number, or a name and birthdate.');
                }
                if (_form.currentState!.validate()) setState(() => _searched = true);
              },
              child: const Text('Search'),
            ),
            OutlinedButton(onPressed: () => go(context, '/staff/walkin'), child: const Text('No booking: walk-in')),
          ]),
        ]),
      ),
      if (_searched)
        Section('Results (sample)', [
          SimpleTable(
            const ['Reference', 'Patient', 'Service', 'Turn', 'Queue no.', 'Status'],
            const [
              ['IQ-000123', 'Sample Patient', 'General Medicine / Consultation', 'Today 9:24 AM', 'A-016', 'Booked'],
              ['IQ-000140', 'Sample Child', 'Pediatrics', 'Today 9:00 AM', 'D-002', 'Booked'],
              ['IQ-000131', 'Sample Patient', 'Dental', 'Next Friday', 'F-001', 'Booked'],
            ],
            actions: (r) => r[3].startsWith('Today')
                ? [
                    TextButton(
                      onPressed: () => setState(() {
                        _minor = r[1].contains('Child');
                        _name1 = _birth = _guardian = false;
                        _selected = true;
                      }),
                      child: const Text('Verify'),
                    ),
                  ]
                : [const Text('Not today')],
          ),
          const Text('Future, cancelled or no-show bookings cannot be checked in. Serve the patient as a walk-in if the service is open.'),
        ]),
      if (_selected)
        Section('2. Verify and check in', [
          // New checkboxes for each selected booking.
          CheckItem('Name matches the booking', key: ValueKey('n$_minor'), onChanged: (v) => setState(() => _name1 = v)),
          CheckItem('Birthdate matches the booking', key: ValueKey('b$_minor'), onChanged: (v) => setState(() => _birth = v)),
          if (_minor) CheckItem('Guardian is present (below 18)', onChanged: (v) => setState(() => _guardian = v)),
          const PrioritySelect(),
          const Gap(),
          ButtonRow([
            FilledButton(
              onPressed: _name1 && _birth && (!_minor || _guardian)
                  ? () => inform(context, 'Checked in (preview)', 'Queue number ${_minor ? 'D-002' : 'A-016'}, reserved at booking. Direct the patient to Station 1.')
                  : null,
              child: const Text('Check in'),
            ),
            OutlinedButton(onPressed: () => go(context, '/staff/walkin'), child: const Text('Identity does not match: walk-in')),
            TextButton(onPressed: () => go(context, '/staff/patients/detail'), child: const Text('Update basic information')),
            TextButton(
              onPressed: () async {
                if (await confirm(context, 'Past the cutoff?', 'Mark as no-show, then serve as walk-in.', yes: 'Mark no-show') && context.mounted) {
                  notConnected(context, 'No-show');
                }
              },
              child: const Text('Past cutoff: no-show'),
            ),
          ]),
        ]),
    ],
  );
}

class PrioritySelect extends StatelessWidget {
  const PrioritySelect({super.key});
  @override
  Widget build(BuildContext context) =>
      const Choice('Priority, confirmed by staff (leave empty if none)', priorityGroups);
}

/// Finds a patient, or registers one after consent. Used by walk-in and desk booking.
class FindPatient extends StatefulWidget {
  const FindPatient({super.key, required this.onFound});
  final ValueChanged<String> onFound;
  @override
  State<FindPatient> createState() => _FindPatientState();
}

class _FindPatientState extends State<FindPatient> {
  final _search = GlobalKey<FormState>(), _form = GlobalKey<FormState>();
  String _view = 'search';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Form(
        key: _search,
        child: Section('1. Find the patient', [
          FormGrid([AppField('Name or patient number', required: true), DateField('Birthdate')]),
          const Gap(),
          ButtonRow([
            FilledButton(
              onPressed: () {
                if (_search.currentState!.validate()) setState(() => _view = 'results');
              },
              child: const Text('Search'),
            ),
            OutlinedButton(onPressed: () => setState(() => _view = 'consent'), child: const Text('Not found: register')),
          ]),
        ]),
      ),
      if (_view == 'results')
        Section('Results (sample)', [
          SimpleTable(
            const ['Patient no.', 'Name', 'Birthdate', 'Barangay', 'Contact'],
            patients,
            actions: (p) => [TextButton(onPressed: () => widget.onFound('${p[1]} (${p[0]})'), child: const Text('Select'))],
          ),
        ]),
      if (_view == 'consent')
        ConsentBox(
          who: 'Patient or guardian agrees',
          onAgree: () => setState(() => _view = 'form'),
          onDecline: () {
            setState(() => _view = 'search');
            inform(context, 'Not registered', 'Nothing was saved. Serve the patient through the RHU manual process.');
          },
        ),
      if (_view == 'form')
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PatientFields(full: true),
              const Text('A possible duplicate (same name and birthdate) is flagged for admin review, not merged.'),
              const Gap(),
              ButtonRow([
                FilledButton(
                  onPressed: () {
                    if (_form.currentState!.validate()) widget.onFound('New patient (preview)');
                  },
                  child: const Text('Save patient'),
                ),
              ]),
              const Gap(),
            ],
          ),
        ),
    ],
  );
}

/// Fig. 9 and 10.
class WalkInPage extends StatefulWidget {
  const WalkInPage({super.key});
  @override
  State<WalkInPage> createState() => _WalkInPageState();
}

class _WalkInPageState extends State<WalkInPage> {
  final _form = GlobalKey<FormState>();
  String? _patient;
  Purpose? _purpose;
  String? _service;

  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/walkin',
    title: 'Walk-in registration',
    subtitle: 'For patients without a booking or without a phone.',
    children: [
      if (_patient == null)
        FindPatient(onFound: (p) => setState(() => _patient = p))
      else
        Form(
          key: _form,
          child: Section('2. Service for $_patient', [
            PurposePicker(
              purpose: _purpose,
              serviceId: _service,
              onPurpose: (p) => setState(() {
                _purpose = p;
                _service = p.serviceId;
              }),
              onService: (s) => setState(() => _service = s),
            ),
            const Gap(),
            const Choice('Visit type', ['New', 'Returning']),
            const Gap(),
            const PrioritySelect(),
            const Gap(),
            ButtonRow([
              FilledButton(
                onPressed: () {
                  if (!_form.currentState!.validate()) return;
                  final s = services.firstWhere((s) => s.id == _service);
                  inform(context, 'Queue number: ${s.letter}-017 (preview)', 'Give this number to the patient. If the service is closed or full today, the system says so and you can book another day.');
                },
                child: const Text('Generate queue number'),
              ),
              if (_purpose?.urgent ?? false)
                OutlinedButton(onPressed: () => go(context, '/staff/emergency'), child: const Text('Record as emergency')),
              OutlinedButton(onPressed: () => go(context, '/staff/book'), child: const Text('Closed or full: book another day')),
              TextButton(onPressed: () => setState(() => _patient = null), child: const Text('Change patient')),
            ]),
          ]),
        ),
    ],
  );
}

/// Fig. 13.7 to 13.10.
class DeskBookPage extends StatefulWidget {
  const DeskBookPage({super.key});
  @override
  State<DeskBookPage> createState() => _DeskBookPageState();
}

class _DeskBookPageState extends State<DeskBookPage> {
  final _form = GlobalKey<FormState>();
  String? _patient;
  Purpose? _purpose;
  String? _service;
  DateTime? _date;
  int? _slot;

  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/book',
    title: 'Book for a patient',
    children: [
      if (_patient == null)
        FindPatient(onFound: (p) => setState(() => _patient = p))
      else
        Form(
          key: _form,
          child: Section('2. Booking for $_patient', [
            PurposePicker(
              purpose: _purpose,
              serviceId: _service,
              onPurpose: (p) => setState(() {
                _purpose = p;
                _service = p.serviceId;
                _slot = null;
              }),
              onService: (s) => setState(() {
                _service = s;
                _slot = null;
              }),
            ),
            const Gap(),
            if (_service != null)
              SlotPicker(
                date: _date,
                slot: _slot,
                onDate: (d) => setState(() {
                  _date = d;
                  _slot = null;
                }),
                onSlot: (s) => setState(() => _slot = s),
              ),
            const Gap(),
            ButtonRow([
              FilledButton(
                onPressed: () {
                  if (!_form.currentState!.validate()) return;
                  if (_slot == null) return toast(context, 'Choose a time slot.');
                  inform(context, 'Booked (preview)', 'Write the reference number, queue number and estimated turn on a slip.');
                },
                child: const Text('Save booking'),
              ),
              TextButton(onPressed: () => setState(() => _patient = null), child: const Text('Change patient')),
            ]),
          ]),
        ),
    ],
  );
}

class StaffAppointmentsPage extends StatelessWidget {
  const StaffAppointmentsPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/appointments',
    title: 'Appointments',
    children: [
      Section('Filter', [
        FormGrid([
          DateField('Date', future: true),
          AppSelect('Service', serviceNames),
          AppSelect('Status', const ['Booked', 'Checked-in', 'Completed', 'Cancelled', 'No-show', 'Please reschedule']),
        ], columns: 3),
      ]),
      Section('Appointments', [
        SimpleTable(
          const ['Reference', 'Service', 'When', 'Queue no.', 'Status'],
          appointments,
          actions: (a) => [
            if (a[4] == 'Booked' || a[4] == 'Please reschedule') ...[
              TextButton(onPressed: () => go(context, '/staff/checkin'), child: const Text('Check in')),
              TextButton(onPressed: () => notConnected(context, 'Reschedule'), child: const Text('Reschedule')),
              TextButton(
                onPressed: () async {
                  if (await askReason(context, 'Cancel ${a[0]}') != null && context.mounted) notConnected(context, 'Cancel');
                },
                child: const Text('Cancel'),
              ),
            ] else
              const Text('View only'),
          ],
        ),
      ]),
    ],
  );
}

/// Active visits: priority, added service, left, restore (Fig. 10, 13, 14).
class VisitsPage extends StatelessWidget {
  const VisitsPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/visits',
    title: 'Today\'s visits',
    children: [
      Section('Visits (sample)', [
        SimpleTable(
          const ['Queue no.', 'Patient', 'Service', 'Station', 'Status', 'Priority'],
          const [
            ['A-014', 'Sample Senior', 'General Medicine / Consultation', 'Vital Signs', 'Waiting', 'Senior citizen'],
            ['A-013', 'Sample Patient', 'General Medicine / Consultation', 'Consultation', 'Skipped', ''],
            ['E-003', 'Sample Patient 2', 'Prenatal and Postnatal Check-up', 'Consultation', 'In service', ''],
          ],
          actions: (v) => [
            PopupMenuButton<String>(
              tooltip: 'ButtonRow for ${v[0]}',
              onSelected: (a) async {
                switch (a) {
                  case 'Set priority':
                    await openForm(context, 'Set priority for ${v[0]}', const [FullWidth(PrioritySelect())]);
                  case 'Add a service':
                    await openForm(context, 'Add a service to ${v[0]}', [AppSelect('Service', serviceNames, required: true)]);
                  case 'Put back in line':
                    notConnected(context, a);
                  default:
                    if (await askReason(context, '$a: ${v[0]}') != null && context.mounted) notConnected(context, a);
                }
              },
              itemBuilder: (_) => [
                for (final a in [
                  'Set priority',
                  'Add a service',
                  if (v[4] == 'Skipped') 'Put back in line',
                  'Patient left',
                  'Cancel visit',
                ])
                  PopupMenuItem(value: a, child: Text(a)),
              ],
            ),
          ],
        ),
      ]),
    ],
  );
}

class PatientsPage extends StatefulWidget {
  const PatientsPage({super.key});
  @override
  State<PatientsPage> createState() => _PatientsPageState();
}

class _PatientsPageState extends State<PatientsPage> {
  String _q = '';
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/patients',
    title: 'Patient records',
    subtitle: 'Basic information only.',
    children: [
      Section(
        'Search',
        [
          AppField('Name or patient number', onChanged: (v) => setState(() => _q = v.trim().toLowerCase())),
          const Gap(),
          SimpleTable(
            const ['Patient no.', 'Name', 'Birthdate', 'Barangay', 'Contact'],
            [for (final p in patients) if (p.take(2).join(' ').toLowerCase().contains(_q)) p],
            actions: (_) => [TextButton(onPressed: () => go(context, '/staff/patients/detail'), child: const Text('Open'))],
          ),
        ],
        action: FilledButton(onPressed: () => go(context, '/staff/walkin'), child: const Text('Register a patient')),
      ),
    ],
  );
}

class PatientDetailPage extends StatefulWidget {
  const PatientDetailPage({super.key});
  @override
  State<PatientDetailPage> createState() => _PatientDetailPageState();
}

class _PatientDetailPageState extends State<PatientDetailPage> {
  final _form = GlobalKey<FormState>();
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/patients/detail',
    title: 'Sample Patient',
    subtitle: 'P-000001',
    children: [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PatientFields(full: true),
            AppField('Reason for the correction', required: true),
            const Gap(),
            ButtonRow([
              FilledButton(
                onPressed: () {
                  if (_form.currentState!.validate()) notConnected(context, 'Save correction');
                },
                child: const Text('Save correction'),
              ),
            ]),
            const Gap(),
          ],
        ),
      ),
      Section('Consents', [
        SimpleTable(
          const ['Consent', 'Status', 'Given by'],
          const [
            ['Data privacy', 'Given', 'Patient'],
            ['Contact messages', 'Not given', ''],
            ['Konsulta photo', 'Not given', ''],
          ],
          actions: (c) => [
            TextButton(
              onPressed: () async {
                if (c[1] == 'Given') {
                  if (await askReason(context, 'Withdraw: ${c[0]}') != null && context.mounted) notConnected(context, 'Withdraw');
                } else {
                  await openForm(context, 'Record consent: ${c[0]}', [
                    AppField('Given by', required: true),
                    AppField('Relationship to the patient'),
                  ]);
                }
              },
              child: Text(c[1] == 'Given' ? 'Withdraw' : 'Record'),
            ),
          ],
        ),
      ]),
      const Section('Appointments and visits', [
        SimpleTable(['Reference', 'Service', 'When', 'Queue no.', 'Status'], appointments),
      ]),
    ],
  );
}

/// Fig. 13.1 to 13.3. Outside the queue.
class EmergencyPage extends StatefulWidget {
  const EmergencyPage({super.key});
  @override
  State<EmergencyPage> createState() => _EmergencyPageState();
}

class _EmergencyPageState extends State<EmergencyPage> {
  final _form = GlobalKey<FormState>();
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/emergency',
    title: 'Record an emergency',
    children: [
      const Notice('Attend to the patient first; record afterwards. Emergencies do not wait in the queue and are left out of waiting-time averages.', strong: true, icon: Icons.emergency),
      Form(
        key: _form,
        child: Section('Emergency visit', [
          FormGrid([
            AppField('Patient name or number', required: true, helper: 'Register new patients at the front desk'),
            AppSelect('Service', serviceNames, required: true),
            AppField('Arrival time', hint: 'HH:MM, empty = now'),
            AppSelect('Station attending', stations),
            AppField('Expected minutes', number: true, min: 1, max: 1440, helper: 'Moves the estimated turns of those waiting'),
          ]),
          const Gap(),
          FilledButton(
            onPressed: () {
              if (_form.currentState!.validate()) notConnected(context, 'Record emergency');
            },
            child: const Text('Record emergency'),
          ),
        ]),
      ),
      Section('Open emergencies', [
        const SimpleTable(['Patient', 'Service', 'Started', 'Expected end'], [], empty: 'None open. Closing an emergency ends its delay.'),
      ]),
    ],
  );
}

class DisruptionsPage extends StatelessWidget {
  const DisruptionsPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/disruptions',
    title: 'Disruptions',
    subtitle: 'Earthquake, outage and other interruptions. Estimated turns move by themselves.',
    children: [
      Section(
        'Open disruptions (sample)',
        [
          SimpleTable(
            const ['Kind', 'Where', 'Started', 'Expected end', 'Public message'],
            const [
              ['Power outage', 'Station 4: Pharmacy', '9:10 AM', '9:55 AM', 'Pharmacy has no power.'],
            ],
            actions: (_) => [
              TextButton(
                onPressed: () => openForm(context, 'Extend', [AppField('Minutes from now', required: true, number: true, min: 1, max: 1440)]),
                child: const Text('Extend'),
              ),
              TextButton(
                onPressed: () async {
                  if (await confirm(context, 'End this disruption?', 'Calling resumes and turns move back.', yes: 'End') && context.mounted) {
                    notConnected(context, 'End');
                  }
                },
                child: const Text('End'),
              ),
            ],
          ),
        ],
        action: FilledButton(
          onPressed: () => openForm(context, 'Start a disruption', [
            AppSelect('Kind', disruptionKinds, required: true),
            AppSelect('Where', const ['Whole RHU', ...stations], required: true),
            AppField('Expected minutes', number: true, min: 1, max: 1440, helper: 'Empty = unknown; later bookings today are marked Please reschedule'),
            const CheckItem('Stop calling patients', initial: true),
            FullWidth(AppField('Public message', required: true, helper: 'Shown to everyone. Never name a patient or condition.')),
          ], yes: 'Start'),
          child: const Text('Start a disruption'),
        ),
      ),
      Section('Paused stations', [
        SimpleTable(
          const ['Station', 'Reason', 'Since'],
          const [
            ['Station 4: Pharmacy', 'Pharmacist is out', '9:10 AM'],
          ],
          actions: (_) => [TextButton(onPressed: () => notConnected(context, 'Resume'), child: const Text('Resume'))],
        ),
      ]),
    ],
  );
}

/// Fig. 21.
class OutagePage extends StatefulWidget {
  const OutagePage({super.key});
  @override
  State<OutagePage> createState() => _OutagePageState();
}

class _OutagePageState extends State<OutagePage> {
  final _form = GlobalKey<FormState>();
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/outage',
    title: 'Encode paper records after an outage',
    children: [
      Section(
        'System outages',
        [
          const SimpleTable(['Started', 'Ended', 'Reason'], [], empty: 'None recorded.'),
        ],
        action: OutlinedButton(
          onPressed: () => openForm(context, 'Record an outage', [
            DateField('Date', required: true),
            AppField('Started (HH:MM)', required: true),
            AppField('Ended (HH:MM)', required: true),
            AppField('Reason', required: true),
          ]),
          child: const Text('Record an outage'),
        ),
      ),
      Form(
        key: _form,
        child: Section('Paper record', [
          FormGrid([
            AppField('Patient name or number', required: true),
            AppSelect('Service', serviceNames, required: true),
            DateField('Visit date', required: true),
            AppField('Paper queue number'),
            AppField('Arrival (HH:MM)', required: true),
            AppField('Completed (HH:MM)', required: true),
          ], columns: 3),
          const Gap(),
          const Text('Saved as encoded after an outage and left out of waiting-time averages. Health staff encode the clinical entries.'),
          const Gap(),
          FilledButton(
            onPressed: () {
              if (_form.currentState!.validate()) notConnected(context, 'Save paper record');
            },
            child: const Text('Save paper record'),
          ),
        ]),
      ),
    ],
  );
}

class CloseDayPage extends StatelessWidget {
  const CloseDayPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/close-day',
    title: 'Close the day',
    children: [
      const Section('Before closing (sample)', [
        InfoRow('Being served', '0'),
        InfoRow('Waiting or skipped', '2: become Not served'),
        InfoRow('Open visits', '2: become Incomplete'),
        InfoRow('Not checked in', '3: become No-show'),
        Text('Cannot close while a patient is being served. Numbers start again tomorrow.'),
      ]),
      ButtonRow([
        OutlinedButton(onPressed: () => notConnected(context, 'Mark no-shows'), child: const Text('Mark no-shows now')),
        FilledButton(
          onPressed: () async {
            if (await confirm(context, 'Close the day?', 'Open visits will be closed.', yes: 'Close the day') && context.mounted) {
              notConnected(context, 'Close the day');
            }
          },
          child: const Text('Close the day'),
        ),
      ]),
    ],
  );
}
