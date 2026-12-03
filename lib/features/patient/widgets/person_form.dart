import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/auth_page.dart' show FieldPair;
import '../../../data/models/new_account.dart' show cleanNumber;
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/patient_repository.dart';

/// Basic information of one person: the account holder (Account page) or a family member (Family pages).
/// Same fields and checks as registration (Fig. 2). Basic information only: no medical questions.
///
/// [onSubmit] gets the values named like the `patients` columns. It may throw [PortalException];
/// its message is shown above the button and the form stays filled in.
class PersonForm extends StatefulWidget {
  const PersonForm({
    super.key,
    required this.barangays,
    required this.submitLabel,
    required this.onSubmit,
    this.initial,
    this.holder,
    this.askRelationship = false,
    this.verifyNote,
  });

  final List<Barangay> barangays;
  final String submitLabel;
  final Future<void> Function(Map<String, dynamic> details) onSubmit;

  /// Set when editing someone who already exists.
  final Person? initial;

  /// The account holder, so a new minor's guardian is filled in for them.
  final Person? holder;

  /// Ask how the person is related to the account holder (new family member).
  final bool askRelationship;

  /// A line under the name and birthdate fields, for example that changes may need front-desk verification.
  final String? verifyNote;

  @override
  State<PersonForm> createState() => _PersonFormState();
}

class _PersonFormState extends State<PersonForm> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _text;
  late final TextEditingController _birthdateText;
  DateTime? _birthdate;
  String? _sex, _barangay, _relationship, _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    final h = widget.holder;
    final initial = <String, String?>{
      'last_name': p?.lastName,
      'first_name': p?.firstName,
      'middle_name': p?.middleName,
      'suffix': p?.suffix,
      'contact_number': p?.contactNumber ?? h?.contactNumber,
      'street_purok': p?.streetPurok ?? h?.streetPurok,
      'outside_address': p?.outsideAddress ?? h?.outsideAddress,
      'guardian_name': p?.guardianName ?? (p == null ? h?.fullName : null),
      'guardian_contact_number': p?.guardianContactNumber ?? (p == null ? h?.contactNumber : null),
      'guardian_relationship': p?.guardianRelationship,
    };
    _text = {for (final e in initial.entries) e.key: TextEditingController(text: e.value ?? '')};
    _birthdate = p?.birthdate;
    _birthdateText = TextEditingController(
      text: _birthdate == null ? '' : _birthdate!.toIso8601String().substring(0, 10),
    );
    _sex = p?.sex;
    _barangay = p?.barangayCode ?? (p == null ? h?.barangayCode : null);
    _relationship = p?.isHolder == true ? null : p?.relationship;
  }

  @override
  void dispose() {
    for (final c in [..._text.values, _birthdateText]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _minor => _birthdate != null && Validators.needsGuardian(_birthdate!);
  bool get _outside => widget.barangays.any((b) => b.code == _barangay && b.isOutside);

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

  String? _value(String key) {
    final v = key.contains('contact_number') ? cleanNumber(_text[key]!.text) : _text[key]!.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final details = <String, dynamic>{
      for (final k in const ['last_name', 'first_name', 'middle_name', 'suffix', 'contact_number', 'street_purok'])
        k: _value(k),
      'birthdate': _birthdateText.text.trim(),
      'sex': _sex,
      'barangay_psgc10': _barangay,
      // Fields that do not apply are cleared so old answers do not stay behind.
      'outside_address': _outside ? _value('outside_address') : null,
      'guardian_name': _minor ? _value('guardian_name') : null,
      'guardian_contact_number': _minor ? _value('guardian_contact_number') : null,
      'guardian_relationship': _minor ? _value('guardian_relationship') : null,
      if (widget.askRelationship) 'relationship_to_holder': _relationship,
    };
    try {
      await widget.onSubmit(details);
    } on PortalException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Not saved. Check your internet connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.askRelationship)
            _pad(
              AppDropdown<String>(
                label: context.tr('Relationship to you'),
                value: _relationship,
                items: Person.relationshipChoices,
                onChanged: (v) => setState(() => _relationship = v),
                validator: (v) => v == null ? translate('Relationship is required') : null,
              ),
            ),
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
                onChanged: (v) => setState(() => _birthdate = Validators.parseDate(v)),
                validator: (v) => Validators.parseDate(v) == null && (v ?? '').trim().isNotEmpty
                    ? translate('Use YYYY-MM-DD')
                    : Validators.birthdate(Validators.parseDate(v)),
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
          if (widget.verifyNote != null)
            _pad(Text(context.tr(widget.verifyNote!), style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant))),
          FieldPair(
            _field('contact_number', 'Contact number', validator: Validators.contactNumber),
            _pad(
              AppDropdown<String>(
                label: context.tr('Barangay'),
                value: _barangay,
                items: [for (final b in widget.barangays) (b.code, b.name)],
                onChanged: (v) => setState(() => _barangay = v),
                validator: (v) => v == null ? translate('Barangay is required') : null,
              ),
            ),
          ),
          if (_outside) _field('outside_address', 'Town or city', required: true),
          _field('street_purok', 'Street or purok (optional)'),
          if (_minor) ...[
            _pad(Text(context.tr('A parent or guardian is required below 18.'), style: text.bodyLarge)),
            _field('guardian_name', 'Guardian name', required: true),
            _field('guardian_contact_number', 'Guardian contact number', validator: Validators.contactNumber),
            _field('guardian_relationship', 'Guardian relationship (optional)'),
          ],
          if (_error != null) _pad(AppNotice(_error!)),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? context.tr('Saving...') : widget.submitLabel)),
        ],
      ),
    );
  }
}
