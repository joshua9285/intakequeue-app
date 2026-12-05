import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart' show SectionCard;
import '../../../data/models/service_record.dart';
import '../../../data/models/station_queue.dart' show QueueActionException;
import '../widgets/reason_dialog.dart';
import '../../../core/widgets/paragraph.dart';

/// Saves one station's record. [reason] is set when a saved record is changed (database rule).
typedef SaveRecord<T> = Future<void> Function(T value, String? reason);

/// What the four station forms share: Save, a correction reason when a saved record changes,
/// errors in plain words, and telling the page when there is something not saved yet.
mixin _RecordForm<W extends StatefulWidget, T> on State<W> {
  final formKey = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  String? done;

  T? get saved;
  SaveRecord<T> get onSave;
  ValueChanged<bool> get onDirty;
  bool get enabled;

  /// The values on screen now.
  T current();

  bool _wasDirty = false;

  /// Call after every change, so Finish can warn about values not saved yet.
  void changed() {
    final dirty = current() != saved;
    if (dirty != _wasDirty) {
      _wasDirty = dirty;
      onDirty(dirty);
    }
    if (done != null || error != null) {
      setState(() {
        done = null;
        error = null;
      });
    }
  }

  Future<void> save() async {
    if (busy || !(formKey.currentState?.validate() ?? false)) return;
    final value = current();
    if (value == saved) {
      setState(() => done = 'Nothing changed.');
      return;
    }
    String? reason;
    if (saved != null) {
      reason = await askReason(
        context,
        title: 'Why change the saved record?',
        yes: 'Save change',
        note: 'The first values and the reason stay in the history.',
        hint: 'For example: typing error',
      );
      if (reason == null || !mounted) return;
    }
    setState(() {
      busy = true;
      error = null;
      done = null;
    });
    try {
      await onSave(value, reason);
      if (!mounted) return;
      _wasDirty = false;
      onDirty(false);
      setState(() => done = 'Saved.');
    } on Object catch (e) {
      if (mounted) setState(() => error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget footer(String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (error != null) ...[const SizedBox(height: 16), AppNotice(error!)],
      if (done != null) ...[const SizedBox(height: 16), SavedNote(done!)],
      const SizedBox(height: 20),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(
          onPressed: enabled && !busy ? save : null,
          child: busy
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(saved == null ? label : 'Save change'),
        ),
      ),
    ],
  );
}

/// "Saved." with a check, in the completed colour.
class SavedNote extends StatelessWidget {
  const SavedNote(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          ExcludeSemantics(child: Icon(Icons.check_circle_outline, color: c.completed)),
          const SizedBox(width: 10),
          Expanded(child: Paragraph(message, style: Theme.of(context).textTheme.bodyLarge)),
        ],
      ),
    );
  }
}

/// A short line under a form's title.
Widget _lead(BuildContext context, String text) => Paragraph(
  text,
  style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
);

/// Yes / No (and optionally a third choice) as one segmented control, with its question above it.
class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.question,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.enabled,
    this.errorText,
  });

  final String question;
  final List<(T, String)> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final bool enabled;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(question, style: text.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<T>(
          showSelectedIcon: false,
          // Same size as the other buttons on the page, so it reads as a real choice.
          style: SegmentedButton.styleFrom(
            textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            minimumSize: const Size(88, 48),
          ),
          emptySelectionAllowed: true,
          segments: [for (final (v, label) in options) ButtonSegment(value: v, label: Text(label))],
          selected: {?value},
          onSelectionChanged: enabled
              ? (s) {
                  if (s.isNotEmpty) onChanged(s.first);
                }
              : null,
        ),
        if (errorText != null) ...[
          const SizedBox(height: 6),
          Paragraph(errorText!, style: text.bodySmall?.copyWith(color: scheme.error)),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------------ Station 1: Vital Signs

class VitalsForm extends StatefulWidget {
  const VitalsForm({
    super.key,
    required this.saved,
    required this.onSave,
    required this.onDirty,
    required this.enabled,
  });

  final VitalSigns? saved;
  final SaveRecord<VitalSigns> onSave;
  final ValueChanged<bool> onDirty;
  final bool enabled;

  /// Empty is allowed (every field is optional). Otherwise a number within the plausible range.
  static String? check(String? value, ({num min, num max}) range, String unit, {bool whole = false}) {
    final t = (value ?? '').trim();
    if (t.isEmpty) return null;
    final n = num.tryParse(t);
    if (n == null || (whole && n is! int)) return whole ? 'Type a whole number' : 'Type a number';
    if (n < range.min || n > range.max) return 'Check the value: ${range.min} to ${range.max} $unit';
    return null;
  }

  @override
  State<VitalsForm> createState() => _VitalsFormState();
}

class _VitalsFormState extends State<VitalsForm> with _RecordForm<VitalsForm, VitalSigns> {
  late final _sys = TextEditingController(text: _show(widget.saved?.systolic));
  late final _dia = TextEditingController(text: _show(widget.saved?.diastolic));
  late final _temp = TextEditingController(text: _show(widget.saved?.temperatureC));
  late final _pulse = TextEditingController(text: _show(widget.saved?.pulse));
  late final _rr = TextEditingController(text: _show(widget.saved?.respiratoryRate));
  late final _weight = TextEditingController(text: _show(widget.saved?.weightKg));
  late final _height = TextEditingController(text: _show(widget.saved?.heightCm));

  static String _show(num? v) => v == null ? '' : '$v';

  @override
  VitalSigns? get saved => widget.saved;
  @override
  SaveRecord<VitalSigns> get onSave => widget.onSave;
  @override
  ValueChanged<bool> get onDirty => widget.onDirty;
  @override
  bool get enabled => widget.enabled;

  @override
  VitalSigns current() {
    int? i(TextEditingController c) => int.tryParse(c.text.trim());
    double? d(TextEditingController c) => double.tryParse(c.text.trim());
    return VitalSigns(
      systolic: i(_sys),
      diastolic: i(_dia),
      temperatureC: d(_temp),
      pulse: i(_pulse),
      respiratoryRate: i(_rr),
      weightKg: d(_weight),
      heightCm: d(_height),
    );
  }

  @override
  void dispose() {
    for (final c in [_sys, _dia, _temp, _pulse, _rr, _weight, _height]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(
    TextEditingController c,
    String label,
    String unit,
    ({num min, num max}) range, {
    bool whole = true,
    String? Function(String?)? extra,
  }) => TextFormField(
    controller: c,
    enabled: widget.enabled,
    // The unit is in the label, so it shows before anything is typed.
    decoration: InputDecoration(labelText: '$label ($unit)'),
    keyboardType: TextInputType.numberWithOptions(decimal: !whole),
    textInputAction: TextInputAction.next,
    onChanged: (_) => changed(),
    validator: (v) => VitalsForm.check(v, range, unit, whole: whole) ?? extra?.call(v),
  );

  /// Both blood pressure numbers or neither, and the upper one higher.
  String? _pairCheck(bool upper) {
    final s = _sys.text.trim(), d = _dia.text.trim();
    if (s.isEmpty != d.isEmpty) return (upper ? s : d).isEmpty ? 'Type both numbers, or neither' : null;
    final si = int.tryParse(s), di = int.tryParse(d);
    if (upper && si != null && di != null && si <= di) return 'Must be higher than the lower number';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // Fields in rows of equal width; a lone field on a phone takes the whole row.
    Widget row(List<Widget> fields) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, f) in fields.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: f)],
      ],
    );
    final sys = _field(_sys, 'Upper', 'mmHg', VitalRanges.systolic, extra: (_) => _pairCheck(true));
    final dia = _field(_dia, 'Lower', 'mmHg', VitalRanges.diastolic, extra: (_) => _pairCheck(false));
    final temp = _field(_temp, 'Temperature', '°C', VitalRanges.temperatureC, whole: false);
    final pulse = _field(_pulse, 'Pulse', 'per min', VitalRanges.pulse);
    final rr = _field(_rr, 'Breaths', 'per min', VitalRanges.respiratoryRate);
    final weight = _field(_weight, 'Weight', 'kg', VitalRanges.weightKg, whole: false);
    final height = _field(_height, 'Height', 'cm', VitalRanges.heightCm, whole: false);
    return SectionCard(
      title: 'Vital signs',
      children: [
        _lead(context, 'Every field is optional. Leave a field empty when it was not taken.'),
        const SizedBox(height: 20),
        Form(
          key: formKey,
          child: LayoutBuilder(
            builder: (context, size) {
              final wide = size.maxWidth >= 480;
              final rows = [
                [sys, dia],
                if (wide)
                  [temp, pulse, rr]
                else ...[
                  [temp, pulse],
                  [rr],
                ],
                [weight, height],
              ];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Blood pressure, upper over lower (as in 120/80)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  for (final (i, r) in rows.indexed) ...[if (i > 0) const SizedBox(height: 16), row(r)],
                ],
              );
            },
          ),
        ),
        footer('Save vital signs'),
      ],
    );
  }
}

// ------------------------------------------------------------------ Station 2: PhilHealth and assessment

class AssessmentForm extends StatefulWidget {
  const AssessmentForm({
    super.key,
    required this.saved,
    required this.onSave,
    required this.onDirty,
    required this.enabled,
  });

  final AssessmentRecord? saved;
  final SaveRecord<AssessmentRecord> onSave;
  final ValueChanged<bool> onDirty;
  final bool enabled;

  @override
  State<AssessmentForm> createState() => _AssessmentFormState();
}

class _AssessmentFormState extends State<AssessmentForm> with _RecordForm<AssessmentForm, AssessmentRecord> {
  late Membership _membership = widget.saved?.membership ?? Membership.unknown;
  late bool _verified = widget.saved?.verified ?? false;
  late bool _assessed = widget.saved?.assessmentDone ?? false;

  /// 1 yes, 0 no, -1 not asked.
  late int _photo = switch (widget.saved?.photoConsent) {
    true => 1,
    false => 0,
    null => -1,
  };

  @override
  AssessmentRecord? get saved => widget.saved;
  @override
  SaveRecord<AssessmentRecord> get onSave => widget.onSave;
  @override
  ValueChanged<bool> get onDirty => widget.onDirty;
  @override
  bool get enabled => widget.enabled;

  @override
  AssessmentRecord current() => AssessmentRecord(
    membership: _membership,
    verified: _verified,
    assessmentDone: _assessed,
    photoConsent: _photo < 0 ? null : _photo == 1,
  );

  void _set(VoidCallback f) {
    setState(f);
    changed();
  }

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'PhilHealth and assessment',
    children: [
      _lead(context, 'Status only. A patient who is not a member is still served, and no photo is stored here.'),
      const SizedBox(height: 20),
      Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDropdown<Membership>(
              label: 'PhilHealth membership found',
              value: _membership,
              items: [for (final m in Membership.values) (m, m.label)],
              onChanged: widget.enabled ? (m) => _set(() => _membership = m ?? Membership.unknown) : (_) {},
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Checked in the PhilHealth Check Utility'),
              value: _verified,
              onChanged: widget.enabled ? (v) => _set(() => _verified = v) : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Health assessment done'),
              value: _assessed,
              onChanged: widget.enabled ? (v) => _set(() => _assessed = v) : null,
            ),
            const SizedBox(height: 12),
            _Choice<int>(
              question: 'Photo consent',
              options: const [(1, 'Given'), (0, 'Refused'), (-1, 'Not asked')],
              value: _photo,
              enabled: widget.enabled,
              onChanged: (v) => _set(() => _photo = v),
            ),
          ],
        ),
      ),
      footer('Save assessment'),
    ],
  );
}

// ------------------------------------------------------------------ Station 3: Consultation

class ConsultationForm extends StatefulWidget {
  const ConsultationForm({
    super.key,
    required this.saved,
    required this.categories,
    required this.requiresDiagnosis,
    required this.onSave,
    required this.onDirty,
    required this.enabled,
  });

  final ConsultationRecord? saved;
  final List<DiagnosisCategory> categories;

  /// True when a service of the visit cannot finish Consultation without a category.
  final bool requiresDiagnosis;
  final SaveRecord<ConsultationRecord> onSave;
  final ValueChanged<bool> onDirty;
  final bool enabled;

  @override
  State<ConsultationForm> createState() => _ConsultationFormState();
}

class _ConsultationFormState extends State<ConsultationForm> with _RecordForm<ConsultationForm, ConsultationRecord> {
  late String? _diagnosis = widget.saved?.diagnosisId;
  late bool? _medicine = widget.saved?.medicinePrescribed;
  bool _askedMedicine = false;

  @override
  ConsultationRecord? get saved => widget.saved;
  @override
  SaveRecord<ConsultationRecord> get onSave => widget.onSave;
  @override
  ValueChanged<bool> get onDirty => widget.onDirty;
  @override
  bool get enabled => widget.enabled;

  @override
  ConsultationRecord current() => ConsultationRecord(diagnosisId: _diagnosis, medicinePrescribed: _medicine);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return SectionCard(
      title: 'Consultation',
      children: [
        _lead(context, 'The health professional chooses the category. The system does not diagnose.'),
        const SizedBox(height: 20),
        Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownMenuFormField<String>(
                key: const Key('diagnosis'),
                initialSelection: _diagnosis,
                enabled: widget.enabled,
                label: Text(widget.requiresDiagnosis ? 'Diagnosis category' : 'Diagnosis category (optional)'),
                helperText: 'Type to search the ${widget.categories.length} categories',
                expandedInsets: EdgeInsets.zero,
                menuHeight: 340,
                enableFilter: true,
                requestFocusOnTap: true,
                dropdownMenuEntries: [for (final c in widget.categories) DropdownMenuEntry(value: c.id, label: c.name)],
                onSelected: (v) {
                  setState(() => _diagnosis = v);
                  changed();
                },
                validator: (v) =>
                    widget.requiresDiagnosis && (v ?? _diagnosis) == null ? 'Choose the diagnosis category' : null,
              ),
              const SizedBox(height: 24),
              _Choice<bool>(
                question: 'Medicine prescribed?',
                options: const [(true, 'Yes'), (false, 'No')],
                value: _medicine,
                enabled: widget.enabled,
                errorText: _askedMedicine && _medicine == null ? 'Choose Yes or No' : null,
                onChanged: (v) {
                  setState(() => _medicine = v);
                  changed();
                },
              ),
              const SizedBox(height: 8),
              Paragraph(
                _medicine == false
                    ? 'Pharmacy is skipped when you finish this station (Not needed: no medicine prescribed).'
                    : 'The prescription stays on paper. With No, Pharmacy is skipped.',
                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        footer('Save consultation'),
      ],
    );
  }

  @override
  Future<void> save() async {
    setState(() => _askedMedicine = true);
    if (_medicine == null) {
      formKey.currentState?.validate();
      return;
    }
    await super.save();
  }
}

// ------------------------------------------------------------------ Station 4: Pharmacy

class PharmacyForm extends StatefulWidget {
  const PharmacyForm({
    super.key,
    required this.saved,
    required this.onSave,
    required this.onDirty,
    required this.enabled,
  });

  final bool? saved;
  final SaveRecord<bool> onSave;
  final ValueChanged<bool> onDirty;
  final bool enabled;

  @override
  State<PharmacyForm> createState() => _PharmacyFormState();
}

class _PharmacyFormState extends State<PharmacyForm> with _RecordForm<PharmacyForm, bool> {
  late bool? _given = widget.saved;

  @override
  bool? get saved => widget.saved;
  @override
  SaveRecord<bool> get onSave => widget.onSave;
  @override
  ValueChanged<bool> get onDirty => widget.onDirty;
  @override
  bool get enabled => widget.enabled;

  /// Only called after the form checked that a choice was made.
  @override
  bool current() => _given ?? false;

  @override
  void changed() {
    if (_given != null) super.changed();
  }

  @override
  Future<void> save() async {
    if (_given == null) {
      setState(() => error = 'Choose Yes or No.');
      return;
    }
    await super.save();
  }

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Pharmacy',
    children: [
      _lead(context, 'Medicine is given against the paper prescription. Only that it was given is recorded here.'),
      const SizedBox(height: 20),
      Form(
        key: formKey,
        child: _Choice<bool>(
          question: 'Medicine given?',
          options: const [(true, 'Yes'), (false, 'No')],
          value: _given,
          enabled: widget.enabled,
          onChanged: (v) {
            setState(() => _given = v);
            changed();
          },
        ),
      ),
      footer('Save'),
    ],
  );
}
