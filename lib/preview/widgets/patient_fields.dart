import 'package:material_ui/material_ui.dart';

import '../sample_data.dart';
import 'ui.dart';

const consentText =
    'The RHU collects your basic information to register you, manage your appointment and queue number, and '
    'prepare health service reports. Only authorized RHU staff can see your record. You may ask for a copy or a '
    'correction, withdraw your consent, or ask that your data be erased. (Placeholder: the final text and how long '
    'records are kept come from the RHU Data Protection Officer.)';

/// Data Privacy Act notice. Nothing may be entered before the patient agrees.
class ConsentBox extends StatelessWidget {
  const ConsentBox({super.key, required this.onAgree, required this.onDecline, this.who = 'I agree'});
  final VoidCallback onAgree, onDecline;
  final String who;

  @override
  Widget build(BuildContext context) => Section('Data Privacy Notice (RA 10173)', [
    const Text(consentText),
    const Gap(),
    ButtonRow([
      FilledButton(onPressed: onAgree, child: Text(who)),
      OutlinedButton(onPressed: onDecline, child: const Text('I do not agree')),
    ]),
  ]);
}

/// Basic patient information, the same for online, front desk and family.
/// Put it inside a [Form].
class PatientFields extends StatefulWidget {
  const PatientFields({super.key, this.full = false, this.relationship = false, this.lockIdentity = false});

  /// Adds the optional fields of the Patient Information sheet.
  final bool full;
  final bool relationship;

  /// Name and birthdate are changed by the front desk only.
  final bool lockIdentity;
  @override
  State<PatientFields> createState() => _PatientFieldsState();
}

class _PatientFieldsState extends State<PatientFields> {
  DateTime? _birthdate;
  String? _barangay;
  String? _philhealth;
  String? _pwd;

  int? get _age {
    final b = _birthdate;
    if (b == null) return null;
    final n = DateTime.now();
    return n.year - b.year - ((n.month < b.month || (n.month == b.month && n.day < b.day)) ? 1 : 0);
  }

  @override
  Widget build(BuildContext context) {
    final age = _age;
    final minor = age != null && age < 18;
    final lock = widget.lockIdentity;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Section('Personal details', [
          if (lock) const Notice('To correct the name, birthdate or sex, please ask the front desk.'),
          FormGrid([
            if (widget.relationship) AppSelect('Relationship to you', relationships, required: true),
            AppField('First name', required: !lock, enabled: !lock, initial: lock ? 'Sample' : null),
            AppField('Middle name', enabled: !lock),
            AppField('Last name', required: !lock, enabled: !lock, initial: lock ? 'Patient' : null),
            AppField('Suffix', enabled: !lock),
            if (!lock) ...[
              DateField('Birthdate', required: true, onChanged: (d) => setState(() => _birthdate = d)),
              AppSelect('Sex', const ['Male', 'Female'], required: true),
            ] else ...[
              AppField('Birthdate', enabled: false, initial: '1990-01-01'),
              AppField('Sex', enabled: false, initial: 'Female'),
            ],
            if (widget.full) ...[
              InputDecorator(
                decoration: const InputDecoration(labelText: 'Age'),
                child: Text(age == null ? 'From the birthdate' : '$age'),
              ),
              AppSelect('Civil status', civilStatuses),
              AppField('Occupation'),
              AppField('Education'),
              AppField('Religion'),
              AppField('Name of spouse'),
              AppField('Mother\'s maiden name'),
            ],
          ], columns: 3),
        ]),
        Section('Contact and address', [
          FormGrid([
            AppField('Contact number', required: true, hint: '09XX XXX XXXX', validator: validContact),
            if (widget.full) AppField('Email', validator: validEmail),
            AppSelect(
              'Barangay',
              barangayChoices,
              required: true,
              onChanged: (v) => setState(() => _barangay = v),
            ),
            AppField('Street or purok'),
            if (_barangay == outsideLuisiana) AppField('Address outside Luisiana', required: true),
            if (widget.full) ...[
              AppField('Alternate contact person'),
              AppField('Alternate contact number', validator: validContact),
              AppField('Relationship to the patient'),
            ],
          ], columns: 3),
        ]),
        if (minor)
          Section('Parent or guardian (required below 18)', [
            FormGrid([
              AppField('Guardian name', required: true),
              AppField('Guardian contact number', required: true, validator: validContact),
              AppField('Relationship'),
            ], columns: 3),
          ]),
        if (widget.full)
          Section('PhilHealth and PWD', [
            FormGrid([
              Choice(
                'PhilHealth',
                const ['Member', 'Dependent', 'None'],
                onChanged: (v) => setState(() => _philhealth = v),
              ),
              if (_philhealth == 'Member' || _philhealth == 'Dependent') ...[
                AppField('PhilHealth number', hint: 'XX-XXXXXXXXX-X'),
                AppField('Konsulta facility'),
                AppField('Konsulta facility address'),
                AppField('ATC code'),
              ],
              YesNo('Person with disability (PWD)', onChanged: (v) => setState(() => _pwd = v)),
              if (_pwd == 'Yes') ...[AppField('PWD ID number'), AppField('Type of disability')],
            ]),
          ]),
      ],
    );
  }
}

/// Date and time slot picker used for booking and rescheduling.
class SlotPicker extends StatelessWidget {
  const SlotPicker({super.key, required this.date, required this.slot, required this.onDate, required this.onSlot});
  final DateTime? date;
  final int? slot;
  final ValueChanged<DateTime> onDate;
  final ValueChanged<int> onSlot;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(width: 320, child: DateField('Date', required: true, future: true, value: date, onChanged: onDate)),
      const Gap(),
      if (date == null) const Text('Pick a date to see the time slots.'),
      if (date != null) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, s) in slots.indexed)
              ChoiceChip(
                label: Text(s[1] == 0 ? '${s[0]} (full)' : '${s[0]} (${s[1]} left)'),
                selected: slot == i,
                onSelected: s[1] == 0 ? null : (_) => onSlot(i),
              ),
          ],
        ),
        const Gap(8),
        Text(slot == null ? 'Full slots cannot be chosen.' : 'Estimated turn: ${slots[slot!][2]}'),
      ],
    ],
  );
}

/// Purpose, service, and the urgent notice.
class PurposePicker extends StatelessWidget {
  const PurposePicker({super.key, required this.purpose, required this.serviceId, required this.onPurpose, required this.onService});
  final Purpose? purpose;
  final String? serviceId;
  final ValueChanged<Purpose> onPurpose;
  final ValueChanged<String> onService;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppSelect(
        'Purpose of the visit',
        [for (final p in purposes) p.label],
        required: true,
        value: purpose?.label,
        onChanged: (v) => onPurpose(purposes.firstWhere((p) => p.label == v)),
      ),
      const Gap(),
      if (purpose?.urgent ?? false)
        const Notice(
          'This may be urgent. Please come to the RHU at once; do not wait for your booked time. Tell the front desk '
          'when you arrive. You will be attended to outside the queue.',
          strong: true,
          icon: Icons.warning_amber,
        ),
      if (purpose != null) ...[
        AppSelect(
          'Service',
          serviceNames,
          key: ValueKey(purpose!.label),
          required: true,
          value: serviceId == null ? null : serviceName(serviceId!),
          onChanged: (v) => onService(services.firstWhere((s) => s.name == v).id),
        ),
        if (serviceId != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Schedule: ${services.firstWhere((s) => s.id == serviceId).schedule}'),
          ),
        const Gap(),
        AppField(purpose!.details ? 'Details' : 'Details (optional)', required: purpose!.details, lines: 2),
      ],
    ],
  );
}
