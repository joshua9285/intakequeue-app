import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Opens a page by its route name.
void go(BuildContext context, String route, {bool replace = false}) {
  if (replace) {
    Navigator.of(context).pushReplacementNamed(route);
  } else {
    Navigator.of(context).pushNamed(route);
  }
}

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Placeholder for an action that is not connected to the database yet.
void notConnected(BuildContext context, String action) =>
    toast(context, '$action: not connected yet. Nothing was saved.');

Future<void> inform(BuildContext context, String title, String message, {String button = 'Done'}) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    title: Text(title),
    content: Text(message),
    actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(button))],
  ),
);

Future<bool> confirm(BuildContext context, String title, String message, {String yes = 'Confirm'}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

/// Asks for a required reason. Returns null when cancelled.
Future<String?> askReason(BuildContext context, String title, {String yes = 'Save'}) {
  final key = GlobalKey<FormState>();
  var reason = '';
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Form(
        key: key,
        child: AppField('Reason', required: true, lines: 2, onChanged: (v) => reason = v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Back')),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) Navigator.pop(c, reason);
          },
          child: Text(yes),
        ),
      ],
    ),
  );
}

/// Opens a form in a dialog. [children] are laid out in two columns.
Future<void> openForm(BuildContext context, String title, List<Widget> children, {String yes = 'Save'}) {
  final key = GlobalKey<FormState>();
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Form(key: key, child: FormGrid(children)),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!key.currentState!.validate()) return;
            Navigator.pop(c);
            notConnected(context, title);
          },
          child: Text(yes),
        ),
      ],
    ),
  );
}

class Gap extends StatelessWidget {
  const Gap([this.size = 16, Key? key]) : super(key: key);
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(height: size, width: size);
}

/// A titled white box.
class Section extends StatelessWidget {
  const Section(this.title, this.children, {super.key, this.action});
  final String title;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
                ?action,
              ],
            ),
            const Gap(12),
            ...children,
          ],
        ),
      ),
    ),
  );
}

/// Plain information box.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.strong = false, this.icon = Icons.info_outline});
  final String text;
  final bool strong;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final color = strong ? Colors.white : AppColors.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: strong ? AppColors.dark : AppColors.line,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const Gap(8),
          Expanded(child: Text(text, style: TextStyle(color: color))),
        ],
      ),
    );
  }
}

/// Lays children out in equal columns: [columns] on wide screens, one on phones.
class FormGrid extends StatelessWidget {
  const FormGrid(this.children, {super.key, this.columns = 2, this.minWidth = 200});
  final List<Widget> children;
  final int columns;
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = (box.maxWidth / minWidth).floor().clamp(1, columns);
      final width = (box.maxWidth - 16 * (n - 1)) / n;
      return Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [for (final c in children) SizedBox(width: c is FullWidth ? box.maxWidth : width, child: c)],
      );
    },
  );
}

/// Takes a whole row of a [FormGrid].
class FullWidth extends StatelessWidget {
  const FullWidth(this.child, {super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

class AppField extends StatelessWidget {
  const AppField(
    this.label, {
    super.key,
    this.required = false,
    this.hint,
    this.helper,
    this.initial,
    this.controller,
    this.lines = 1,
    this.obscure = false,
    this.enabled = true,
    this.number = false,
    this.min,
    this.max,
    this.validator,
    this.onChanged,
  });
  final String label;
  final bool required, obscure, enabled, number;
  final String? hint, helper, initial;
  final TextEditingController? controller;
  final int lines;
  final double? min, max;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: initial,
    controller: controller,
    maxLines: lines,
    obscureText: obscure,
    enabled: enabled,
    keyboardType: number ? TextInputType.number : null,
    onChanged: onChanged,
    decoration: InputDecoration(
      labelText: required ? '$label *' : label,
      hintText: hint,
      helperText: helper,
      alignLabelWithHint: lines > 1,
    ),
    validator: (v) {
      final text = (v ?? '').trim();
      if (text.isEmpty) return required ? '$label is required' : null;
      if (number) {
        final n = double.tryParse(text);
        if (n == null) return 'Enter a number';
        if ((min != null && n < min!) || (max != null && n > max!)) return 'Must be from $min to $max';
      }
      return validator?.call(text);
    },
  );
}

class AppSelect extends StatelessWidget {
  const AppSelect(this.label, this.options, {super.key, this.required = false, this.value, this.onChanged});
  final String label;
  final List<String> options;
  final bool required;
  final String? value;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: required ? '$label *' : label),
    items: [
      for (final o in options) DropdownMenuItem(value: o, child: Text(o, overflow: TextOverflow.ellipsis)),
    ],
    onChanged: onChanged ?? (_) {},
    validator: (v) => required && v == null ? '$label is required' : null,
  );
}

class DateField extends StatefulWidget {
  const DateField(this.label, {super.key, this.required = false, this.future = false, this.value, this.onChanged});
  final String label;
  final bool required;

  /// True for schedules (today onward); false for birthdates (until today).
  final bool future;
  final DateTime? value;
  final ValueChanged<DateTime>? onChanged;
  @override
  State<DateField> createState() => _DateFieldState();
}

String formatDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class _DateFieldState extends State<DateField> {
  late final _text = TextEditingController(text: widget.value == null ? '' : formatDate(widget.value!));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final now = DateUtils.dateOnly(DateTime.now());
    final current = DateTime.tryParse(_text.text);
    final first = widget.future ? now : DateTime(1900);
    final last = widget.future ? DateTime(now.year + 1, now.month, now.day) : now;
    final d = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate: current != null && !current.isBefore(first) && !current.isAfter(last) ? current : now,
    );
    if (d == null || !mounted) return;
    _text.text = formatDate(d);
    widget.onChanged?.call(d);
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: _text,
    decoration: InputDecoration(
      labelText: widget.required ? '${widget.label} *' : widget.label,
      hintText: 'YYYY-MM-DD',
      suffixIcon: IconButton(tooltip: 'Pick a date', icon: const Icon(Icons.calendar_today), onPressed: _pick),
    ),
    onChanged: (v) {
      final d = _parse(v);
      if (d != null) widget.onChanged?.call(d);
    },
    validator: (v) {
      if ((v ?? '').trim().isEmpty) return widget.required ? '${widget.label} is required' : null;
      final d = _parse(v!);
      if (d == null) return 'Use YYYY-MM-DD';
      final today = DateUtils.dateOnly(DateTime.now());
      if (widget.future && d.isBefore(today)) return 'Cannot be in the past';
      if (!widget.future && d.isAfter(today)) return 'Cannot be in the future';
      return null;
    },
  );

  /// Rejects impossible dates such as 2024-02-31.
  static DateTime? _parse(String v) {
    final text = v.trim();
    final d = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text) ? DateTime.tryParse(text) : null;
    return d != null && formatDate(d) == text ? d : null;
  }
}

/// One choice from a few options.
class Choice extends StatefulWidget {
  const Choice(this.label, this.options, {super.key, this.value, this.onChanged});
  final String label;
  final List<String> options;
  final String? value;
  final ValueChanged<String?>? onChanged;
  @override
  State<Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<Choice> {
  late String? _value = widget.value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(widget.label),
      const Gap(4),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in widget.options)
            ChoiceChip(
              label: Text(o),
              selected: _value == o,
              onSelected: (on) {
                setState(() => _value = on ? o : null);
                widget.onChanged?.call(_value);
              },
            ),
        ],
      ),
    ],
  );
}

class YesNo extends StatelessWidget {
  const YesNo(this.label, {super.key, this.onChanged});
  final String label;
  final ValueChanged<String?>? onChanged;
  @override
  Widget build(BuildContext context) => Choice(label, const ['Yes', 'No'], onChanged: onChanged);
}

/// Any number of choices.
class MultiChoice extends StatefulWidget {
  const MultiChoice(this.label, this.options, {super.key});
  final String label;
  final List<String> options;
  @override
  State<MultiChoice> createState() => _MultiChoiceState();
}

class _MultiChoiceState extends State<MultiChoice> {
  final _on = <String>{};
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(widget.label),
      const Gap(4),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in widget.options)
            FilterChip(
              label: Text(o),
              selected: _on.contains(o),
              onSelected: (v) => setState(() => v ? _on.add(o) : _on.remove(o)),
            ),
        ],
      ),
    ],
  );
}

class CheckItem extends StatefulWidget {
  const CheckItem(this.label, {super.key, this.onChanged, this.initial = false});
  final String label;
  final bool initial;
  final ValueChanged<bool>? onChanged;
  @override
  State<CheckItem> createState() => _CheckItemState();
}

class _CheckItemState extends State<CheckItem> {
  late bool _on = widget.initial;
  @override
  Widget build(BuildContext context) => CheckboxListTile(
    value: _on,
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(widget.label),
    onChanged: (v) {
      setState(() => _on = v!);
      widget.onChanged?.call(_on);
    },
  );
}

/// Simple table; scrolls sideways on small screens.
class SimpleTable extends StatelessWidget {
  const SimpleTable(this.headers, this.rows, {super.key, this.actions, this.empty = 'No records.'});
  final List<String> headers;
  final List<List<String>> rows;
  final List<Widget> Function(List<String> row)? actions;
  final String empty;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(16), child: Text(empty));
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowColor: const WidgetStatePropertyAll(AppColors.background),
        columnSpacing: 24,
        horizontalMargin: 12,
        dataRowMaxHeight: 64,
        columns: [
          // Row buttons come second so they stay on screen when the table is wide.
          for (final (i, h) in headers.indexed) ...[
            DataColumn(label: Text(h)),
            if (i == 0 && actions != null) const DataColumn(label: Text('Action')),
          ],
        ],
        rows: [
          for (final r in rows)
            DataRow(
              cells: [
                for (final (i, c) in r.indexed) ...[
                  DataCell(
                    ConstrainedBox(constraints: const BoxConstraints(maxWidth: 260), child: Text(c)),
                  ),
                  if (i == 0 && actions != null) DataCell(Row(children: actions!(r))),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 130, child: Text(label)),
        Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.bold))),
      ],
    ),
  );
}

class StatBox extends StatelessWidget {
  const StatBox(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(label), Text(value, style: Theme.of(context).textTheme.headlineSmall)],
      ),
    ),
  );
}

class StatusTag extends StatelessWidget {
  const StatusTag(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: AppColors.light, borderRadius: BorderRadius.circular(12)),
    child: Text(text),
  );
}

/// Buttons that wrap on small screens.
class ButtonRow extends StatelessWidget {
  const ButtonRow(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 12,
    runSpacing: 12,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: children,
  );
}

// Validators ------------------------------------------------------------------

String? validEmail(String? v) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v ?? '') ? null : 'Enter a valid email';

String? validMobile(String? v) =>
    RegExp(r'^(09\d{9}|\+639\d{9})$').hasMatch((v ?? '').replaceAll(RegExp(r'[\s-]'), ''))
    ? null
    : 'Use 09XXXXXXXXX or +639XXXXXXXXX';

String? validContact(String? v) =>
    RegExp(r'^(09\d{9}|\+639\d{9}|0[2-8]\d{7,9})$').hasMatch((v ?? '').replaceAll(RegExp(r'[\s-]'), ''))
    ? null
    : 'Enter a valid mobile or landline number';

String? validUsername(String? v) => RegExp(r'^[A-Za-z][A-Za-z0-9._-]{2,29}$').hasMatch(v ?? '')
    ? null
    : 'Start with a letter; 3 to 30 letters, numbers, dot, dash or underscore';

String? validPassword(String? v) => (v ?? '').length >= 8 ? null : 'Use at least 8 characters';
