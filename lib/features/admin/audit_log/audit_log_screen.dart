import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_cells.dart';
import 'audit_words.dart';

/// Audit log (Fig. 17). Owner: Jane Arianne A. Gaela.
/// Who changed what, and when. Read-only: nothing here can be edited or deleted.
/// Table, field and code names are written out in words (`audit_words.dart`).
/// Values of clinical entries are never shown, only that the entry changed. After an erasure request
/// the old and new values of that patient are blanked and shown as "Redacted".
class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key, required this.source});

  final AdminSource source;

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  static const _limit = 200;

  List<DbRow>? _entries;
  AuditNames? _names;
  List<String> _tables = const [];
  String? _error;
  String? _table, _action;
  final _patient = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _patient.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final patientId = int.tryParse(_patient.text.trim());
      final rows = await widget.source.rows(
        'audit_logs',
        orderBy: const ['occurred_at'],
        descending: true,
        limit: _limit,
        equals: {'table_name': ?_table, 'action': ?_action, 'patient_id': ?patientId},
      );
      final names = _names ?? await _loadNames();
      if (!mounted) return;
      setState(() {
        _entries = rows;
        _names = names;
        if (_table == null && _action == null && patientId == null) {
          _tables = ({for (final r in rows) '${r['table_name']}'}.toList()
            ..sort((a, b) => tableWords(a).compareTo(tableWords(b))));
        }
        _error = null;
      });
    } on AdminException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The audit log could not be loaded. Check your internet connection.');
    }
  }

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

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return AdminPage(
      source: widget.source,
      title: 'Audit log',
      subtitle: 'Who changed what, and when. Read-only. The newest $_limit entries match your filters.',
      children: [
        SectionCard(
          title: 'Filters',
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 240,
                  child: AppDropdown<String?>(
                    label: 'Record',
                    value: _table,
                    items: [(null, 'All records'), for (final t in _tables) (t, tableWords(t))],
                    onChanged: (v) {
                      _table = v;
                      _load();
                    },
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: AppDropdown<String?>(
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
                    onChanged: (v) {
                      _action = v;
                      _load();
                    },
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: _patient,
                    keyboardType: TextInputType.number,
                    // The hint sits inside the field, so the field is as tall as the dropdowns beside it.
                    decoration: const InputDecoration(labelText: 'Patient ID', hintText: 'Number only'),
                    onSubmitted: (_) => _load(),
                  ),
                ),
                FilledButton(onPressed: _load, child: const Text('Apply')),
              ],
            ),
          ],
        ),
        if (_error != null)
          PageError(_error!, onRetry: _load)
        else if (entries == null)
          const PageLoading()
        else if (entries.isEmpty)
          const PageBanner('No entries match.', icon: Icons.info_outline)
        else
          SectionCard(
            title: '${entries.length} entries',
            children: [for (final e in entries) _Entry(widget.source, e, _names!, key: ValueKey(e['id']))],
          ),
      ],
    );
  }
}

class _Entry extends StatefulWidget {
  const _Entry(this.source, this.row, this.names, {super.key});

  final AdminSource source;
  final DbRow row;
  final AuditNames names;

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
    final who = widget.names.people['$actor'] ?? (actor == null ? 'System' : 'Account ${'$actor'.split('-').first}');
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
        '${_action(r['action'])} · ${tableWords(r['table_name'])}${recordWords(r['record_id'])}',
        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        '${at == null ? '' : '${Fmt.date(at)}, ${Fmt.time(at)}'} · $who${r['actor_role'] == null ? '' : ' (${'${r['actor_role']}'.replaceAll('_', ' ')})'}',
        style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      childrenPadding: const EdgeInsets.only(bottom: 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (r['patient_id'] != null) InfoRow('Patient ID', '${r['patient_id']}'),
        if (r['reason'] != null) InfoRow('Reason', '${r['reason']}'),
        if (r['is_clinical'] == true) ...[
          if (fields.isNotEmpty) InfoRow('Fields', fields.join(', ')),
          const InfoRow('Values', 'A clinical entry changed. Its values are not shown to the admin.'),
        ] else if (_loading)
          const PageLoading()
        else if (_error != null)
          Text(_error!, style: TextStyle(color: scheme.error))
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

String _action(Object? a) => switch (a) {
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
