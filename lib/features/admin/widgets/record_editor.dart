import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import 'escape_closes.dart';

/// The kinds of input an admin form can ask for.
enum FieldKind { text, multiline, integer, decimal, flag, choice, time, date }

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
  });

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
}

/// "08:00:00" -> "08:00", so a database time fits a time input.
String shortTime(Object? value) => value == null ? '' : value.toString().split(':').take(2).join(':');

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
/// The admin then chooses Save anyway or Go back; Go back keeps the form as typed.
typedef SaveWarning = Future<String?> Function(DbRow values);

/// The maximum age, when given, is not below the minimum age (services and priority groups).
(String, String)? ageRangeCheck(DbRow v, List<DbRow> others) {
  final min = v['min_age_years'] as num?, max = v['max_age_years'] as num?;
  return min != null && max != null && max < min
      ? ('max_age_years', 'Maximum age cannot be below the minimum age')
      : null;
}

/// Opens the form for one record. Returns the values to save, or null when cancelled.
/// [initial] is null when adding.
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
  ),
);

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
  });
  final String title, saveLabel;
  final List<FieldSpec> fields;
  final DbRow? initial;

  /// True when changing an existing record: its codes are then locked.
  final bool editing;
  final Future<void> Function(DbRow values)? onSave;
  final CrossCheck? check;
  final List<DbRow> others;
  final SaveWarning? warning;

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
    for (final f in widget.fields) {
      final start = widget.initial != null && widget.initial!.containsKey(f.key) ? widget.initial![f.key] : f.initial;
      switch (f.kind) {
        case FieldKind.flag:
          _picked[f.key] = start == true;
        case FieldKind.choice:
          _picked[f.key] = start?.toString();
        case FieldKind.time:
          _text[f.key] = TextEditingController(text: shortTime(start));
        default:
          _text[f.key] = TextEditingController(text: start?.toString() ?? '');
      }
    }
    for (final c in _text.values) {
      c.addListener(() => _changed = true);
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
    final v = (raw ?? '').trim();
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
        final m = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$').firstMatch(v);
        if (m == null) return 'Use 24-hour time like 08:00 or 13:30';
      case FieldKind.date:
        if (DateTime.tryParse(v) == null) return 'Use YYYY-MM-DD, like 2026-12-25';
      default:
    }
    return null;
  }

  DbRow _values() {
    final out = <String, dynamic>{};
    for (final f in widget.fields) {
      if (_editing && f.lockedWhenEditing) continue;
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
                  FieldKind.time => v.length == 4 ? '0$v' : v,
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
          'Bookings will need a new time',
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
    final scheme = Theme.of(context).colorScheme;
    return EscapeCloses(
      hasChanges: () => _changed,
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
                  for (final f in widget.fields) ...[_field(f), const SizedBox(height: 14)],
                  if (_error != null)
                    Text(
                      _error!,
                      style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600),
                    ),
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

  Widget _field(FieldSpec f) {
    final locked = _editing && f.lockedWhenEditing;
    switch (f.kind) {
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
        final dropdown = AppDropdown<String>(
          label: f.required ? '${f.label} *' : f.label,
          value: _picked[f.key] as String?,
          items: f.choices,
          onChanged: (v) {
            _picked[f.key] = v;
            _changed = true;
          },
          validator: (v) => f.required && v == null ? '${f.label}: choose one' : _crossErrors[f.key],
        );
        // The dropdown has no helper line of its own.
        if (f.helper == null) return dropdown;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            dropdown,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                f.helper!,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          ],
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
            _ => TextInputType.text,
          },
          decoration: InputDecoration(
            labelText: f.required ? '${f.label} *' : f.label,
            // A typed time or date is read back the way the tables show it ("13:30" -> "1:30 PM").
            helperText: [
              ?_readout(f),
              ?(f.helper ??
                  switch (f.kind) {
                    FieldKind.time => 'Pick a time, or type it as HH:MM (24-hour)',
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
      FieldKind.time => Fmt.clock(v),
      FieldKind.date => Fmt.date(DateTime.parse(v)),
      _ => null,
    };
  }

  Future<void> _pickTime(FieldSpec f) async {
    final now = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(_text[f.key]!.text.trim());
    final picked = await showTimePicker(
      context: context,
      initialTime: now == null
          ? const TimeOfDay(hour: 8, minute: 0)
          : TimeOfDay(hour: int.parse(now[1]!) % 24, minute: int.parse(now[2]!) % 60),
    );
    if (picked == null) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() => _text[f.key]!.text = '${two(picked.hour)}:${two(picked.minute)}');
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
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
      const SizedBox(width: 10),
      Text(label, style: Theme.of(context).textTheme.bodyLarge),
    ],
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
  const RecordColumn(this.label, this.cell);
  final String label;
  final String Function(DbRow row) cell;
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
    this.deleteNote,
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

  /// Said in "Delete …?" after "It is removed from …", like what happens to the bookings it marked.
  final String? deleteNote;

  @override
  State<RecordSection> createState() => RecordSectionState();
}

class RecordSectionState extends State<RecordSection> {
  List<DbRow>? _rows;
  String? _error;

  /// For the scrollbar under a table wider than the card, so it is clear there are more columns.
  final _sideways = ScrollController();

  /// The words typed in the filter box of a long list.
  final _filter = TextEditingController();

  /// A list longer than this gets a filter box, like the 24 barangays.
  static const _filterFrom = 10;

  @override
  void dispose() {
    _sideways.dispose();
    _filter.dispose();
    super.dispose();
  }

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

  Future<void> _edit(DbRow? row) async {
    final saved = await showRecordForm(
      context,
      title: row == null ? widget.addLabel : 'Edit ${_name(row)}',
      fields: widget.fields(),
      initial: row ?? {...?widget.initialForAdd?.call(), ...widget.fixedForAdd},
      editing: row != null,
      check: widget.check,
      warning: widget.warnBeforeSave,
      others: [...?_rows?.where((r) => !identical(r, row))],
      onSave: (values) => row == null
          ? widget.source.insert(widget.table, {...widget.fixedForAdd, ...values})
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
    if (!sure) return;
    try {
      await widget.source.delete(widget.table, _key(row));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Deleted $name.')));
      await reload();
      widget.onChanged?.call();
    } on AdminException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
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
        if (widget.note != null) ...[
          Text(widget.note!, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 8),
        ],
        if (_error != null)
          PageError(_error!, onRetry: reload)
        else if (rows == null)
          const PageLoading()
        else if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(widget.emptyText, style: text.bodyLarge),
          )
        else ...[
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
              child: Text('Nothing in this list matches "${_filter.text.trim()}".', style: text.bodyLarge),
            )
          else
            Scrollbar(
              controller: _sideways,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _sideways,
                scrollDirection: Axis.horizontal,
                // Room for the scrollbar under the last row.
                padding: const EdgeInsets.only(bottom: 14),
                child: DataTable(
                  // Tighter than the default so the Actions column fits in the card on a laptop.
                  columnSpacing: 28,
                  horizontalMargin: 16,
                  // Actions come first, so Edit is never scrolled out of sight on a narrow screen.
                  columns: [
                    const DataColumn(label: Text('Actions')),
                    for (final c in widget.columns) DataColumn(label: Text(c.label)),
                  ],
                  rows: [
                    for (final r in _matching(rows))
                      DataRow(
                        cells: [
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // The tooltip names the row, so a screen reader says "Edit Vital Signs",
                                // not "Edit" on every line.
                                Tooltip(
                                  message: 'Edit ${_name(r)}',
                                  child: TextButton.icon(
                                    onPressed: () => _edit(r),
                                    icon: const Icon(Icons.edit_outlined, size: 20),
                                    label: const Text('Edit'),
                                  ),
                                ),
                                if (widget.canDelete)
                                  Tooltip(
                                    message: 'Delete ${_name(r)}',
                                    child: TextButton.icon(
                                      style: TextButton.styleFrom(foregroundColor: scheme.error),
                                      onPressed: () => _delete(r),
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

  Future<void> _confirmAll(List<DbRow> open) async {
    final names = open.map(widget.name).join(', ');
    final sure = await confirmAction(
      context,
      open.length == 1 ? 'Mark 1 value as confirmed?' : 'Mark all ${open.length} as confirmed?',
      'Only when RHU Luisiana has confirmed each of these: $names. Each one can still be changed later with Edit.',
      yes: 'Mark confirmed',
    );
    if (!sure || !mounted) return;
    setState(() => _saving = true);
    String message;
    try {
      await widget.confirmAll(open);
      message = open.length == 1 ? 'Marked as confirmed.' : 'All ${open.length} marked as confirmed.';
    } on AdminException catch (e) {
      message = e.message;
    } catch (_) {
      message = notSavedOffline;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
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
              Flexible(child: Text(message, style: text.bodyMedium)),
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
