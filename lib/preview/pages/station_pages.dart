import 'package:material_ui/material_ui.dart';

import '../sample_data.dart';
import '../widgets/shells.dart';
import '../widgets/ui.dart';

/// Fig. 11 and 12: call, recall, skip, serve, record, complete.
class StationPage extends StatefulWidget {
  const StationPage({super.key});
  @override
  State<StationPage> createState() => _StationPageState();
}

class _StationPageState extends State<StationPage> {
  String _station = stations.first;
  final _queue = [...stationQueue];
  final _skipped = <List<String>>[];
  List<String>? _current;
  bool _serving = false, _paused = false;
  int _recalls = 0;
  final _form = GlobalKey<FormState>();

  void _finish(String message) {
    setState(() {
      _current = null;
      _serving = false;
    });
    toast(context, '$message (preview)');
  }

  Future<void> _transfer() async {
    String? to;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Transfer to the correct station'),
        content: AppSelect('Station', [for (final s in stations) if (s != _station) s], onChanged: (v) => to = v),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
          FilledButton(onPressed: () => Navigator.pop(c, to != null), child: const Text('Transfer')),
        ],
      ),
    );
    if ((ok ?? false) && mounted) _finish('Transferred with the same queue number');
  }

  Future<void> _refer() async {
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Refer to another facility'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppField('Facility', required: true),
              const Gap(),
              AppField('Reason', required: true, lines: 2),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(c, true);
            },
            child: const Text('Refer and end visit'),
          ),
        ],
      ),
    );
    if ((ok ?? false) && mounted) _finish('Referred; remaining steps cancelled');
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    return StaffPage(
      route: '/staff/station',
      title: 'My station',
      subtitle: 'You see only the stations assigned to you. Sample data.',
      children: [
        Section(
          _station,
          [
            AppSelect(
              'Preview another station',
              stations,
              value: _station,
              onChanged: (v) => setState(() {
                _station = v!;
                _current = null;
                _serving = false;
              }),
            ),
          ],
          action: OutlinedButton(
            onPressed: () async {
              if (_paused) return setState(() => _paused = false);
              final reason = await askReason(context, 'Pause the station', yes: 'Pause');
              if (reason != null && mounted) setState(() => _paused = true);
            },
            child: Text(_paused ? 'Resume station' : 'Pause station'),
          ),
        ),
        if (_paused) ...[
          const Notice('Station paused. The display shows Paused and patients keep their place.', strong: true),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: ButtonRow([
              OutlinedButton(
                onPressed: () => openForm(context, 'Move waiting patients', [AppSelect('To station', [for (final s in stations) if (s != _station) s], required: true)], yes: 'Move'),
                child: const Text('Move waiting patients to another station'),
              ),
            ]),
          ),
        ],
        if (current == null)
          Section('Call', [
            FilledButton(
              onPressed: _paused || _queue.isEmpty
                  ? null
                  : () => setState(() {
                      _current = _queue.removeAt(0);
                      _recalls = 0;
                    }),
              child: Text(_queue.isEmpty ? 'No one is waiting' : 'Call next'),
            ),
          ])
        else
          Section(_serving ? 'In service' : 'Now calling', [
            Text(current[0], style: Theme.of(context).textTheme.displayMedium),
            Text('Sample Patient · ${current[1]}${current[3].isEmpty ? '' : ' · ${current[3]}'}'),
            const Text('Check the number and name privately.'),
            const Gap(),
            if (!_serving)
              ButtonRow([
                FilledButton(onPressed: () => setState(() => _serving = true), child: const Text('Patient is here: start service')),
                OutlinedButton(
                  onPressed: () {
                    setState(() => _recalls++);
                    toast(context, 'Shown again on the display. Recalls: $_recalls');
                  },
                  child: const Text('Recall'),
                ),
                OutlinedButton(
                  onPressed: () {
                    _skipped.add(current);
                    _finish('Skipped');
                  },
                  child: const Text('Skip'),
                ),
                TextButton(onPressed: _transfer, child: const Text('Wrong station: transfer')),
              ]),
          ]),
        if (_serving && current != null)
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StationForm(key: ValueKey(_station), station: stations.indexOf(_station) + 1),
                ButtonRow([
                  FilledButton(
                    onPressed: () {
                      if (_form.currentState!.validate()) {
                        _finish('Step completed');
                      } else {
                        toast(context, 'Please correct the highlighted fields.');
                      }
                    },
                    child: const Text('Save and complete step'),
                  ),
                  OutlinedButton(
                    onPressed: () => openForm(context, 'Add a service', [AppSelect('Service', serviceNames, required: true)]),
                    child: const Text('Add another service'),
                  ),
                  if (_station == stations[2]) OutlinedButton(onPressed: _refer, child: const Text('Refer to another facility')),
                  TextButton(
                    onPressed: () async {
                      if (await askReason(context, 'Patient left') != null && mounted) _finish('Visit marked Left');
                    },
                    child: const Text('Patient left'),
                  ),
                ]),
                const Gap(),
              ],
            ),
          ),
        Section('Waiting (priority first, then place in line)', [
          SimpleTable(const ['Queue no.', 'Kind', 'Waiting', 'Priority'], _queue, empty: 'No one is waiting.'),
        ]),
        Section('Skipped', [
          SimpleTable(
            const ['Queue no.', 'Kind', 'Waiting', 'Priority'],
            _skipped,
            empty: 'None.',
            actions: (s) => [
              TextButton(
                onPressed: () => setState(() {
                  _skipped.remove(s);
                  _queue.add(s);
                }),
                child: const Text('Put back in line'),
              ),
            ],
          ),
        ]),
      ],
    );
  }
}

/// The forms of one station. Every section stays optional unless the service
/// requires a diagnosis.
class StationForm extends StatelessWidget {
  const StationForm({super.key, required this.station});
  final int station;

  static const _forms = {
    1: {'Vital signs': VitalSignsForm(), 'Pedia measurements': PediaForm()},
    2: {
      'PhilHealth': PhilHealthForm(),
      'Medical history': HistoryForm(),
      'NCD high-risk': NcdForm(),
      'Women\'s health': WomenForm(),
      'Immunization': ImmunizationForm(),
    },
    3: {
      'Consultation': ConsultationForm(),
      'Physical exam': PhysicalExamForm(),
      'NCD high-risk': NcdForm(),
      'Medical history': HistoryForm(),
      'Women\'s health': WomenForm(),
      'Immunization': ImmunizationForm(),
    },
    4: {'Dispensing': DispensingForm()},
  };

  @override
  Widget build(BuildContext context) {
    final entries = _forms[station]!.entries.toList();
    return Section('Record (Station $station)', [
      const Text('Health staff only. Sections are optional. A later change needs a reason.'),
      const Gap(),
      for (final (i, e) in entries.indexed)
        ExpansionTile(
          initiallyExpanded: i == 0,
          // Keeps typed values when a section is closed.
          maintainState: true,
          title: Text(e.key),
          childrenPadding: const EdgeInsets.symmetric(vertical: 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [e.value],
        ),
    ]);
  }
}

AppField _num(String label, double min, double max) => AppField(label, number: true, min: min, max: max);

class VitalSignsForm extends StatelessWidget {
  const VitalSignsForm({super.key});
  @override
  Widget build(BuildContext context) => FormGrid([
    _num('Temperature (°C)', 30, 45),
    _num('Respiratory rate', 5, 120),
    _num('Heart rate', 20, 300),
    _num('O2 saturation (%)', 40, 100),
    _num('BP 1 systolic', 40, 300),
    _num('BP 1 diastolic', 20, 200),
    _num('BP 2 systolic', 40, 300),
    _num('BP 2 diastolic', 20, 200),
    _num('Height (cm)', 20, 250),
    _num('Weight (kg)', 0.3, 400),
    _num('Waist (cm)', 15, 250),
    _num('MUAC (cm)', 4, 80),
  ], columns: 4, minWidth: 150);
}

class PediaForm extends StatelessWidget {
  const PediaForm({super.key});
  @override
  Widget build(BuildContext context) => FormGrid([
    const Choice('Measured', ['Lying (L)', 'Standing (H)']),
    _num('Body length (cm)', 20, 150),
    _num('Head circumference (cm)', 15, 70),
    _num('Hip (cm)', 1, 250),
    _num('Limb (cm)', 1, 150),
    _num('Waist (cm)', 1, 250),
    _num('MUAC (cm)', 1, 80),
    const FullWidth(Text('Z-scores come from the WHO tables and are confirmed by staff.')),
    for (final z in ['Weight for age z', 'Height for age z', 'Weight for length z', 'Weight for height z']) _num(z, -10, 10),
    const FullWidth(CheckItem('Z-scores confirmed')),
  ], columns: 4, minWidth: 150);
}

class PhilHealthForm extends StatelessWidget {
  const PhilHealthForm({super.key});
  @override
  Widget build(BuildContext context) => FormGrid([
    const Choice('Membership found', ['Member', 'Dependent', 'None', 'Unknown']),
    const YesNo('Verified'),
    const YesNo('Health assessment done'),
    const YesNo('Photo consent given'),
    FullWidth(AppField('Remarks', lines: 2)),
  ]);
}

class HistoryForm extends StatelessWidget {
  const HistoryForm({super.key});
  @override
  Widget build(BuildContext context) => FormGrid([
    const FullWidth(MultiChoice('Past medical history', conditions)),
    const FullWidth(MultiChoice('Family history', conditions)),
    AppField('Details (allergy, cancer, others)'),
    AppField('Current medications (name, dose, how often)'),
    AppSelect('Blood type', const ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'Unknown']),
    const YesNo('Access to family planning'),
  ]);
}

class NcdForm extends StatelessWidget {
  const NcdForm({super.key});
  static const _warning = [
    'Q1. Chest pain, discomfort, pressure or heaviness',
    'Q2. Pain in the center or left of the chest, or left arm',
    'Q3. Pain when hurrying or walking uphill',
    'Q4. Stops or slows down when there is pain',
    'Q5. Relieved by rest or a tablet under the tongue',
    'Q6. Gone within 10 minutes',
    'Q7. Pain lasted 30 minutes or more',
    'Q8. Difficulty speaking, or weakness or numbness on one side',
  ];
  @override
  Widget build(BuildContext context) => FormGrid([
    const Choice('Smoking', ['Yes', 'No', 'Quit']),
    _num('Packs per year', 0, 999),
    const Choice('If quit, since', ['More than a year', 'Less than a year']),
    const Choice('Alcohol', ['Yes', 'No', 'Quit']),
    _num('Bottles per day', 0, 99),
    const YesNo('Excessive alcohol'),
    const YesNo('Sexually active'),
    const YesNo('Illicit drugs'),
    const YesNo('Eats processed food weekly'),
    const YesNo('3 servings of vegetables daily'),
    const YesNo('2 to 3 servings of fruit daily'),
    const YesNo('2.5 hours of physical activity'),
    const Choice('Diagnosed with hypertension', ['Yes', 'No', 'Don\'t know']),
    const YesNo('Hypertension: with medicine'),
    const Choice('Diagnosed with diabetes', ['Yes', 'No', 'Don\'t know']),
    const YesNo('Diabetes: with medicine'),
    const YesNo('Polyphagia'),
    const YesNo('Polydipsia'),
    const YesNo('Polyuria'),
    AppSelect('FBS or RBS', const ['FBS', 'RBS']),
    _num('FBS / RBS value', 0, 9999),
    AppSelect('FBS / RBS unit', const ['mg/dL', 'mmol/L']),
    DateField('FBS / RBS date'),
    _num('Total cholesterol', 0, 9999),
    AppSelect('Cholesterol unit', const ['mg/dL', 'mmol/L']),
    DateField('Cholesterol date'),
    AppField('Urine ketone'),
    DateField('Urine ketone date'),
    AppField('Urine protein'),
    DateField('Urine protein date'),
    const FullWidth(Text('Warning signs (asked by the nurse)')),
    for (final w in _warning) FullWidth(YesNo(w)),
    const YesNo('Angina or heart attack'),
    const YesNo('Stroke or TIA'),
    AppSelect('Risk level', const ['Below 10%', '10% to below 20%', '20% to below 30%', '30% to below 40%', '40% and above']),
    const MultiChoice('Management', ['Lifestyle', 'Medication']),
  ], columns: 3);
}

class WomenForm extends StatelessWidget {
  const WomenForm({super.key});
  @override
  Widget build(BuildContext context) => FormGrid([
    const FullWidth(Text('Menstrual history')),
    _num('Menarche (age)', 5, 25),
    _num('Pads per day', 0, 50),
    _num('Interval / cycle (days)', 1, 365),
    _num('Period duration (days)', 1, 60),
    _num('Onset of sexual intercourse (age)', 0, 120),
    DateField('Last menstrual period'),
    _num('Last menstrual period (age)', 5, 80),
    AppField('Birth control method'),
    const YesNo('Menopause'),
    const FullWidth(Text('Pregnancy history')),
    _num('Gravida', 0, 30),
    _num('Parity', 0, 30),
    AppField('Type of delivery'),
    _num('Full term', 0, 30),
    _num('Premature', 0, 30),
    _num('Abortion', 0, 30),
    _num('Living children', 0, 30),
    const YesNo('Pregnancy-induced hypertension'),
  ], columns: 3);
}

class ImmunizationForm extends StatelessWidget {
  const ImmunizationForm({super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SimpleTable(['Vaccine', 'Dose', 'Date given', 'Remarks'], [], empty: 'No doses recorded.'),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          onPressed: () => openForm(context, 'Add a dose', [
            AppSelect('Vaccine', [for (final g in vaccines.entries) for (final v in g.value) '${g.key}: $v'], required: true),
            AppField('Dose number', required: true, number: true, min: 1, max: 10),
            DateField('Date given'),
            AppField('Remarks'),
          ]),
          child: const Text('Add a dose'),
        ),
      ),
    ],
  );
}

class PhysicalExamForm extends StatelessWidget {
  const PhysicalExamForm({super.key});
  @override
  Widget build(BuildContext context) => FormGrid([
    AppField('Visual acuity, right'),
    AppField('Visual acuity, left'),
    const FullWidth(Choice('General survey', ['Awake and alert', 'Altered sensorium'])),
    for (final g in examFindings.entries) ...[
      FullWidth(MultiChoice(g.key, g.value)),
      FullWidth(AppField('${g.key}: specify')),
    ],
    FullWidth(AppField('Remarks', lines: 2)),
  ]);
}

class ConsultationForm extends StatelessWidget {
  const ConsultationForm({super.key});
  @override
  Widget build(BuildContext context) => FormGrid([
    const FullWidth(Notice('Only staff with the diagnosis permission can save this section.')),
    AppField('Subjective', lines: 3),
    AppField('Objective', lines: 3),
    AppField('Assessment', lines: 3),
    AppField('Plan / actions taken', lines: 3),
    // Sample list; the 42 FHSIS categories come from ref_morbidity_fhsis42.
    AppSelect('Diagnosis category (FHSIS)', const ['Acute Respiratory Infection', 'Hypertension', 'Animal Bite', 'Other']),
    AppField('ICD-10 code'),
    const YesNo('Medicine prescribed (No removes the Pharmacy step)'),
    AppField('Service notes', lines: 2),
  ]);
}

class DispensingForm extends StatelessWidget {
  const DispensingForm({super.key});
  @override
  Widget build(BuildContext context) => FormGrid([
    const YesNo('Medicine dispensed'),
    AppField('Remarks'),
  ]);
}

/// Fig. 14: same-day corrections.
class CorrectionsPage extends StatelessWidget {
  const CorrectionsPage({super.key});
  @override
  Widget build(BuildContext context) => StaffPage(
    route: '/staff/corrections',
    title: 'Corrections',
    subtitle: 'Your own entries today. A reason is required and kept in the audit log.',
    children: [
      Section('Station steps (sample)', [
        SimpleTable(
          const ['Queue no.', 'Station', 'Status', 'Time'],
          const [
            ['A-012', 'Vital Signs', 'Completed', '9:05 AM'],
            ['A-011', 'Vital Signs', 'Skipped', '8:55 AM'],
          ],
          actions: (r) => [
            TextButton(
              onPressed: () async {
                if (await askReason(context, r[2] == 'Skipped' ? 'Restore ${r[0]} to its original place' : 'Reopen ${r[0]}') != null && context.mounted) {
                  notConnected(context, 'Correction');
                }
              },
              child: Text(r[2] == 'Skipped' ? 'Restore' : 'Reopen'),
            ),
          ],
        ),
      ]),
      Section('Clinical entries (sample)', [
        SimpleTable(
          const ['Queue no.', 'Form', 'Saved'],
          const [
            ['A-012', 'Vital signs', '9:05 AM'],
          ],
          actions: (r) => [
            TextButton(
              onPressed: () => openForm(context, 'Correct ${r[1]}', [
                const FullWidth(VitalSignsForm()),
                FullWidth(AppField('Reason for the correction', required: true)),
              ]),
              child: const Text('Correct'),
            ),
          ],
        ),
      ]),
    ],
  );
}
