import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/i18n/language.dart';
import '../../../app/session.dart';
import '../../../core/constants.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/auth_page.dart';
import '../../../core/widgets/confirm_log_out.dart';
import '../../../data/models/new_account.dart';
import '../../../data/repositories/patient_repository.dart';
import '../../../data/supabase_client.dart';

/// Basic information of the account holder, asked once after sign-up (Fig. 2).
/// No medical history here. A name and birthdate that is already registered shows "Possible existing record" (Fig. 25);
/// the person may correct the details or confirm they are a different person. The database also flags it for the admin.
class PatientSetupScreen extends StatefulWidget {
  const PatientSetupScreen({super.key, this.repository});

  /// Replaced in tests.
  final PatientRepository? repository;

  @override
  State<PatientSetupScreen> createState() => _PatientSetupScreenState();
}

class _PatientSetupScreenState extends State<PatientSetupScreen> {
  late final PatientRepository _repository = widget.repository ?? PatientRepository(supabase);
  final _formKey = GlobalKey<FormState>();
  final _text = <String, TextEditingController>{
    for (final k in const [
      'last_name',
      'first_name',
      'middle_name',
      'suffix',
      'contact_number',
      'street_purok',
      'outside_address',
      'guardian_name',
      'guardian_contact_number',
      'guardian_relationship',
    ])
      k: TextEditingController(),
  };
  final _birthdateText = TextEditingController();
  List<Barangay>? _barangays;
  DateTime? _birthdate;
  String? _sex, _barangay, _error;
  bool _agreed = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _loadBarangays();
  }

  @override
  void dispose() {
    for (final c in [..._text.values, _birthdateText]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadBarangays() async {
    try {
      final list = await _repository.barangays();
      if (!mounted) return;
      setState(() {
        _barangays = list;
        if (list.isEmpty) _error = 'The barangay list is empty. Please tell the RHU admin.';
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'The barangay list could not be loaded. Refresh the page to try again.');
    }
  }

  bool get _minor => _birthdate != null && Validators.needsGuardian(_birthdate!);
  bool get _outside => _barangays?.any((b) => b.code == _barangay && b.isOutside) ?? false;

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
      _birthdateText.text = date.toIso8601String().substring(0, 10);
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final session = SessionScope.of(context);
    String? value(String key) {
      final v = key.contains('contact_number') ? cleanNumber(_text[key]!.text) : _text[key]!.text.trim();
      return v.isEmpty ? null : v;
    }

    final skip = {
      if (!_outside) 'outside_address',
      if (!_minor) ...['guardian_name', 'guardian_contact_number', 'guardian_relationship'],
    };
    try {
      // Fig. 25: the same name and birthdate is probably someone who is already registered. If the check itself fails
      // (offline), carry on: the save below reports a real connection problem, and the database flags duplicates anyway.
      var found = false;
      try {
        found = await _repository.possibleExistingRecord(
          firstName: value('first_name') ?? '',
          lastName: value('last_name') ?? '',
          birthdate: _birthdateText.text.trim(),
        );
      } catch (_) {}
      if (found && !_differentPerson) {
        final different = await _askPossibleExistingRecord();
        if (!mounted) return;
        if (!different) {
          setState(() => _busy = false); // stay on this page and correct the details
          return;
        }
        _differentPerson = true;
      }
      await _repository.saveOwnRecord(
        {
          for (final k in _text.keys)
            if (!skip.contains(k) && value(k) != null) k: value(k),
          'birthdate': _birthdateText.text.trim(),
          'sex': _sex,
          'barangay_psgc10': _barangay,
        },
        consentBy: _minor ? value('guardian_name')! : '${value('first_name')} ${value('last_name')}',
        isGuardian: _minor,
      );
      await session.refresh(); // The role guard then opens the patient home.
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = 'Not saved: ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _error = 'Not saved. Check your internet connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// True once the person has said they are a different person with the same name and birthdate.
  bool _differentPerson = false;

  /// The "Possible existing record" message. Returns true when they choose to continue as a different person.
  Future<bool> _askPossibleExistingRecord() async {
    final different = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Possible existing record')),
        content: Text(
          context.tr('This looks like a patient who is already registered. Correct the details instead of creating a duplicate.\n\n'
          'If you are a different person with the same name and birthdate, you may continue and the RHU will check it.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(context.tr('I am a different person'))),
          FilledButton(onPressed: () => Navigator.pop(context, false), child: Text(context.tr('Correct details'))),
        ],
      ),
    );
    return different ?? false;
  }

  Widget _pad(Widget child) => Padding(padding: const EdgeInsets.only(bottom: 14), child: child);

  Widget _field(String key, String label, {bool required = false, String? Function(String?)? validator}) => _pad(
    TextFormField(
      controller: _text[key],
      decoration: InputDecoration(labelText: context.tr(label)),
      keyboardType: key.contains('contact_number') ? TextInputType.phone : null,
      validator: validator ?? (required ? (v) => Validators.required(v, label: label) : null),
    ),
  );

  @override
  Widget build(BuildContext context) => AuthPage(
    side: AuthSide.patient,
    step: 2,
    showOther: false,
    formWidth: 760,
    title: context.tr('Your basic information'),
    subtitle: context.tr('Asked once and used on every visit. No medical questions here.'),
    children: [
      Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FieldPair(
              _field('last_name', 'Last name', required: true),
              _field('first_name', 'First name', required: true),
            ),
            FieldPair(_field('middle_name', 'Middle name (optional)'), _field('suffix', 'Suffix (optional)')),
            FieldPair(
              _pad(
                TextFormField(
                  controller: _birthdateText,
                  decoration: InputDecoration(
                    labelText: context.tr('Birthdate (YYYY-MM-DD)'),
                    suffixIcon: IconButton(
                      tooltip: context.tr('Choose a date'),
                      icon: const Icon(Icons.calendar_today),
                      onPressed: _pickDate,
                    ),
                  ),
                  onChanged: (v) => setState(() => _birthdate = _parse(v)),
                  validator: (v) => _parse(v) == null && (v ?? '').trim().isNotEmpty
                      ? translate('Use YYYY-MM-DD')
                      : Validators.birthdate(_parse(v)),
                ),
              ),
              _pad(
                AppDropdown<String>(
                  label: context.tr('Sex'),
                  value: _sex,
                  items: const [('F', 'Female'), ('M', 'Male')],
                  onChanged: (v) => setState(() => _sex = v),
                  validator: (v) => v == null ? translate('Sex is required') : null,
                ),
              ),
            ),
            FieldPair(
              _field('contact_number', 'Contact number', validator: Validators.contactNumber),
              _pad(
                AppDropdown<String>(
                  label: _barangays == null ? 'Barangay (loading...)' : 'Barangay',
                  value: _barangay,
                  items: [for (final b in _barangays ?? const <Barangay>[]) (b.code, b.name)],
                  onChanged: (v) => setState(() => _barangay = v),
                  validator: (v) => v == null ? translate('Barangay is required') : null,
                ),
              ),
            ),
            if (_outside) _field('outside_address', 'Town or city', required: true),
            _field('street_purok', 'Street or purok (optional)'),
            if (_minor) ...[
              _pad(Text(context.tr('A parent or guardian is required below 18.'))),
              _field('guardian_name', 'Guardian name', required: true),
              _field('guardian_contact_number', 'Guardian contact number', validator: Validators.contactNumber),
              _field('guardian_relationship', 'Guardian relationship (optional)'),
            ],
            Text(context.tr(AppText.consentNotice), textAlign: TextAlign.justify),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _agreed,
              onChanged: (v) => setState(() => _agreed = v ?? false),
              title: Text(_minor ? context.tr('I am the parent or guardian and I agree') : context.tr('I agree to the privacy notice')),
            ),
            if (_error != null) _pad(AppNotice(_error!)),
            FilledButton(
              onPressed: _agreed && !_busy ? _save : null,
              child: Text(_busy ? context.tr('Saving...') : context.tr('Save and continue')),
            ),
            TextButton(onPressed: () => confirmLogOut(context), child: Text(context.tr('Log out'))),
          ],
        ),
      ),
    ],
  );
}

/// A real calendar date written YYYY-MM-DD, or null.
DateTime? _parse(String? text) => Validators.parseDate(text);
