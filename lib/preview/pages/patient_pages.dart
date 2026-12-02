import 'package:material_ui/material_ui.dart';

import '../sample_data.dart';
import '../widgets/patient_fields.dart';
import '../widgets/shells.dart';
import '../widgets/ui.dart';

class PatientDashboardPage extends StatelessWidget {
  const PatientDashboardPage({super.key});
  @override
  Widget build(BuildContext context) => PatientPage(
    route: '/patient',
    title: 'Hello, Sample Patient',
    children: [
      const Notice('The RHU changed a schedule: IQ-000131 (Dental). Please reschedule.', strong: true, icon: Icons.warning_amber),
      FormGrid([
        Section('My queue today', [
          const InfoRow('Queue number', 'A-016'),
          const InfoRow('Service', 'General Medicine / Consultation'),
          const InfoRow('Estimated turn', '9:24 AM'),
          const InfoRow('Status', 'Booked, not checked in'),
          const Gap(),
          FilledButton(onPressed: () => go(context, '/patient/queue'), child: const Text('View my queue')),
        ]),
        Section('Upcoming appointments', [
          for (final a in appointments.take(2))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(a[1]),
              subtitle: Text('${a[2]} · ${a[0]}'),
              trailing: StatusTag(a[4] == 'Booked' ? 'Booked' : 'Reschedule'),
              onTap: () => go(context, '/patient/appointments'),
            ),
          FilledButton(onPressed: () => go(context, '/patient/book'), child: const Text('Book an appointment')),
        ]),
      ], minWidth: 320),
    ],
  );
}

/// Fig. 3: patient, purpose and service, date and slot, review.
class BookPage extends StatefulWidget {
  const BookPage({super.key});
  @override
  State<BookPage> createState() => _BookPageState();
}

class _BookPageState extends State<BookPage> {
  final _form = GlobalKey<FormState>();
  int _step = 0;
  String? _member;
  Purpose? _purpose;
  String? _service;
  DateTime? _date;
  int? _slot;

  static const _steps = ['Patient', 'Purpose of visit', 'Date and time', 'Review', 'Booked'];

  void _next() {
    if (!_form.currentState!.validate()) return;
    if (_step == 0 && _member == null) return toast(context, 'Choose who the appointment is for.');
    if (_step == 2 && _slot == null) return toast(context, 'Choose a time slot.');
    setState(() => _step++);
  }

  @override
  Widget build(BuildContext context) => PatientPage(
    route: '/patient/book',
    title: 'Book an appointment',
    subtitle: 'Step ${_step + 1} of 5: ${_steps[_step]}',
    children: [
      Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _content(context)),
      ),
      if (_step < 4)
        ButtonRow([
          if (_step > 0) OutlinedButton(onPressed: () => setState(() => _step--), child: const Text('Back')),
          FilledButton(onPressed: _next, child: Text(_step == 3 ? 'Confirm appointment' : 'Continue')),
        ]),
    ],
  );

  List<Widget> _content(BuildContext context) => switch (_step) {
    0 => [
      Section('Who is it for?', [
        Choice('Patient', [for (final m in familyMembers) m[1]], value: _member, onChanged: (v) => _member = v),
        const Gap(8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: () => go(context, '/patient/family/new'), child: const Text('Add a family member')),
        ),
        const Text('Check that the profile is up to date. It is used on every visit.'),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: () => go(context, '/patient/profile'), child: const Text('Review my profile')),
        ),
      ]),
    ],
    1 => [
      Section('Why are you visiting?', [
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
      ]),
    ],
    2 => [
      Section(serviceName(_service!), [
        SlotPicker(
          date: _date,
          slot: _slot,
          onDate: (d) => setState(() {
            _date = d;
            _slot = null;
          }),
          onSlot: (s) => setState(() => _slot = s),
        ),
      ]),
    ],
    3 => [
      if (_purpose!.urgent)
        const Notice('This may be urgent. Come to the RHU at once; do not wait for this time.', strong: true, icon: Icons.warning_amber),
      Section('Your booking', [..._summary(), const Gap(), const Text('Bring your reference number and arrive before your turn. You can be marked no-show if you are late.')]),
    ],
    _ => [
      const Notice('Preview only: nothing was booked.'),
      Section('You are booked', [
        const InfoRow('Reference', 'IQ-000123 (sample)'),
        const InfoRow('Queue number', 'A-016 (sample)'),
        ..._summary(),
        const Gap(),
        const Text('1. Arrive at the RHU on your date.\n2. Staff check your reference and identity, then check you in.\n3. Follow your number on My queue. The estimated turn can move.'),
        const Gap(),
        ButtonRow([
          FilledButton(onPressed: () => go(context, '/patient', replace: true), child: const Text('Go to my dashboard')),
          OutlinedButton(onPressed: () => go(context, '/patient/appointments', replace: true), child: const Text('My appointments')),
        ]),
      ]),
    ],
  };

  List<Widget> _summary() => [
    InfoRow('Patient', _member!),
    InfoRow('Purpose', _purpose!.label),
    InfoRow('Service', serviceName(_service!)),
    InfoRow('Date', formatDate(_date!)),
    InfoRow('Time slot', '${slots[_slot!][0]}'),
    InfoRow('Estimated turn', '${slots[_slot!][2]}'),
    const InfoRow('Place', 'RHU Luisiana'),
  ];
}

/// Fig. 4.
class AppointmentsPage extends StatelessWidget {
  const AppointmentsPage({super.key});

  Future<void> _reschedule(BuildContext context, List<String> a) async {
    DateTime? date;
    int? slot;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('Reschedule ${a[0]}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('The reference number stays the same. A new date gives a new queue number.'),
                    const Gap(),
                    SlotPicker(
                      date: date,
                      slot: slot,
                      onDate: (d) => set(() {
                        date = d;
                        slot = null;
                      }),
                      onSlot: (s) => set(() => slot = s),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Back')),
            FilledButton(
              onPressed: slot == null
                  ? null
                  : () {
                      Navigator.pop(c);
                      notConnected(context, 'Reschedule');
                    },
              child: const Text('Move booking'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PatientPage(
    route: '/patient/appointments',
    title: 'My appointments',
    children: [
      Section(
        'All appointments',
        [
          SimpleTable(
            const ['Reference', 'Service', 'When', 'Queue no.', 'Status'],
            appointments,
            actions: (a) => a[4] == 'Booked' || a[4] == 'Please reschedule'
                ? [
                    TextButton(onPressed: () => _reschedule(context, a), child: const Text('Reschedule')),
                    TextButton(
                      onPressed: () async {
                        if (await confirm(context, 'Cancel ${a[0]}?', 'The slot is given to other patients.', yes: 'Cancel appointment') &&
                            context.mounted) {
                          notConnected(context, 'Cancel');
                        }
                      },
                      child: const Text('Cancel'),
                    ),
                  ]
                : [const Text('View only')],
          ),
        ],
        action: FilledButton(onPressed: () => go(context, '/patient/book'), child: const Text('Book an appointment')),
      ),
    ],
  );
}

/// Fig. 5. The preview selector shows every state of the live card.
class MyQueuePage extends StatefulWidget {
  const MyQueuePage({super.key});
  @override
  State<MyQueuePage> createState() => _MyQueuePageState();
}

class _MyQueuePageState extends State<MyQueuePage> {
  static const _states = ['Booked', 'Waiting', 'Called', 'In service', 'Skipped', 'Delayed', 'Station paused', 'Completed', 'None today'];
  String _state = 'Waiting';

  @override
  Widget build(BuildContext context) {
    final message = switch (_state) {
      'Booked' => 'Not checked in yet. Present IQ-000123 at the front desk when you arrive.',
      'Called' => 'Now serving: please proceed to Station 1: Vital Signs.',
      'In service' => 'You are being served.',
      'Skipped' => 'Your number was skipped. Please see the station staff.',
      'Delayed' => 'The queue is delayed (for example, power outage). Your estimated turn has moved.',
      'Station paused' => 'This station is paused. You keep your place.',
      'Completed' => 'Visit completed. Thank you.',
      _ => null,
    };
    return PatientPage(
      route: '/patient/queue',
      title: 'My queue',
      children: [
        Section('Preview a state (removed once connected)', [
          Choice('State', _states, value: _state, onChanged: (v) => setState(() => _state = v ?? 'Waiting')),
        ]),
        if (_state == 'None today')
          Section('No visit today', [
            FilledButton(onPressed: () => go(context, '/patient/book'), child: const Text('Book an appointment')),
          ])
        else ...[
          if (message != null) Notice(message, strong: _state == 'Called' || _state == 'Skipped' || _state == 'Delayed'),
          Section('Sample Patient', [
            Center(child: Text('A-016', style: Theme.of(context).textTheme.displayMedium)),
            const InfoRow('Service', 'General Medicine / Consultation'),
            InfoRow('Status', _state),
            if (_state != 'Completed' && _state != 'Booked') const InfoRow('Current station', 'Station 1: Vital Signs'),
            if (_state == 'Waiting' || _state == 'Delayed' || _state == 'Station paused' || _state == 'Booked') ...[
              const InfoRow('People ahead', '2'),
              const InfoRow('Booked for', '9:24 AM'),
              InfoRow('Estimated turn', _state == 'Delayed' ? '9:55 AM' : _state == 'Station paused' ? 'Not available' : '9:24 AM'),
            ],
            const Gap(8),
            const Text('Updates by itself. Estimates can change. Family members with a visit today also appear here.'),
          ]),
        ],
      ],
    );
  }
}

class PastVisitsPage extends StatelessWidget {
  const PastVisitsPage({super.key});
  @override
  Widget build(BuildContext context) => const PatientPage(
    route: '/patient/visits',
    title: 'Past visits',
    children: [
      Section('Visits', [
        SimpleTable(
          ['Date', 'Patient', 'Service', 'Status'],
          [
            ['Oct 29', 'Sample Patient', 'Prenatal and Postnatal Check-up', 'Completed'],
            ['Sep 1', 'Sample Child', 'General Medicine / Consultation', 'Completed'],
          ],
        ),
        Text('Clinical details are kept by RHU health workers and are not shown here.'),
      ]),
    ],
  );
}

/// A page with one patient form.
class _PatientForm extends StatefulWidget {
  const _PatientForm({required this.fields, required this.action});
  final Widget fields;
  final String action;
  @override
  State<_PatientForm> createState() => _PatientFormState();
}

class _PatientFormState extends State<_PatientForm> {
  final _form = GlobalKey<FormState>();
  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.fields,
        ButtonRow([
          FilledButton(
            onPressed: () {
              if (_form.currentState!.validate()) notConnected(context, widget.action);
            },
            child: Text(widget.action),
          ),
        ]),
      ],
    ),
  );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context) => const PatientPage(
    route: '/patient/profile',
    title: 'My profile',
    subtitle: 'Patient number P-000001 (sample)',
    children: [_PatientForm(fields: PatientFields(full: true, lockIdentity: true), action: 'Save changes')],
  );
}

class FamilyPage extends StatelessWidget {
  const FamilyPage({super.key});
  @override
  Widget build(BuildContext context) => PatientPage(
    route: '/patient/family',
    title: 'Family members',
    children: [
      Section(
        'People under this login',
        [
          SimpleTable(
            const ['Patient no.', 'Name', 'Relationship', 'Age group'],
            familyMembers,
            actions: (m) => [
              TextButton(
                onPressed: () => go(context, m[2] == 'Self' ? '/patient/profile' : '/patient/family/edit'),
                child: const Text('Edit'),
              ),
            ],
          ),
        ],
        action: FilledButton(onPressed: () => go(context, '/patient/family/new'), child: const Text('Add a family member')),
      ),
    ],
  );
}

class FamilyEditPage extends StatelessWidget {
  const FamilyEditPage({super.key});
  @override
  Widget build(BuildContext context) => const PatientPage(
    route: '/patient/family/edit',
    title: 'Edit family member',
    children: [_PatientForm(fields: PatientFields(full: true, lockIdentity: true), action: 'Save changes')],
  );
}

class FamilyNewPage extends StatefulWidget {
  const FamilyNewPage({super.key});
  @override
  State<FamilyNewPage> createState() => _FamilyNewPageState();
}

class _FamilyNewPageState extends State<FamilyNewPage> {
  bool _agreed = false;
  @override
  Widget build(BuildContext context) => PatientPage(
    route: '/patient/family/new',
    title: 'Add a family member',
    children: [
      if (!_agreed)
        ConsentBox(
          who: 'I agree on their behalf',
          onAgree: () => setState(() => _agreed = true),
          onDecline: () async {
            await inform(context, 'Stopped', 'Nothing was saved. They can still be served as a walk-in.');
            if (context.mounted) go(context, '/patient/family', replace: true);
          },
        )
      else
        const _PatientForm(fields: PatientFields(full: true, relationship: true), action: 'Save family member'),
    ],
  );
}

class PatientAccountPage extends StatefulWidget {
  const PatientAccountPage({super.key});
  @override
  State<PatientAccountPage> createState() => _PatientAccountPageState();
}

class _PatientAccountPageState extends State<PatientAccountPage> {
  final _form = GlobalKey<FormState>();
  @override
  Widget build(BuildContext context) => PatientPage(
    route: '/patient/account',
    title: 'Login settings',
    children: [
      Form(
        key: _form,
        child: Section('Login names', [
          FormGrid([
            AppField('Email', required: true, validator: validEmail),
            AppField('Login mobile number', validator: validMobile),
            AppField('Username', validator: validUsername),
          ], columns: 3),
          const Gap(),
          ButtonRow([
            FilledButton(
              onPressed: () {
                if (_form.currentState!.validate()) notConnected(context, 'Save login names');
              },
              child: const Text('Save'),
            ),
            OutlinedButton(onPressed: () => go(context, '/new-password'), child: const Text('Change password')),
          ]),
        ]),
      ),
    ],
  );
}

class PatientPrivacyPage extends StatelessWidget {
  const PatientPrivacyPage({super.key});
  @override
  Widget build(BuildContext context) => PatientPage(
    route: '/patient/privacy',
    title: 'Privacy and consent',
    children: [
      const Section('My consents', [
        SimpleTable(
          ['Consent', 'Patient', 'Given', 'Status'],
          [
            ['Data privacy', 'Sample Patient', 'Sample date', 'Given'],
            ['Contact messages', 'Sample Patient', 'Sample date', 'Given'],
            ['Konsulta photo', 'Sample Patient', '', 'Not given'],
          ],
        ),
      ]),
      Section(
        'My requests',
        [
          const SimpleTable(['Request', 'Patient', 'Date', 'Status'], [], empty: 'No requests yet.'),
          const Text('The RHU verifies your identity in person before acting on a request.'),
        ],
        action: FilledButton(
          onPressed: () => openForm(context, 'New privacy request', [
            AppSelect('Patient', [for (final m in familyMembers) m[1]], required: true),
            AppSelect('Request', privacyRequestTypes, required: true),
            FullWidth(AppField('Notes', lines: 3)),
          ], yes: 'Send request'),
          child: const Text('New request'),
        ),
      ),
    ],
  );
}

const privacyRequestTypes = ['Copy of my data', 'Correct my data', 'Withdraw consent', 'Erase my data'];
