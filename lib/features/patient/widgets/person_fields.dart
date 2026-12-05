import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/paragraph.dart';

/// Birthdate as month, day and year: the way people in the Philippines say it ("Enero 5, 1958"), so nobody has
/// to type a computer date format or scroll a calendar back many years. Owner: Jane Arianne A. Gaela.
///
/// [onChanged] gets the date once all three parts make a real date, otherwise null.
class BirthdateField extends StatefulWidget {
  const BirthdateField({super.key, this.initial, required this.onChanged});

  final DateTime? initial;
  final ValueChanged<DateTime?> onChanged;

  static const months = [
    'January', 'February', 'March', 'April', 'May', 'June', //
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  @override
  State<BirthdateField> createState() => _BirthdateFieldState();
}

class _BirthdateFieldState extends State<BirthdateField> {
  int? _month;
  late final TextEditingController _day, _year;

  @override
  void initState() {
    super.initState();
    final d = widget.initial;
    _month = d?.month;
    _day = TextEditingController(text: d == null ? '' : '${d.day}');
    _year = TextEditingController(text: d == null ? '' : '${d.year}');
  }

  @override
  void dispose() {
    _day.dispose();
    _year.dispose();
    super.dispose();
  }

  bool get _empty => _month == null && _day.text.trim().isEmpty && _year.text.trim().isEmpty;

  DateTime? get _date => Validators.dateFromParts(year: _year.text, month: _month, day: _day.text);

  void _changed(FormFieldState<DateTime> field) {
    field.didChange(_date);
    widget.onChanged(_date);
  }

  String? _validate() {
    if (_empty) return translate('Birthdate is required');
    if (_date == null) return translate('Choose the month, then type the day and the 4-digit year, for example 5 and 1958.');
    return Validators.birthdate(_date);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return FormField<DateTime>(
      initialValue: widget.initial,
      validator: (_) => _validate(),
      builder: (field) {
        Widget number(TextEditingController c, String label, int digits) => TextField(
          controller: c,
          decoration: InputDecoration(
            labelText: context.tr(label),
            // The red edge follows the whole birthdate's message, shown once under the three parts.
            enabledBorder: field.hasError
                ? OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: scheme.error))
                : null,
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(digits)],
          onChanged: (_) => _changed(field),
        );
        final month = AppDropdown<int>(
          label: 'Month',
          value: _month,
          items: [for (final (i, m) in BirthdateField.months.indexed) (i + 1, context.tr(m))],
          onChanged: (v) {
            setState(() => _month = v);
            _changed(field);
          },
        );
        final day = number(_day, 'Day', 2);
        final year = number(_year, 'Year', 4);
        return Semantics(
          container: true,
          label: context.tr('Birthdate'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.tr('Birthdate'), style: text.titleSmall),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, box) => box.maxWidth >= 460 * MediaQuery.textScalerOf(context).scale(16) / 16
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: month),
                          const SizedBox(width: 12),
                          Expanded(flex: 2, child: day),
                          const SizedBox(width: 12),
                          Expanded(flex: 3, child: year),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          month,
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: day),
                              const SizedBox(width: 12),
                              Expanded(child: year),
                            ],
                          ),
                        ],
                      ),
              ),
              if (field.hasError) ...[
                const SizedBox(height: 6),
                Paragraph(field.errorText!, style: text.bodyMedium?.copyWith(color: scheme.error)),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Female or Male as two large choices: one tap, both always in view.
class SexChoice extends StatelessWidget {
  const SexChoice({super.key, required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return FormField<String>(
      initialValue: value,
      validator: (_) => value == null ? translate('Sex is required') : null,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(context.tr('Sex'), style: text.titleSmall)),
          const SizedBox(height: 4),
          RadioGroup<String>(
            groupValue: value,
            onChanged: (v) {
              field.didChange(v);
              onChanged(v);
            },
            child: LayoutBuilder(
              builder: (context, box) {
                final choices = [
                  for (final (code, label) in const [('F', 'Female'), ('M', 'Male')])
                    RadioListTile<String>(
                      value: code,
                      contentPadding: EdgeInsets.zero,
                      title: Paragraph(context.tr(label), style: text.bodyLarge),
                    ),
                ];
                return box.maxWidth >= 300 * MediaQuery.textScalerOf(context).scale(16) / 16
                    ? Row(children: [for (final c in choices) Expanded(child: c)])
                    : Column(children: choices);
              },
            ),
          ),
          if (field.hasError) Paragraph(field.errorText!, style: text.bodyMedium?.copyWith(color: scheme.error)),
        ],
      ),
    );
  }
}
