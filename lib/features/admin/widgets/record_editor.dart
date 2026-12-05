import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import 'escape_closes.dart';
import '../../../core/widgets/paragraph.dart';

/// The kinds of input an admin form can ask for.
enum FieldKind { text, multiline, integer, decimal, flag, choice, time, date, heading, phone }

/// A phone number as typed, without the spaces and dashes people put in it: "0917 123-4567" -> "09171234567".
String phoneDigits(String typed) => typed.replaceAll(RegExp(r'[\s-]'), '');

/// One input of an admin form, tied to one database column. The same description
/// draws the form, checks it and turns the answers into the values saved.
class FieldSpec {
  const FieldSpec(
    this.key,
    this.label, {
    this.kind = FieldKind.text,
    this.required = false,
    this.choices = const [],
    this.helper,
    this.pattern,
    this.patternMessage,
    this.min,
    this.max,
    this.initial,
    this.lockedWhenEditing = false,
    this.numericChoice = false,
    this.emptyChoice,
    this.lockedNote,
    this.shownWhen,
  });

  /// A small heading that groups the fields after it in a long form, like "Booking". Not saved.
  const FieldSpec.heading(this.label)
    : key = '',
      kind = FieldKind.heading,
      required = false,
      choices = const [],
      helper = null,
      pattern = null,
      patternMessage = null,
      min = null,
      max = null,
      initial = null,
      lockedWhenEditing = false,
      numericChoice = false,
      emptyChoice = null,
      lockedNote = null,
      shownWhen = null;

  /// Column name.
  final String key;
  final String label;
  final FieldKind kind;
  final bool required;

  /// For [FieldKind.choice]: (database value, words on screen).
  final List<(String, String)> choices;
  final String? helper;
  final RegExp? pattern;
  final String? patternMessage;
  final num? min, max;

  /// Starting value when adding a new record.
  final Object? initial;

  /// Codes and other keys cannot change once the record exists.
  final bool lockedWhenEditing;

  /// For [FieldKind.choice] whose database column is a number (a weekday, an id).
  final bool numericChoice;

  /// For an optional [FieldKind.choice]: the words for "nothing picked", like "Whole RHU". It is the first
  /// choice, so a value picked by mistake can be taken back. "None" when not given.
  final String? emptyChoice;

  /// For a field locked when editing: why, and what to do instead, like "Delete the step and add a new one".
  final String? lockedNote;

  /// Shown only while another field of the form has this value, like the hours of a Special hours closure.
  /// A hidden field is saved as empty.
  final (String field, Object value)? shownWhen;
}

/// "08:00:00" -> "08:00", so a database time fits a time input.
String shortTime(Object? value) => value == null ? '' : value.toString().split(':').take(2).join(':');

/// A typed time as the database keeps it ("13:30"), or null when it is not a time. Takes the 12-hour way the
/// tables show times ("1:30 PM", "1:30pm", "1 PM", "12:00 AM") and the 24-hour way ("13:30", "8:00").
String? clockValue(String typed) {
  final t = typed.trim().toUpperCase().replaceAll('.', '');
  final m = RegExp(r'^(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?$').firstMatch(t);
  if (m == null) return null;
  var h = int.parse(m[1]!);
  final min = int.parse(m[2] ?? '0');
  final half = m[3];
  // "8" alone is unclear; a 24-hour time needs its minutes.
  if (half == null && m[2] == null) return null;
  if (min > 59) return null;
  if (half != null) {
    if (h < 1 || h > 12) return null;
    h = h % 12 + (half == 'PM' ? 12 : 0);
  } else if (h > 23) {
    return null;
  }
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(h)}:${two(min)}';
}

/// "08:30" or "08:30:00" -> 510 minutes after midnight, to compare times. Null when empty.
int? minutesOf(Object? time) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch('${time ?? ''}');
  return m == null ? null : int.parse(m[1]!) * 60 + int.parse(m[2]!);
}

/// A check across fields, run on Save once every field passed its own check, e.g. "Ends at must be after
/// Starts at". It gets the whole row (the form's values plus locked fields) and the section's other rows,
/// and returns the field to mark and why, or null when the values fit together.
typedef CrossCheck = (String field, String message)? Function(DbRow values, List<DbRow> others);

/// Run on Save after every check passed, for a save that is allowed but has a side effect the admin should
/// see first, like bookings marked Please reschedule. Returns what will happen, or null when nothing will.
/// The admin then chooses Save anyway or Go back; Go back keeps the form as typed. The question's title is
/// [RecordSection.warningTitle].
typedef SaveWarning = Future<String?> Function(DbRow values);

/// The next code in a numbered series: "SV04" after SV01 to SV03, "M43" after M42. [width] pads the number.
String Function(DbRow, List<DbRow>) nextCode(String column, String prefix, {int width = 2}) => (values, rows) {
  var top = 0;
  for (final r in rows) {
    final m = RegExp('^${RegExp.escape(prefix)}(\\d+)\$').firstMatch('${r[column]}');
    if (m != null && int.parse(m[1]!) > top) top = int.parse(m[1]!);
  }
  return '$prefix${'${top + 1}'.padLeft(width, '0')}';
};

/// A code made from a name: "Person with disability" -> "person_with_disability", or capitals with [upper].
/// A number is added when the code is already used.
String Function(DbRow, List<DbRow>) codeFromName(String column, String nameKey, {bool upper = false}) =>
    (values, rows) {
      var base = '${values[nameKey] ?? ''}'.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
      base = base.replaceAll(RegExp(r'^_+|_+$'), '');
      if (base.isEmpty) base = 'item';
      if (upper) base = base.toUpperCase();
      final used = {for (final r in rows) '${r[column]}'};
      var code = base;
      for (var n = 2; used.contains(code); n++) {
        code = '${base}_$n';
      }
      return code;
    };

/// Helper for a code that is made when left empty.
String codeHelper(String example) => 'Leave empty and one is made, like $example. It cannot change later.';

/// The maximum age, when given, is not below the minimum age (services and priority groups).
(String, String)? ageRangeCheck(DbRow v, List<DbRow> others) {
  final min = v['min_age_years'] as num?, max = v['max_age_years'] as num?;
  return min != null && max != null && max < min
      ? ('max_age_years', 'Maximum age cannot be below the minimum age')
      : null;
}

/// Opens the form for one record. Returns the values to save, or null when cancelled.
/// [initial] is null when adding. [preview] says what Save will do with the values as typed, like "Makes 14
/// slots: 8:00 AM, 8:30 AM …"; it is shown above the buttons and follows the typing.
Future<DbRow?> showRecordForm(
  BuildContext context, {
  required String title,
  required List<FieldSpec> fields,
  DbRow? initial,
  bool editing = false,
  String saveLabel = 'Save',
  Future<void> Function(DbRow values)? onSave,
  CrossCheck? check,
  List<DbRow> others = const [],
  SaveWarning? warning,
  String warningTitle = rescheduleTitle,
  String? Function(DbRow values)? preview,
}) => showDialog<DbRow>(
  context: context,
  // A click beside the form must not throw away what was typed: only Cancel or Esc closes it.
  barrierDismissible: false,
  builder: (_) => _RecordDialog(
    title: title,
    fields: fields,
    initial: initial,
    editing: editing,
    saveLabel: saveLabel,
    onSave: onSave,
    check: check,
    others: others,
    warning: warning,
    warningTitle: warningTitle,
    preview: preview,
  ),
);

/// The title of the question a [SaveWarning] asks, when the save would mark bookings Please reschedule.
const rescheduleTitle = 'Bookings will need a new time';

class _RecordDialog extends StatefulWidget {
  const _RecordDialog({
    required this.title,
    required this.fields,
    required this.initial,
    required this.editing,
    required this.saveLabel,
    required this.onSave,
    required this.check,
    required this.others,
    required this.warning,
    required this.warningTitle,
    required this.preview,
  });
  final String title, saveLabel, warningTitle;
  final List<FieldSpec> fields;
  final DbRow? initial;

  /// True when changing an existing record: its codes are then locked.
  final bool editing;
  final Future<void> Function(DbRow values)? onSave;
  final CrossCheck? check;
  final List<DbRow> others;
  final SaveWarning? warning;
  final String? Function(DbRow values)? preview;

  @override
  State<_RecordDialog> createState() => _RecordDialogState();
}

class _RecordDialogState extends State<_RecordDialog> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _text = {};
  late final Map<String, Object?> _picked = {};
  String? _error;
  bool _saving = false;

  /// True once anything was typed or picked, so Esc asks before throwing it away.
  bool _changed = false;

  /// The message of a failed [CrossCheck], shown under the field it names.
  Map<String, String> _crossErrors = const {};

  bool get _editing => widget.editing;

  @override
  void initState() {
    super.initState();
    for (final f in widget.fields.where((f) => f.kind != FieldKind.heading)) {
      final start = widget.initial != null && widget.initial!.containsKey(f.key) ? widget.initial![f.key] : f.initial;
      switch (f.kind) {
        case FieldKind.flag:
          _picked[f.key] = start == true;
        case FieldKind.choice:
          _picked[f.key] = start?.toString();
        case FieldKind.time:
          // Shown the way the tables show it ("1:30 PM"); typing "13:30" works too.
          final time = clockValue(shortTime(start));
          _text[f.key] = TextEditingController(text: time == null ? shortTime(start) : Fmt.clock(time));
        default:
          _text[f.key] = TextEditingController(text: start?.toString() ?? '');
      }
    }
    for (final c in _text.values) {
      c.addListener(() {
        _changed = true;
        // The preview follows the typing.
        if (widget.preview != null && mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  String? _check(FieldSpec f, String? raw) {
    final typed = (raw ?? '').trim();
    final v = f.kind == FieldKind.phone ? phoneDigits(typed) : typed;
    // The error names the field, so a screen reader that reads only the error still says which one.
    if (v.isEmpty) return f.required ? '${f.label} is required' : null;
    if (f.pattern != null && !f.pattern!.hasMatch(v)) return f.patternMessage ?? 'Check this value';
    switch (f.kind) {
      case FieldKind.integer:
      case FieldKind.decimal:
        final n = f.kind == FieldKind.integer ? int.tryParse(v) : double.tryParse(v);
        if (n == null) return f.kind == FieldKind.integer ? 'Whole number only' : 'Numbers only';
        if (f.min != null && n < f.min!) return 'At least ${f.min}';
        if (f.max != null && n > f.max!) return 'At most ${f.max}';
      case FieldKind.time:
        if (clockValue(v) == null) return 'Type a time like 8:00 AM, 1:30 PM or 13:30';
      case FieldKind.date:
        if (DateTime.tryParse(v) == null) return 'Use YYYY-MM-DD, like 2026-12-25';
      default:
    }
    return null;
  }

  DbRow _values() {
    final out = <String, dynamic>{};
    for (final f in widget.fields) {
      if (f.kind == FieldKind.heading || (_editing && f.lockedWhenEditing)) continue;
      if (!_shown(f)) {
        out[f.key] = null;
        continue;
      }
      switch (f.kind) {
        case FieldKind.flag:
          out[f.key] = _picked[f.key] == true;
        case FieldKind.choice:
          final v = _picked[f.key] as String?;
          out[f.key] = v != null && f.numericChoice ? int.parse(v) : v;
        default:
          final v = _text[f.key]!.text.trim();
          out[f.key] = v.isEmpty
              ? null
              : switch (f.kind) {
                  FieldKind.integer => int.parse(v),
                  FieldKind.decimal => double.parse(v),
                  FieldKind.time => clockValue(v),
                  FieldKind.phone => phoneDigits(v),
                  _ => v,
                };
      }
    }
    return out;
  }

  Future<void> _save() async {
    _crossErrors = const {};
    if (!_form.currentState!.validate()) return;
    final values = _values();
    final whole = {...?widget.initial, ...values};
    final clash = widget.check?.call(whole, widget.others);
    if (clash != null) {
      final (field, message) = clash;
      final shown = widget.fields.any((f) => f.key == field && f.kind != FieldKind.flag);
      setState(() {
        if (shown) {
          _crossErrors = {field: message};
        } else {
          _error = message;
        }
      });
      _form.currentState!.validate();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final warning = await widget.warning?.call(whole);
      if (!mounted) return;
      if (warning != null) {
        final go = await confirmAction(
          context,
          widget.warningTitle,
          warning,
          yes: 'Save anyway',
          no: 'Go back',
        );
        if (!mounted) return;
        if (!go) {
          setState(() => _saving = false);
          return;
        }
      }
      if (widget.onSave != null) await widget.onSave!(values);
      if (mounted) Navigator.pop(context, values);
    } on AdminException catch (e) {
      _failed(e.message);
    } catch (_) {
      _failed(notSavedOffline);
    }
  }

  /// The form stays open with what was typed, and says why it was not saved.
  void _failed(String message) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return EscapeCloses(
      hasChanges: () => _changed,
      busy: () => _saving,
      child: AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final f in widget.fields)
                    if (_shown(f)) ...[_field(f), const SizedBox(height: 14)],
                  if (_previewText() case final words?) ...[
                    Semantics(liveRegion: true, child: Paragraph(words, style: Theme.of(context).textTheme.bodyLarge)),
                    const SizedBox(height: 14),
                  ],
                  // As on the patient site: a failed save stays in view, in a box a screen reader reads out.
                  if (_error != null) AppNotice(_error!),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : widget.saveLabel)),
        ],
      ),
    );
  }

  /// What Save will do, once every typed value is valid; null otherwise.
  String? _previewText() {
    if (widget.preview == null) return null;
    final typedOk = widget.fields.every(
      (f) => !_text.containsKey(f.key) || !_shown(f) || _check(f, _text[f.key]!.text) == null,
    );
    return typedOk ? widget.preview!({...?widget.initial, ..._values()}) : null;
  }

  /// A dropdown with more choices than this can be searched by typing.
  static const _searchFrom = 12;

  /// False while the field [FieldSpec.shownWhen] names has another value.
  bool _shown(FieldSpec f) {
    final when = f.shownWhen;
    if (when == null) return true;
    final (key, value) = when;
    final now = _picked.containsKey(key) ? _picked[key] : _text[key]?.text;
    return now == value;
  }

  /// The line under a field. A locked field says why it cannot change, instead of its "how to fill in" help.
  String? _helperOf(FieldSpec f, bool locked) =>
      locked ? (f.lockedNote ?? 'It cannot be changed once saved.') : f.helper;

  Widget _field(FieldSpec f) {
    final locked = _editing && f.lockedWhenEditing;
    switch (f.kind) {
      case FieldKind.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Semantics(header: true, child: Text(f.label, style: Theme.of(context).textTheme.titleSmall)),
        );
      case FieldKind.flag:
        return CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _picked[f.key] == true,
          onChanged: (v) => setState(() {
            _picked[f.key] = v ?? false;
            _changed = true;
          }),
          title: Text(f.label),
          subtitle: f.helper == null ? null : Text(f.helper!),
        );
      case FieldKind.choice:
        // An optional choice starts with "nothing picked" (''), so a pick can be taken back.
        final optional = !f.required;
        // The helper wraps in full under the field, as on the patient site. A locked choice is greyed out
        // and does not open, like a locked text field, so it never looks changed when it was not.
        return AppDropdown<String>(
          label: f.required ? '${f.label} *' : f.label,
          value: (_picked[f.key] as String?) ?? (optional ? '' : null),
          items: [if (optional) ('', f.emptyChoice ?? 'None'), ...f.choices],
          helper: _helperOf(f, locked),
          enabled: !locked,
          // A long list, like every slot of every service, can be narrowed by typing part of a name.
          searchable: f.choices.length > _searchFrom,
          onChanged: (v) => setState(() {
            _picked[f.key] = v == null || v.isEmpty ? null : v;
            _changed = true;
          }),
          validator: (v) => f.required && v == null ? '${f.label}: choose one' : _crossErrors[f.key],
        );
      default:
        return TextFormField(
          controller: _text[f.key],
          enabled: !locked,
          minLines: f.kind == FieldKind.multiline ? 2 : 1,
          maxLines: f.kind == FieldKind.multiline ? 4 : 1,
          keyboardType: switch (f.kind) {
            FieldKind.integer => TextInputType.number,
            FieldKind.decimal => const TextInputType.numberWithOptions(decimal: true),
            FieldKind.phone => TextInputType.phone,
            _ => TextInputType.text,
          },
          decoration: InputDecoration(
            labelText: f.required ? '${f.label} *' : f.label,
            // A typed 24-hour time or a date is read back the way the tables show it ("13:30" -> "1:30 PM").
            helperText: [
              ?_readout(f),
              ?(_helperOf(f, locked) ??
                  switch (f.kind) {
                    FieldKind.time => 'Pick a time, or type it like 8:00 AM or 13:30',
                    FieldKind.date => 'Pick a date, or type it as YYYY-MM-DD',
                    _ => null,
                  }),
            ].join('. ').nullIfEmpty,
            // Typing stays possible; the picker is for those who would rather click.
            suffixIcon: locked
                ? null
                : switch (f.kind) {
                    FieldKind.time => IconButton(
                      tooltip: 'Pick a time: ${f.label}',
                      icon: const Icon(Icons.schedule),
                      onPressed: () => _pickTime(f),
                    ),
                    FieldKind.date => IconButton(
                      tooltip: 'Pick a date: ${f.label}',
                      icon: const Icon(Icons.calendar_today_outlined),
                      onPressed: () => _pickDate(f),
                    ),
                    _ => null,
                  },
          ),
          validator: (v) => _check(f, v) ?? _crossErrors[f.key],
          // Redraw so the readout under a time or date follows the typing.
          onChanged: f.kind == FieldKind.time || f.kind == FieldKind.date ? (_) => setState(() {}) : null,
          // Enter in a one-line field saves; in a multi-line field it starts a new line.
          onFieldSubmitted: f.kind == FieldKind.multiline ? null : (_) => _saving ? null : _save(),
        );
    }
  }

  /// "1:30 PM" for a valid typed time, "25 Dec 2026" for a valid typed date, otherwise null.
  String? _readout(FieldSpec f) {
    final v = _text[f.key]?.text.trim() ?? '';
    if (v.isEmpty || _check(f, v) != null) return null;
    return switch (f.kind) {
      // Only when it reads differently: "1:30 PM" under "1:30 PM" would say nothing.
      FieldKind.time => switch (Fmt.clock(clockValue(v)!)) {
        final shown when shown.replaceAll(' ', '') != v.toUpperCase().replaceAll(' ', '') => shown,
        _ => null,
      },
      FieldKind.date => Fmt.date(DateTime.parse(v)),
      _ => null,
    };
  }

  Future<void> _pickTime(FieldSpec f) async {
    final now = minutesOf(clockValue(_text[f.key]!.text));
    final picked = await showTimePicker(
      context: context,
      initialTime: now == null ? const TimeOfDay(hour: 8, minute: 0) : TimeOfDay(hour: now ~/ 60, minute: now % 60),
    );
    if (picked == null) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() => _text[f.key]!.text = Fmt.clock('${two(picked.hour)}:${two(picked.minute)}'));
  }

  Future<void> _pickDate(FieldSpec f) async {
    final now = DateTime.tryParse(_text[f.key]!.text.trim()) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked == null) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() => _text[f.key]!.text = '${picked.year}-${two(picked.month)}-${two(picked.day)}');
  }
}

/// "Saving…" with a small spinner, shown where buttons are switched off while a page-level action runs.
class SavingLine extends StatelessWidget {
  const SavingLine({super.key, this.label = 'Saving…'});

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    // Read out when it appears, so a screen-reader user knows the click was taken and is being saved.
    liveRegion: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const ExcludeSemantics(child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))),
        const SizedBox(width: 10),
        Paragraph(label, style: Theme.of(context).textTheme.bodyLarge),
      ],
    ),
  );
}

/// The words for a save that failed without a message of its own, like a lost connection.
const notSavedOffline = 'Not saved. Check your internet connection and try again.';

/// A short yes/no confirmation. True when the admin agrees.
/// [danger] colors the yes button as a warning, for actions that cannot be undone.
Future<bool> confirmAction(
  BuildContext context,
  String title,
  String message, {
  String yes = 'Yes',
  String no = 'Cancel',
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) {
        final scheme = Theme.of(c).colorScheme;
        return AlertDialog(
          title: Text(title),
          // As narrow as the forms, so a long message reads as a short paragraph, not one wide line.
          content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: Text(message)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(no)),
            FilledButton(
              style: danger
                  ? FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError)
                  : null,
              onPressed: () => Navigator.pop(c, true),
              child: Text(yes),
            ),
          ],
        );
      },
    ) ??
    false;

/// One column of a [RecordSection].
class RecordColumn {
  const RecordColumn(this.label, this.cell, {this.sortBy});
  final String label;
  final String Function(DbRow row) cell;

  /// What the column sorts by when it is not the words shown, like the date behind "25 Dec 2026" or the
  /// weekday number behind "Monday". Without it the cell is sorted as a number, or else A to Z.
  final Object? Function(DbRow row)? sortBy;

  /// Orders two rows by this column. Empty values go last.
  int compare(DbRow a, DbRow b) {
    Object? key(DbRow r) {
      if (sortBy != null) return sortBy!(r);
      final text = cell(r).trim();
      return num.tryParse(text) ?? (text.isEmpty ? null : text.toLowerCase());
    }

    final x = key(a), y = key(b);
    if (x == null || y == null) return x == y ? 0 : (x == null ? 1 : -1);
    if (x is num && y is num) return x.compareTo(y);
    if (x is num || y is num) return x is num ? -1 : 1;
    return '$x'.compareTo('$y');
  }
}

/// A "More" button that opens a short menu of row actions, styled like the Edit next to it.
class RowMenu extends StatelessWidget {
  const RowMenu({super.key, required this.tooltip, required this.items});

  /// Names the row for screen readers, like "More for General Consultation, Monday 8:00 AM".
  final String tooltip;

  /// (icon, words, action) for each menu entry.
  final List<(IconData, String, VoidCallback)> items;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final (icon, words, action) in items)
        MenuItemButton(leadingIcon: Icon(icon), onPressed: action, child: Text(words)),
    ],
    builder: (context, menu, _) => Tooltip(
      message: tooltip,
      child: TextButton.icon(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const Icon(Icons.expand_more, size: 20),
        label: const Text('More'),
      ),
    ),
  );
}

/// A titled table of one configuration table with Add, Edit and (optionally) Delete.
/// It loads its own rows, reloads after every change and shows plain-language errors.
class RecordSection extends StatefulWidget {
  const RecordSection({
    super.key,
    required this.source,
    required this.title,
    required this.table,
    required this.columns,
    required this.fields,
    required this.keyColumns,
    this.orderBy = const [],
    this.note,
    this.addLabel = 'Add',
    this.emptyText = 'Nothing here yet.',
    this.canDelete = false,
    this.canAdd = true,
    this.rowFilter,
    this.initialForAdd,
    this.onChanged,
    this.extraActions,
    this.itemName,
    this.tracksRhuConfirmation = false,
    this.check,
    this.fixedForAdd = const {},
    this.warnBeforeSave,
    this.warningTitle = rescheduleTitle,
    this.deleteNote,
    this.autoKey,
    this.sortable = true,
    this.emptyAction,
    this.lead,
    this.notice,
    this.foldsAs,
  });

  final AdminSource source;
  final String title;
  final String table;
  final List<RecordColumn> columns;

  /// The words that name one row in "Edit …" and "Delete …?", like "Vital Signs" or
  /// "step 2 (Assessment) of General Consultation". Without it the first column is used.
  final String Function(DbRow row)? itemName;

  /// True when the rows have a `status` of to_confirm / confirmed. One line above the table then says how
  /// many still need RHU Luisiana's confirmation, instead of the same words in every row.
  final bool tracksRhuConfirmation;

  /// Evaluated each time the form opens, so lists loaded elsewhere are current.
  final List<FieldSpec> Function() fields;

  /// Columns that identify one row (the primary key).
  final List<String> keyColumns;
  final List<String> orderBy;
  final String? note;
  final String addLabel;
  final String emptyText;
  final bool canDelete;

  /// False when records are made elsewhere and this table only edits them.
  final bool canAdd;
  final bool Function(DbRow row)? rowFilter;
  final DbRow Function()? initialForAdd;

  /// Called after a save or delete, e.g. so a neighbour section reloads.
  final VoidCallback? onChanged;

  /// Extra buttons per row.
  final List<Widget> Function(DbRow row, Future<void> Function() reload)? extraActions;

  /// Checks across fields on Save; it also sees this section's other rows, e.g. to catch a step number
  /// that is already used.
  final CrossCheck? check;

  /// Values every new row gets that the form does not ask for, like the service of a one-service route.
  final DbRow fixedForAdd;

  /// Says what a save will do besides saving, like marking bookings Please reschedule. See [SaveWarning].
  final SaveWarning? warnBeforeSave;

  /// The title of the question [warnBeforeSave] asks, like "Patients will skip this station".
  final String warningTitle;

  /// Said in "Delete …?" after "It is removed from …", like what happens to the bookings it marked.
  final String? deleteNote;

  /// Makes the code of a new row when the admin leaves it empty, like SV04 after SV03. Gets the form's values
  /// and the rows there are. The code field is then optional, so nobody has to invent a database key.
  final String Function(DbRow values, List<DbRow> rows)? autoKey;

  /// False when the order of the rows means something, like the steps of a route: the headers then do not sort.
  final bool sortable;

  /// Shown under [emptyText] when there are no rows yet, like "Copy the steps of another service".
  final Widget? emptyAction;

  /// Shown first in the card, above the note, like the choice of which service's route to show.
  final Widget? lead;

  /// Why an action of the page on this table failed, like a Move up. It shows in this card, next to the
  /// buttons that were clicked, rather than at the top of the page out of view.
  final String? notice;

  /// For a long list that is rarely needed, like every slot of every schedule: the word for its rows ("slots").
  /// A list longer than ten then starts folded, as one line with Show, so the page stays short.
  final String? foldsAs;

  @override
  State<RecordSection> createState() => RecordSectionState();
}

class RecordSectionState extends State<RecordSection> {
  List<DbRow>? _rows;
  String? _error;

  /// Why a delete did not happen. It stays above the table until the next action, as on the patient site.
  String? _actionError;

  /// For the scrollbar under a table wider than the card, so it is clear there are more columns.
  final _sideways = ScrollController();

  /// The words typed in the filter box of a long list.
  final _filter = TextEditingController();

  /// A list longer than this gets a filter box, like the 24 barangays.
  static const _filterFrom = 10;

  /// The column the admin sorted by (an index into [RecordSection.columns]), or null for the page's own order.
  int? _sortColumn;
  bool _ascending = true;

  /// The name of the row being deleted. Every button of the table waits until it is done.
  String? _deleting;

  /// True while a long list with [RecordSection.foldsAs] is folded away.
  late bool _folded = widget.foldsAs != null;

  /// The rows in the order the admin picked by clicking a column header.
  List<DbRow> _sorted(List<DbRow> rows) {
    final i = _sortColumn;
    if (i == null) return rows;
    final column = widget.columns[i];
    return [...rows]..sort((a, b) => _ascending ? column.compare(a, b) : column.compare(b, a));
  }

  @override
  void dispose() {
    _sideways.dispose();
    _filter.dispose();
    super.dispose();
  }

  /// The table itself. Actions come first, so Edit is never scrolled out of sight on a narrow screen or with
  /// large text; each button names its row for screen readers. The last column takes the spare width.
  Widget _table(List<DbRow> rows, ColorScheme scheme) => DataTable(
    // Tighter than the default so the Actions column fits in the card on a laptop.
    columnSpacing: 28,
    horizontalMargin: 16,
    // A click on a column header sorts by it; a second click turns the order around.
    sortColumnIndex: _sortColumn == null ? null : _sortColumn! + 1,
    sortAscending: _ascending,
    columns: [
      const DataColumn(label: Text('Actions')),
      for (final (i, c) in widget.columns.indexed)
        DataColumn(
          label: Text(c.label),
          tooltip: widget.sortable ? 'Sort by ${c.label}' : null,
          columnWidth: i == widget.columns.length - 1 ? const IntrinsicColumnWidth(flex: 1) : null,
          onSort: widget.sortable
              ? (_, ascending) => setState(() {
                  _ascending = _sortColumn == i ? !_ascending : true;
                  _sortColumn = i;
                })
              : null,
        ),
    ],
    rows: [
      for (final r in rows)
        DataRow(
          cells: [
            DataCell(
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // The tooltip names the row, so a screen reader says "Edit Vital Signs", not "Edit" on every line.
                  Tooltip(
                    message: 'Edit ${_name(r)}',
                    child: TextButton.icon(
                      onPressed: _deleting == null ? () => _edit(r) : null,
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      label: const Text('Edit'),
                    ),
                  ),
                  if (widget.canDelete)
                    Tooltip(
                      message: 'Delete ${_name(r)}',
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: scheme.error),
                        onPressed: _deleting == null ? () => _delete(r) : null,
                        icon: const Icon(Icons.delete_outline, size: 20),
                        label: const Text('Delete'),
                      ),
                    ),
                  ...?widget.extraActions?.call(r, reload),
                ],
              ),
            ),
            for (final c in widget.columns) DataCell(Text(c.cell(r))),
          ],
        ),
    ],
  );

  /// The rows with the filter words in any column.
  List<DbRow> _matching(List<DbRow> rows) {
    final words = _filter.text.trim().toLowerCase();
    if (words.isEmpty) return rows;
    return [
      for (final r in rows)
        if (widget.columns.any((c) => c.cell(r).toLowerCase().contains(words))) r,
    ];
  }

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final rows = await widget.source.rows(widget.table, orderBy: widget.orderBy);
      if (!mounted) return;
      setState(() {
        _rows = widget.rowFilter == null ? rows : rows.where(widget.rowFilter!).toList();
        _error = null;
      });
    } on AdminException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'This list could not be loaded. Check your internet connection.');
    }
  }

  DbRow _key(DbRow r) => {for (final k in widget.keyColumns) k: r[k]};

  String _name(DbRow r) => widget.itemName?.call(r) ?? widget.columns.first.cell(r);

  /// The code for a new row whose code field was left empty, when [RecordSection.autoKey] makes one.
  DbRow _madeKey(DbRow values) {
    final key = widget.keyColumns.first;
    final typed = '${values[key] ?? ''}'.trim();
    if (widget.autoKey == null || typed.isNotEmpty) return const {};
    return {key: widget.autoKey!(values, _rows ?? const [])};
  }

  Future<void> _edit(DbRow? row) async {
    setState(() => _actionError = null);
    final saved = await showRecordForm(
      context,
      title: row == null ? widget.addLabel : 'Edit ${_name(row)}',
      fields: widget.fields(),
      initial: row ?? {...?widget.initialForAdd?.call(), ...widget.fixedForAdd},
      editing: row != null,
      check: widget.check,
      warning: widget.warnBeforeSave,
      warningTitle: widget.warningTitle,
      others: [...?_rows?.where((r) => !identical(r, row))],
      onSave: (values) => row == null
          ? widget.source.insert(widget.table, {...widget.fixedForAdd, ...values, ..._madeKey(values)})
          : widget.source.update(widget.table, _key(row), values),
    );
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(row == null ? 'Added.' : 'Changes saved.')));
    await reload();
    widget.onChanged?.call();
  }

  Future<void> _delete(DbRow row) async {
    final name = _name(row);
    final sure = await confirmAction(
      context,
      'Delete $name?',
      ['It is removed from ${widget.title}. This cannot be undone.', ?widget.deleteNote].join(' '),
      yes: 'Delete',
      danger: true,
    );
    if (!sure || !mounted) return;
    setState(() {
      _actionError = null;
      _deleting = name;
    });
    try {
      await widget.source.delete(widget.table, _key(row));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Deleted $name.')));
      await reload();
      widget.onChanged?.call();
    } on AdminException catch (e) {
      if (mounted) setState(() => _actionError = 'Not deleted. ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _actionError = 'Not deleted. Check your internet connection and try again.');
    }
    if (mounted) setState(() => _deleting = null);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final rows = _rows;
    return SectionCard(
      title: widget.title,
      action: widget.canAdd
          // A page has several of these sections, so Add is a quieter button, not a filled one in every card.
          ? OutlinedButton.icon(onPressed: () => _edit(null), icon: const Icon(Icons.add), label: Text(widget.addLabel))
          : null,
      children: [
        if (widget.lead != null) ...[widget.lead!, const SizedBox(height: 12)],
        if (widget.note != null) ...[
          Paragraph(widget.note!, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 8),
        ],
        if (_actionError != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: AppNotice(_actionError!)),
        if (widget.notice != null)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: AppNotice(widget.notice!)),
        if (_error != null)
          PageError(_error!, onRetry: reload)
        else if (rows == null)
          const PageLoading()
        else if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Paragraph(widget.emptyText, style: text.bodyLarge),
                if (widget.emptyAction != null) ...[const SizedBox(height: 8), widget.emptyAction!],
              ],
            ),
          )
        else if (_folded && rows.length > _filterFrom)
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Paragraph('${rows.length} ${widget.foldsAs}, folded to keep this page short.', style: text.bodyLarge),
              TextButton.icon(
                onPressed: () => setState(() => _folded = false),
                icon: const Icon(Icons.expand_more),
                label: Text('Show the ${rows.length} ${widget.foldsAs}'),
              ),
            ],
          )
        else ...[
          if (widget.foldsAs != null && rows.length > _filterFrom)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => setState(() => _folded = true),
                icon: const Icon(Icons.expand_less),
                label: Text('Fold the ${widget.foldsAs}'),
              ),
            ),
          if (_deleting != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SavingLine(label: 'Deleting $_deleting…'),
            ),
          if (widget.tracksRhuConfirmation)
            RhuConfirmationLine(
              rows: rows,
              name: _name,
              confirmAll: (open) async {
                try {
                  for (final r in open) {
                    await widget.source.update(widget.table, _key(r), {'status': 'confirmed'});
                  }
                } finally {
                  await reload();
                  widget.onChanged?.call();
                }
              },
            ),
          if (rows.length > _filterFrom) ...[
            SizedBox(
              width: 320,
              child: TextField(
                controller: _filter,
                decoration: InputDecoration(
                  labelText: 'Filter this list',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _filter.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear the filter',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(_filter.clear),
                        ),
                  helperText: _filter.text.trim().isEmpty ? null : '${_matching(rows).length} of ${rows.length} shown',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (_matching(rows).isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Paragraph('Nothing in this list matches "${_filter.text.trim()}".', style: text.bodyLarge),
            )
          else
            // At least as wide as the card, so a short table does not stop part-way across it.
            LayoutBuilder(
              builder: (context, box) => Scrollbar(
                controller: _sideways,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _sideways,
                  scrollDirection: Axis.horizontal,
                  // Room for the scrollbar under the last row.
                  padding: const EdgeInsets.only(bottom: 14),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: box.maxWidth),
                    child: _table(_sorted(_matching(rows)), scheme),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// One line on RHU confirmation: how many values still wait for RHU Luisiana's word, which ones, and
/// Mark all confirmed for when the RHU has confirmed them, instead of opening Edit on each.
class RhuConfirmationLine extends StatefulWidget {
  const RhuConfirmationLine({super.key, required this.rows, required this.name, required this.confirmAll});

  final List<DbRow> rows;
  final String Function(DbRow row) name;

  /// Sets every row in the list to confirmed, then shows the new state.
  final Future<void> Function(List<DbRow> open) confirmAll;

  @override
  State<RhuConfirmationLine> createState() => _RhuConfirmationLineState();
}

class _RhuConfirmationLineState extends State<RhuConfirmationLine> {
  bool _saving = false;

  /// Why Mark all confirmed did not finish; it stays in view, as on the patient site.
  String? _error;

  Future<void> _confirmAll(List<DbRow> open) async {
    final names = open.map(widget.name).join(', ');
    final sure = await confirmAction(
      context,
      open.length == 1 ? 'Mark 1 value as confirmed?' : 'Mark all ${open.length} as confirmed?',
      'Only when RHU Luisiana has confirmed each of these: $names. Each one can still be changed later with Edit.',
      yes: 'Mark confirmed',
    );
    if (!sure || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      await widget.confirmAll(open);
    } on AdminException catch (e) {
      error = 'Not all were marked. ${e.message}';
    } catch (_) {
      error = 'Not all were marked. Check your internet connection and try again.';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
    });
    if (error == null) {
      final done = open.length == 1 ? 'Marked as confirmed.' : 'All ${open.length} marked as confirmed.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final rows = widget.rows;
    final open = rows.where((r) => r['status'] != 'confirmed').toList();
    final message = open.isEmpty
        ? 'All ${rows.length} confirmed by RHU Luisiana.'
        : open.length == rows.length
        ? 'None confirmed by RHU Luisiana yet.'
        : '${open.length} of ${rows.length} still to confirm with RHU Luisiana: ${open.map(widget.name).join(', ')}.';
    final line = Wrap(
      spacing: 12,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Icon(
                open.isEmpty ? Icons.verified_outlined : Icons.pending_outlined,
                size: 20,
                color: scheme.secondary,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(child: Paragraph(message, style: text.bodyMedium)),
          ],
        ),
        if (open.isNotEmpty)
          _saving
              ? const SavingLine()
              : TextButton(
                  onPressed: () => _confirmAll(open),
                  child: Text(open.length == 1 ? 'Mark confirmed' : 'Mark all confirmed'),
                ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line,
          if (_error != null) ...[const SizedBox(height: 8), AppNotice(_error!)],
        ],
      ),
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

/// "Yes" / "No" for a flag column. A blank cell would leave the admin guessing.
String yesNo(Object? v) => v == true ? 'Yes' : 'No';

/// "To confirm" or "Confirmed" for the RHU confirmation status.
String confirmationLabel(Object? v) => v == 'confirmed' ? 'Confirmed' : 'To confirm';

const confirmationChoices = [('to_confirm', 'To confirm'), ('confirmed', 'Confirmed')];
