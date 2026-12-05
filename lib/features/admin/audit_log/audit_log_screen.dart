import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/staff_role.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_cells.dart';
import '../widgets/record_editor.dart' show SavingLine;
import 'audit_words.dart';
import '../../../core/widgets/paragraph.dart';

/// Audit log (Fig. 17). Owner: Jane Arianne A. Gaela.
/// Who changed what, and when. Read-only: nothing here can be edited or deleted.
/// Table, field and code names are written out in words (`audit_words.dart`).
/// Values of clinical entries are never shown, only that the entry changed. After an erasure request
/// the old and new values of that patient are blanked and shown as "Redacted".
class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key, required this.source, this.patientNo});

  final AdminSource source;

  /// Starts filtered to this patient, when Patient records links here.
  final String? patientNo;

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  /// How many entries are read; Show older adds this many again.
  static const _page = 200;
  int _limit = _page;

  List<DbRow>? _entries;
  AuditNames? _names;
  String? _error;

  // What is picked in the filter boxes. Nothing changes until Apply, so every filter works the same way.
  String? _area, _action;
  int _dropdownReset = 0;
  final _patient = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();

  // What is applied, shown in the count line ("3 entries · P-000002 · Changed").
  String? _appliedArea, _appliedAction, _patientNo, _fromDate, _toDate;

  /// The record behind [_patientNo]. Staff only ever see the patient number (P-000123), so the filter takes
  /// that and looks up the internal id itself.
  Object? _patientId;

  /// Why Apply did not run: a patient number no record has, or a date that is not a date.
  String? _filterProblem;

  /// Patient numbers of the patients in the loaded entries, by internal id.
  Map<Object?, String> _patientNos = const {};

  @override
  void initState() {
    super.initState();
    final no = widget.patientNo?.trim();
    if (no != null && no.isNotEmpty) {
      _patient.text = no;
      _apply();
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _patient.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      // "To" includes the whole day, so the range ends at the next midnight. Dates are the admin's own days.
      final to = _toDate == null ? null : DateTime.parse(_toDate!).add(const Duration(days: 1));
      final rows = await widget.source.rows(
        'audit_logs',
        orderBy: const ['occurred_at'],
        descending: true,
        limit: _limit,
        equals: {'action': ?_appliedAction, 'patient_id': ?_patientId},
        oneOf: _appliedArea == null ? null : ('table_name', _tablesOf(_appliedArea!)),
        between: _fromDate == null && to == null
            ? null
            : (
                'occurred_at',
                _fromDate == null ? null : DateTime.parse(_fromDate!).toUtc().toIso8601String(),
                to?.toUtc().toIso8601String(),
              ),
      );
      final names = _names ?? await _loadNames();
      final ids = <Object>{for (final r in rows) ?r['patient_id']}.toList();
      final patients = ids.isEmpty ? <DbRow>[] : await widget.source.rows('patients', oneOf: ('id', ids));
      if (!mounted) return;
      setState(() {
        _entries = rows;
        _names = names;
        _patientNos = {for (final p in patients) p['id']: '${p['patient_no']}'};
        _error = null;
      });
    } on AdminException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The audit log could not be loaded. Check your internet connection.');
    }
  }

  /// The tables behind one choice of the Where filter.
  List<Object> _tablesOf(String area) => [...?auditAreas.where((a) => a.$1 == area).firstOrNull?.$2];

  /// True while older entries are being read.
  bool _more = false;

  Future<void> _showOlder() async {
    setState(() {
      _more = true;
      _limit += _page;
    });
    await _load();
    if (mounted) setState(() => _more = false);
  }

  /// "2026-12-01" stays; an empty box is no limit; anything else is a problem to show.
  (String?, bool) _readDate(TextEditingController c) {
    final t = c.text.trim();
    if (t.isEmpty) return (null, true);
    return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t) && DateTime.tryParse(t) != null ? (t, true) : (null, false);
  }

  /// Applies every filter at once: checks the dates, finds the patient behind the number, then reloads.
  /// A number that matches no record says so, instead of quietly showing every entry.
  Future<void> _apply() async {
    final (from, fromOk) = _readDate(_from);
    final (to, toOk) = _readDate(_to);
    if (!fromOk || !toOk) {
      setState(() => _filterProblem = 'Use dates like 2026-12-25, or pick them with the calendar.');
      return;
    }
    if (from != null && to != null && to.compareTo(from) < 0) {
      setState(() => _filterProblem = 'The To date cannot be before the From date.');
      return;
    }
    var no = _patient.text.trim().toUpperCase();
    Object? patientId;
    if (no.isNotEmpty) {
      try {
        // As typed first, then in the usual form, so "123" or "p123" finds P-000123.
        var found = await widget.source.rows('patients', equals: {'patient_no': no}, limit: 1);
        final usual = patientNoFrom(no);
        if (found.isEmpty && usual != no) {
          found = await widget.source.rows('patients', equals: {'patient_no': usual}, limit: 1);
        }
        if (!mounted) return;
        if (found.isEmpty) {
          setState(() => _filterProblem = 'No patient has the number $no. Check it on Patient records.');
          return;
        }
        patientId = found.first['id'];
        no = '${found.first['patient_no']}';
      } on AdminException catch (e) {
        if (mounted) setState(() => _error = e.message);
        return;
      }
    }
    setState(() {
      _filterProblem = null;
      _appliedArea = _area;
      _appliedAction = _action;
      _patientNo = no.isEmpty ? null : no;
      _patientId = patientId;
      _fromDate = from;
      _toDate = to;
      _entries = null;
      _limit = _page;
    });
    await _load();
  }

  void _clearFilters() {
    for (final c in [_patient, _from, _to]) {
      c.clear();
    }
    setState(() {
      _dropdownReset++; // the dropdowns read their value once, so a new key makes them show "Every page" again
      _area = _action = _appliedArea = _appliedAction = _patientNo = _fromDate = _toDate = null;
      _patientId = null;
      _filterProblem = null;
      _entries = null;
      _limit = _page;
    });
    _load();
  }

  bool get _filtered =>
      _appliedArea != null || _appliedAction != null || _patientNo != null || _fromDate != null || _toDate != null;

  String _day(String iso) => Fmt.date(DateTime.parse(iso));

  /// The applied filters in words: "P-000002 · Changed · from 1 Dec 2026".
  String get _filterWords => [
    ?_patientNo,
    ?_appliedArea,
    if (_appliedAction != null) _actionWords(_appliedAction),
    if (_fromDate != null) 'from ${_day(_fromDate!)}',
    if (_toDate != null) 'to ${_day(_toDate!)}',
  ].join(' · ');

  /// "3 entries · P-000002 · Changed"
  String _countTitle(int n) => ['$n ${n == 1 ? 'entry' : 'entries'}', if (_filtered) _filterWords].join(' · ');

  /// The names behind the ids in the log, read once.
  Future<AuditNames> _loadNames() async {
    final [staff, services, stations, barangays] = await Future.wait([
      for (final t in ['staff_profiles', 'services', 'stations', 'ref_barangay']) widget.source.rows(t),
    ]);
    return AuditNames(
      people: {for (final s in staff) '${s['user_id']}': '${s['full_name']}'},
      services: {for (final s in services) '${s['service_id']}': '${s['name']}'},
      stations: {for (final s in stations) '${s['station_id']}': '${s['name']}'},
      barangays: {for (final b in barangays) '${b['psgc10']}': '${b['rhu_label'] ?? b['barangay_name']}'},
    );
  }

  Future<void> _pickDate(TextEditingController c) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(c.text.trim()) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked == null) return;
    String two(int n) => n.toString().padLeft(2, '0');
    c.text = '${picked.year}-${two(picked.month)}-${two(picked.day)}';
  }

  Widget _dateBox(TextEditingController c, String label) => SizedBox(
    width: 190,
    child: TextField(
      controller: c,
      // The hint sits inside the field, so the field is as tall as the dropdowns beside it.
      decoration: InputDecoration(
        labelText: label,
        hintText: 'YYYY-MM-DD',
        suffixIcon: IconButton(
          tooltip: 'Pick a date: $label',
          icon: const Icon(Icons.calendar_today_outlined),
          onPressed: () => _pickDate(c),
        ),
      ),
      onSubmitted: (_) => _apply(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return AdminPage(
      source: widget.source,
      title: 'Audit log',
      subtitle:
          'Who changed what, and when. Read-only. Newest first. For one patient, open them on Patient records '
          'and use See who changed this record.',
      children: [
        SectionCard(
          title: 'Filters',
          // Three short rows: what, when, then the buttons. A row never breaks in the middle on a laptop,
          // so Apply does not end up alone under one date box.
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 280,
                  child: AppDropdown<String?>(
                    key: ValueKey('area-$_dropdownReset'),
                    label: 'Where',
                    value: _area,
                    items: [(null, 'Every page'), for (final (area, _) in auditAreas) (area, area)],
                    onChanged: (v) => _area = v,
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: AppDropdown<String?>(
                    key: ValueKey('action-$_dropdownReset'),
                    label: 'Action',
                    value: _action,
                    items: const [
                      (null, 'All actions'),
                      ('insert', 'Added'),
                      ('update', 'Changed'),
                      ('delete', 'Deleted'),
                      ('login', 'Log in'),
                      ('login_failed', 'Failed log in'),
                      ('access_denied', 'Access denied'),
                      ('export', 'Export'),
                      ('override', 'Override'),
                    ],
                    onChanged: (v) => _action = v,
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: _patient,
                    decoration: const InputDecoration(labelText: 'Patient no.', hintText: 'Like P-000123 or 123'),
                    onSubmitted: (_) => _apply(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 12, children: [_dateBox(_from, 'From'), _dateBox(_to, 'To')]),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(onPressed: _apply, child: const Text('Apply')),
                if (_filtered) TextButton(onPressed: _clearFilters, child: const Text('Clear filters')),
              ],
            ),
          ],
        ),
        // A filter that cannot be applied says why above the entries, which stay as they were.
        if (_filterProblem != null) PageBanner(_filterProblem!, icon: Icons.info_outline),
        if (_error != null)
          PageError(_error!, onRetry: _load)
        else if (entries == null)
          const PageLoading()
        else if (entries.isEmpty)
          PageBanner(_filtered ? 'No entries match: $_filterWords.' : 'No entries yet.', icon: Icons.info_outline)
        else
          SectionCard(
            title: _countTitle(entries.length),
            children: [
              for (final e in entries) _Entry(widget.source, e, _names!, _patientNos, key: ValueKey(e['id'])),
              // A full page means there may be more.
              if (entries.length >= _limit) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _more
                      ? const SavingLine(label: 'Loading…')
                      : OutlinedButton(onPressed: _showOlder, child: const Text('Show $_page older entries')),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

class _Entry extends StatefulWidget {
  const _Entry(this.source, this.row, this.names, this.patientNos, {super.key});

  final AdminSource source;
  final DbRow row;
  final AuditNames names;
  final Map<Object?, String> patientNos;

  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  DbRow? _values;
  bool _loading = false;
  String? _error;

  Future<void> _open(bool open) async {
    if (!open || _values != null || widget.row['is_clinical'] == true) return;
    setState(() => _loading = true);
    try {
      final v = await widget.source.rows('audit_log_values', equals: {'audit_log_id': widget.row['id']});
      if (mounted) {
        setState(() {
          _values = v.isEmpty ? {} : v.first;
          _loading = false;
        });
      }
    } on AdminException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.row;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final at = DateTime.tryParse('${r['occurred_at']}')?.toLocal();
    final actor = r['actor_user_id'];
    final role = '${r['actor_role'] ?? ''}';
    // Staff are named; a patient's own account and anything without a person are said in plain words.
    final who =
        widget.names.people['$actor'] ??
        (actor == null
            ? 'The system'
            : role == 'patient'
            ? 'The patient, from the patient site'
            : 'An account no longer on Staff accounts');
    final roleLabel = StaffRole.values.where((x) => x.dbValue == role).firstOrNull?.label;
    final fields = [
      for (final f in (r['changed_fields'] as List? ?? const []))
        if (f != 'updated_at') fieldWords('$f'),
    ];
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      onExpansionChanged: _open,
      leading: ExcludeSemantics(
        child: CircleAvatar(
          backgroundColor: scheme.secondaryContainer,
          foregroundColor: scheme.onSecondaryContainer,
          child: Icon(_icon(r['action']), size: 20),
        ),
      ),
      title: Text(
        '${_actionWords(r['action'])} · ${tableWords(r['table_name'])}${recordWords(r['record_id'], table: r['table_name'], names: widget.names)}'
        '${widget.patientNos[r['patient_id']] == null ? '' : ' · ${widget.patientNos[r['patient_id']]}'}',
        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      subtitle: Paragraph(
        '${at == null ? '' : '${Fmt.date(at)}, ${Fmt.time(at)}'} · $who${roleLabel == null ? '' : ' ($roleLabel)'}',
        style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      childrenPadding: const EdgeInsets.only(bottom: 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (r['patient_id'] != null) InfoRow('Patient', widget.patientNos[r['patient_id']] ?? 'Record not found'),
        if (r['reason'] != null) InfoRow('Reason', '${r['reason']}'),
        if (r['is_clinical'] == true) ...[
          if (fields.isNotEmpty) InfoRow('Fields', fields.join(', ')),
          const InfoRow('Values', 'A clinical entry changed. Its values are not shown to the admin.'),
        ] else if (_loading)
          const PageLoading()
        else if (_error != null)
          AppNotice(_error!)
        else if (_values != null)
          _ValuesView(_values!, fields, widget.names),
      ],
    );
  }
}

/// The values of one entry: a before and after table for a change, form cells for a record added or deleted.
class _ValuesView extends StatelessWidget {
  const _ValuesView(this.values, this.fields, this.names);

  final DbRow values;
  final List<String> fields;
  final AuditNames names;

  @override
  Widget build(BuildContext context) {
    final before = values['old_values'] as Map?, after = values['new_values'] as Map?;
    Widget body;
    if (before?['redacted'] == true || after?['redacted'] == true) {
      if (fields.isEmpty) return const InfoRow('Values', 'Redacted');
      return Column(children: [InfoRow('Fields', fields.join(', ')), const InfoRow('Values', 'Redacted')]);
    }
    if (before != null && after != null) {
      final rows = changeRows(DbRow.from(before), DbRow.from(after), names);
      if (rows.isEmpty) return const InfoRow('Values', 'Saved again with no change.');
      body = RecordTable(columns: const ['Field', 'Before', 'After'], rows: rows);
    } else if (before != null || after != null) {
      body = RecordCells(recordCells(DbRow.from(after ?? before!), names));
    } else {
      return const InfoRow('Values', 'No values were kept for this entry.');
    }
    return Padding(padding: const EdgeInsets.only(top: 8), child: body);
  }
}

IconData _icon(Object? a) => switch (a) {
  'insert' => Icons.add,
  'update' => Icons.edit_outlined,
  'delete' => Icons.delete_outline,
  'login' => Icons.login,
  'login_failed' || 'access_denied' => Icons.block,
  'export' => Icons.download_outlined,
  _ => Icons.history,
};

String _actionWords(Object? a) => switch (a) {
  'insert' => 'Added',
  'update' => 'Changed',
  'delete' => 'Deleted',
  'login' => 'Log in',
  'login_failed' => 'Failed log in',
  'access_denied' => 'Access denied',
  'export' => 'Export',
  'override' => 'Override',
  _ => '$a',
};

/// The patient number as stored (P-000123) from what an admin may type: "p-123", "P123", "000123" or "123".
/// Anything else is returned as typed, upper-cased, so the "no patient has the number" message shows it.
String patientNoFrom(String typed) {
  final t = typed.trim().toUpperCase().replaceAll(' ', '');
  final digits = RegExp(r'^(?:P-?)?(\d{1,6})$').firstMatch(t)?.group(1);
  return digits == null ? t : 'P-${digits.padLeft(6, '0')}';
}
