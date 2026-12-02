import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';

/// Audit log (Fig. 17). Owner: Jane Arianne A. Gaela.
/// Who changed what, and when. Read-only: nothing here can be edited or deleted.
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
  Map<Object?, String> _staff = {};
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
      final staff = await widget.source.rows('staff_profiles');
      if (!mounted) return;
      setState(() {
        _entries = rows;
        _staff = {for (final s in staff) s['user_id']: '${s['full_name']}'};
        if (_table == null && _action == null && patientId == null) {
          _tables = ({for (final r in rows) '${r['table_name']}'}.toList()..sort());
        }
        _error = null;
      });
    } on AdminException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The audit log could not be loaded. Check your internet connection.');
    }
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
                    label: 'Table',
                    value: _table,
                    items: [(null, 'All tables'), for (final t in _tables) (t, t)],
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
                    decoration: const InputDecoration(labelText: 'Patient ID', helperText: 'Number only'),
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
            children: [for (final e in entries) _Entry(widget.source, e, _staff)],
          ),
      ],
    );
  }
}

class _Entry extends StatefulWidget {
  const _Entry(this.source, this.row, this.staff);

  final AdminSource source;
  final DbRow row;
  final Map<Object?, String> staff;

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
    final who = widget.staff[r['actor_user_id']] ?? (r['actor_user_id'] == null ? 'System' : 'Former account');
    final fields = (r['changed_fields'] as List?)?.join(', ') ?? '';
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      onExpansionChanged: _open,
      title: Text(
        '${_action(r['action'])} · ${r['table_name']}${r['record_id'] == null ? '' : ' #${r['record_id']}'}',
        style: text.titleSmall,
      ),
      subtitle: Text(
        '${at == null ? '' : '${Fmt.date(at)}, ${Fmt.time(at)}'} · $who${r['actor_role'] == null ? '' : ' (${r['actor_role']})'}',
        style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      childrenPadding: const EdgeInsets.only(bottom: 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (fields.isNotEmpty) InfoRow('Fields', fields),
        if (r['patient_id'] != null) InfoRow('Patient ID', '${r['patient_id']}'),
        if (r['reason'] != null) InfoRow('Reason', '${r['reason']}'),
        if (r['is_clinical'] == true)
          const InfoRow('Values', 'A clinical entry changed. Its values are not shown to the admin.')
        else if (_loading)
          const PageLoading()
        else if (_error != null)
          Text(_error!, style: TextStyle(color: scheme.error))
        else if (_values != null) ...[
          InfoRow('Before', _show(_values!['old_values'])),
          InfoRow('After', _show(_values!['new_values'])),
        ],
      ],
    );
  }
}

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

String _show(Object? v) {
  if (v == null) return '—';
  if (v is Map && v['redacted'] == true) return 'Redacted';
  return jsonEncode(v);
}
