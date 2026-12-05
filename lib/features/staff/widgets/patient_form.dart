import 'package:material_ui/material_ui.dart';

import '../../../core/constants.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/auth_page.dart' show FieldPair;
import '../../../data/models/desk.dart';
import '../../../data/models/new_account.dart' show cleanNumber;
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/desk_source.dart';
import '../../../data/repositories/patient_repository.dart' show Barangay;
import 'card_check.dart';
import '../../../core/widgets/paragraph.dart';

/// Registers a new patient at the desk (walk-in, emergency, outage encoding): the privacy
/// notice read aloud and agreed first, then basic information, a guardian for minors, and the
/// PhilHealth and PWD cards. Same fields and checks as the patient site, plus "No phone".
///
/// Before a new record is made, the form looks for patients with the same first name, last name and
/// birthdate (the database's duplicate rule). If any are found, the "Possible existing record" box lets
/// the desk use that record instead ([onUseExisting]) or save a new one for a different person.
///
/// Saving is two steps (patient, then consent). If the consent step fails, the next try saves
/// only the consent, so the patient is never added twice.
class PatientForm extends StatefulWidget {
  const PatientForm({
    super.key,
    required this.source,
    required this.onSaved,
    required this.onUseExisting,
    this.channel = 'front_desk',
  });

  final DeskSource source;
  final ValueChanged<DeskPatient> onSaved;

  /// The desk chose a record that already exists, so nothing new is saved.
  final ValueChanged<DeskPatient> onUseExisting;

  /// `front_desk`, or `outage_encoding` when typing in the paper log.
  final String channel;

  @override
  State<PatientForm> createState() => _PatientFormState();
}

class _PatientFormState extends State<PatientForm> {
  final _form = GlobalKey<FormState>();
  final _text = {
    for (final k in const [
      'last_name',
      'first_name',
      'middle_name',
      'suffix',
      'birthdate',
      'contact_number',
      'outside_address',
      'street_purok',
      'guardian_name',
      'guardian_contact_number',
      'guardian_relationship',
    ])
      k: TextEditingController(),
  };
  List<Barangay>? _barangays;
  DateTime? _birthdate;
  String? _sex, _barangay, _error;
  bool _agreed = false, _noPhone = false, _busy = false, _checking = false, _tried = false;
  CardDetails _cards = const CardDetails();

  /// Set once the patient row is saved, so a retry only records the consent.
  DeskPatient? _saved;

  /// The name and birthdate the desk said belong to a different person, so they are not asked again.
  String? _differentPerson;

  @override
  void initState() {
    super.initState();
    _loadBarangays();
  }

  Future<void> _loadBarangays() async {
    try {
      final list = await widget.source.barangays();
      if (mounted) setState(() => _barangays = list);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _minor => _birthdate != null && Validators.needsGuardian(_birthdate!);
  bool get _outside => (_barangays ?? []).any((b) => b.code == _barangay && b.isOutside);
  String? _value(String key) {
    final v = key.contains('contact_number') ? cleanNumber(_text[key]!.text) : _text[key]!.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _birthdate ?? DateTime(now.year - 30),
      firstDate: DateTime(now.year - 119),
      lastDate: now,
    );
    if (date == null || !mounted) return;
    setState(() {
      _birthdate = date;
      _text['birthdate']!.text = date.toIso8601String().substring(0, 10);
    });
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    final valid = _form.currentState!.validate();
    if (!_agreed || _sex == null || !valid) return;
    if (_saved == null && !await _isNewPerson()) return;
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final patient = NewPatient(
      firstName: _value('first_name')!,
      middleName: _value('middle_name'),
      lastName: _value('last_name')!,
      suffix: _value('suffix'),
      birthdate: _birthdate!,
      sex: _sex!,
      barangayCode: _barangay!,
      outsideAddress: _outside ? _value('outside_address') : null,
      streetPurok: _value('street_purok'),
      contactNumber: _noPhone ? null : _value('contact_number'),
      noPhone: _noPhone,
      guardianName: _minor ? _value('guardian_name') : null,
      guardianContactNumber: _minor ? _value('guardian_contact_number') : null,
      guardianRelationship: _minor ? _value('guardian_relationship') : null,
      cards: _cards,
    );
    try {
      final saved = _saved ??= await widget.source.addPatient(patient, channel: widget.channel);
      await widget.source.recordConsent(
        saved.id,
        grantedBy: patient.guardianName ?? patient.fullName,
        isGuardian: patient.guardianName != null,
        channel: widget.channel,
      );
      if (mounted) widget.onSaved(saved);
    } on Object catch (e) {
      if (mounted) {
        setState(
          () => _error = _saved == null
              ? QueueActionException.unexpected(e).message
              : '${QueueActionException.unexpected(e).message} The patient is saved; saving again records the consent.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// True when no patient has the same first name, last name and birthdate, or the desk says this is a
  /// different person. False when the desk goes back, or uses the existing record instead.
  Future<bool> _isNewPerson() async {
    final first = _value('first_name')!, last = _value('last_name')!, birthdate = _birthdate!;
    final key = '${first.toLowerCase()} ${last.toLowerCase()} $birthdate';
    if (key == _differentPerson) return true;
    setState(() {
      _checking = true;
      _error = null;
    });
    var same = const <DeskPatient>[];
    try {
      bool sameName(String a, String b) => a.trim().toLowerCase() == b.toLowerCase();
      final found = await widget.source.findPatients('$first $last', birthdate: birthdate);
      same = [
        for (final p in found)
          if (sameName(p.firstName, first) && sameName(p.lastName, last)) p,
      ];
    } on Object {
      // The check could not run (offline): save anyway. The database still flags a duplicate for the admin.
    }
    if (!mounted) return false;
    setState(() => _checking = false);
    if (same.isEmpty) return true;
    final choice = await showDialog<_Choice>(context: context, builder: (_) => _ExistingRecordDialog(same));
    if (!mounted || choice == null) return false;
    if (choice.existing case final existing?) {
      widget.onUseExisting(existing);
      return false;
    }
    _differentPerson = key;
    return true;
  }

  Widget _pad(Widget child) => Padding(padding: const EdgeInsets.only(bottom: 14), child: child);

  Widget _field(String key, String label, {bool required = false, String? Function(String?)? validator}) => _pad(
    TextFormField(
      controller: _text[key],
      decoration: InputDecoration(labelText: label),
      keyboardType: key.contains('contact_number') ? TextInputType.phone : null,
      validator: validator ?? (required ? (v) => Validators.required(v, label: label) : null),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final barangays = _barangays;
    // A form reads best at a limited width, even on a wide desk screen.
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Privacy first (RA 10173): nothing is saved before the patient agrees.
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Read this to the patient (or guardian).',
                      style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Paragraph(AppText.consentNotice, style: text.bodyMedium),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _agreed,
                      onChanged: (v) => setState(() => _agreed = v ?? false),
                      title: const Text('The patient (or guardian) agrees'),
                    ),
                    if (_tried && !_agreed)
                      Paragraph(
                        'Read the notice and tick the box first',
                        style: text.bodySmall?.copyWith(color: scheme.error),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FieldPair(
                _field('last_name', 'Last name', required: true),
                _field('first_name', 'First name', required: true),
              ),
              FieldPair(_field('middle_name', 'Middle name (optional)'), _field('suffix', 'Suffix (optional)')),
              FieldPair(
                _pad(
                  TextFormField(
                    controller: _text['birthdate'],
                    decoration: InputDecoration(
                      labelText: 'Birthdate (YYYY-MM-DD)',
                      suffixIcon: IconButton(
                        tooltip: 'Choose a date',
                        icon: const Icon(Icons.calendar_today),
                        onPressed: _pickDate,
                      ),
                    ),
                    onChanged: (v) => setState(() => _birthdate = Validators.parseDate(v)),
                    validator: (v) => Validators.parseDate(v) == null && (v ?? '').trim().isNotEmpty
                        ? 'Use YYYY-MM-DD'
                        : Validators.birthdate(Validators.parseDate(v)),
                  ),
                ),
                _pad(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sex', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      SegmentedButton<String>(
                        emptySelectionAllowed: true,
                        segments: const [
                          ButtonSegment(value: 'F', label: Text('Female')),
                          ButtonSegment(value: 'M', label: Text('Male')),
                        ],
                        selected: {?_sex},
                        onSelectionChanged: (s) => setState(() => _sex = s.firstOrNull),
                      ),
                      if (_tried && _sex == null) ...[
                        const SizedBox(height: 6),
                        Paragraph('Sex is required', style: text.bodySmall?.copyWith(color: scheme.error)),
                      ],
                    ],
                  ),
                ),
              ),
              FieldPair(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!_noPhone) _field('contact_number', 'Contact number', validator: Validators.contactNumber),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _noPhone,
                      onChanged: (v) => setState(() => _noPhone = v ?? false),
                      title: const Text('No phone'),
                    ),
                  ],
                ),
                _pad(
                  barangays == null
                      ? const LinearProgressIndicator()
                      : AppDropdown<String>(
                          label: 'Barangay',
                          value: _barangay,
                          items: [for (final b in barangays) (b.code, b.name)],
                          onChanged: (v) => setState(() => _barangay = v),
                          validator: (v) => v == null ? 'Barangay is required' : null,
                        ),
                ),
              ),
              if (_outside) _field('outside_address', 'Town or city', required: true),
              _field('street_purok', 'Street or purok (optional)'),
              if (_minor) ...[
                _pad(Paragraph('A parent or guardian is required below 18.', style: text.bodyLarge)),
                _field('guardian_name', 'Guardian name', required: true),
                _field('guardian_contact_number', 'Guardian contact number', validator: Validators.contactNumber),
                _field('guardian_relationship', 'Guardian relationship (optional)'),
              ],
              const SizedBox(height: 6),
              CardCheck(initial: _cards, onChanged: (c) => _cards = c),
              const SizedBox(height: 16),
              if (_error != null) _pad(AppNotice(_error!)),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: _busy || _checking ? null : _save,
                  child: Text(_checking ? 'Checking records...' : (_busy ? 'Saving...' : 'Save patient')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the desk chose in the "Possible existing record" box: an existing record, or a new one.
class _Choice {
  const _Choice([this.existing]);

  final DeskPatient? existing;
}

/// Patients already registered with the same first name, last name and birthdate. Using one keeps all
/// the patient's visits in one record; a different person is saved as new, and the admin checks the
/// pair on the Duplicates page (database flag). Same message as the patient site's box (Fig. 25).
class _ExistingRecordDialog extends StatelessWidget {
  const _ExistingRecordDialog(this.matches);

  final List<DeskPatient> matches;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final one = matches.length == 1;
    return AlertDialog(
      title: const Text('Possible existing record'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Paragraph(
                one
                    ? 'A patient with the same name and birthdate is already registered. '
                          'If this is the same person, use their record so all their visits stay together.'
                    : '${matches.length} patients with the same name and birthdate are already registered. '
                          'If this is one of them, use their record so all their visits stay together.',
                style: text.bodyLarge,
              ),
              const SizedBox(height: 16),
              for (final p in matches)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            [
                              '${p.lastName}, ${p.firstName}',
                              if (p.middleName case final m? when m.trim().isNotEmpty) m,
                            ].join(' '),
                            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Paragraph(
                            [
                              p.patientNo,
                              if (p.birthdate != null) 'Born ${Fmt.date(p.birthdate!)}',
                              ?p.barangay,
                            ].join(' · '),
                            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          if (p.contactNumber != null || p.guardianName != null)
                            Paragraph(
                              [
                                if (p.contactNumber case final c?) 'Phone $c',
                                if (p.guardianName case final g?) 'Guardian $g',
                              ].join(' · '),
                              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                        ],
                      ),
                      FilledButton.tonal(
                        key: ValueKey('use-record-${p.id}'),
                        onPressed: () => Navigator.pop(context, _Choice(p)),
                        child: const Text('Use this record'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Paragraph(
                'A different person with the same name and birthdate? Save them as a new patient. '
                'The admin checks the two records later.',
                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
        OutlinedButton(
          key: const Key('save-as-new'),
          onPressed: () => Navigator.pop(context, const _Choice()),
          child: const Text('Save as new patient'),
        ),
      ],
    );
  }
}
