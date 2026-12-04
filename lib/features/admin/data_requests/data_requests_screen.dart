import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_editor.dart';
import 'copy_of_record.dart';
import 'copy_of_record_form.dart';

/// Data privacy requests (Fig. 17, RA 10173). Owner: Jane Arianne A. Gaela.
///
/// A patient or guardian may ask to withdraw consent, have their data erased, correct it or get a copy.
/// The admin first verifies identity; only then can the request be completed. Completing it runs the
/// database function `complete_privacy_request`, which does the work:
///   withdraw consent: the account is deactivated and no new data is collected; past counts stay.
///   erase data: personal details are removed; anonymous counts by barangay and service stay.
/// What may be deleted still has to be confirmed with the RHU data protection officer.
class DataRequestsScreen extends StatefulWidget {
  const DataRequestsScreen({super.key, required this.source});

  final AdminSource source;

  @override
  State<DataRequestsScreen> createState() => _DataRequestsScreenState();
}

class _DataRequestsScreenState extends State<DataRequestsScreen> {
  List<DbRow>? _requests;
  Map<Object?, String> _names = {};
  String? _error;
  bool _showClosed = false;

  static const _types = {
    'withdraw_consent': 'Withdraw consent',
    'erase_data': 'Delete my data',
    'correct_data': 'Correct my data',
    'copy_of_data': 'Copy of my data',
  };
  static const _statuses = {
    'received': 'Received: verify identity',
    'identity_verified': 'Identity verified',
    'completed': 'Completed',
    'rejected': 'Declined',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await widget.source.rows('data_privacy_requests', orderBy: const ['requested_at'], descending: true);
      final ids = <Object>{for (final r in rows) r['patient_id'] as Object}.toList();
      final patients = ids.isEmpty ? <DbRow>[] : await widget.source.rows('patients', oneOf: ('id', ids));
      if (!mounted) return;
      setState(() {
        _requests = rows;
        _names = {
          for (final p in patients)
            p['id']: p['anonymized_at'] != null
                ? 'Erased record ${p['patient_no']}'
                : [p['first_name'], p['last_name']].where((x) => x != null).join(' '),
        };
        _error = null;
      });
    } on AdminException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The requests could not be loaded. Check your internet connection.');
    }
  }

  void _say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _verify(DbRow r) async {
    final ok = await confirmAction(
      context,
      'Verify identity',
      'Check an ID of ${r['requested_by_name']} (the patient, or the parent or guardian) before going on. Nothing is changed until identity is verified.',
      yes: 'Identity verified',
    );
    if (!ok) return;
    await _save(
      () => widget.source.update(
        'data_privacy_requests',
        {'id': r['id']},
        {
          'status': 'identity_verified',
          'identity_verified_by': widget.source.userId,
          'identity_verified_at': DateTime.now().toUtc().toIso8601String(),
        },
      ),
      'Identity verified.',
    );
  }

  String _effect(Object? type) => switch (type) {
    'withdraw_consent' =>
      'The patient account will be deactivated and no new data will be collected. Past counts stay.',
    'erase_data' => 'The patient\'s personal details will be removed and blanked in the audit log. Anonymous counts by barangay and service stay. This cannot be undone.',
    'correct_data' => 'Open Patient records to correct the details, then complete this request.',
    _ => 'Use View copy to read or copy their record, give it to the patient or guardian in person, then complete this request.',
  };

  Future<void> _complete(DbRow r) async {
    final note = await showRecordForm(
      context,
      title: '${_types[r['request_type']]}: complete',
      saveLabel: 'Complete request',
      fields: [FieldSpec('note', 'Note (optional)', kind: FieldKind.multiline, helper: _effect(r['request_type']))],
      onSave: (v) => widget.source.rpc('complete_privacy_request', {'p_request_id': r['id'], 'p_notes': v['note']}),
    );
    if (note == null || !mounted) return;
    _say('Request completed.');
    await _load();
  }

  /// Gathers what an admin may read about the patient and shows it as a form that can be copied as text (RA 10173 access).
  Future<void> _viewCopy(DbRow r) async {
    final id = r['patient_id'] as Object;
    try {
      // A person registered twice and linked: the copy covers every record of that person.
      final asked = await widget.source.rows('patients', equals: {'id': id}, limit: 1);
      if (asked.isEmpty) {
        _say('This record could not be found.');
        return;
      }
      final kept = (asked.first['merged_into_patient_id'] ?? id) as Object;
      final linked = await widget.source.rows('patients', equals: {'merged_into_patient_id': kept});
      final ids = <Object>{kept, id, for (final p in linked) p['id'] as Object}.toList();
      final results = await Future.wait([
        widget.source.rows('patients', equals: {'id': kept}, limit: 1),
        widget.source.rows('appointments', oneOf: ('patient_id', ids), orderBy: const ['appointment_date']),
        widget.source.rows('visits', oneOf: ('patient_id', ids), orderBy: const ['visit_date']),
        widget.source.rows('patient_consents', oneOf: ('patient_id', ids), orderBy: const ['consented_at']),
        widget.source.rows('services'),
        widget.source.rows('ref_barangay'),
      ]);
      if (results[0].isEmpty) {
        _say('This record could not be found.');
        return;
      }
      final copy = buildCopyOfRecord(
        patient: results[0].first,
        appointments: results[1],
        visits: results[2],
        consents: results[3],
        serviceNames: {
          for (final s in results[4]) '${s['service_id']}': '${s['service_name'] ?? s['name'] ?? s['service_id']}',
        },
        barangayNames: {for (final b in results[5]) '${b['psgc10']}': '${b['rhu_label'] ?? b['barangay_name']}'},
        preparedAt: DateTime.now(),
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Copy of the record'),
          insetPadding: const EdgeInsets.all(16),
          content: SizedBox(width: 860, child: SingleChildScrollView(child: CopyOfRecordForm(copy))),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: copy.asText));
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('Copied. Paste it into a document to print.')));
                }
              },
              child: const Text('Copy to clipboard'),
            ),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          ],
        ),
      );
    } on AdminException catch (e) {
      if (mounted) _say(e.message);
    } catch (_) {
      if (mounted) _say('The record could not be read. Check your internet connection.');
    }
  }

  Future<void> _decline(DbRow r) async {
    final v = await showRecordForm(
      context,
      title: 'Decline this request',
      saveLabel: 'Decline',
      fields: const [
        FieldSpec(
          'note',
          'Reason',
          required: true,
          kind: FieldKind.multiline,
          helper: 'The patient or guardian is told in person.',
        ),
      ],
    );
    if (v == null) return;
    await _save(
      () => widget.source.update('data_privacy_requests', {'id': r['id']}, {'status': 'rejected', 'notes': v['note']}),
      'Request declined.',
    );
  }

  Future<void> _save(Future<void> Function() action, String done) async {
    try {
      await action();
      if (!mounted) return;
      _say(done);
      await _load();
    } on AdminException catch (e) {
      if (mounted) _say(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _requests;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final open = all?.where((r) => r['status'] == 'received' || r['status'] == 'identity_verified').toList();
    final closed = all?.where((r) => !open!.contains(r)).toList();
    return AdminPage(
      source: widget.source,
      title: 'Data privacy requests',
      subtitle: 'Requests under the Data Privacy Act (RA 10173). Verify identity first.',
      children: [
        if (_error != null)
          PageError(_error!, onRetry: _load)
        else if (all == null)
          const PageLoading()
        else ...[
          if (open!.isEmpty) const PageBanner('No requests are waiting.', icon: Icons.check_circle_outline),
          for (final r in open) _card(r, text, scheme),
          if (closed!.isNotEmpty)
            TextButton.icon(
              onPressed: () => setState(() => _showClosed = !_showClosed),
              icon: Icon(_showClosed ? Icons.expand_less : Icons.expand_more),
              label: Text(_showClosed ? 'Hide closed requests' : 'Show ${closed.length} closed requests'),
            ),
          if (_showClosed)
            for (final r in closed) _card(r, text, scheme),
        ],
      ],
    );
  }

  Widget _card(DbRow r, TextTheme text, ColorScheme scheme) {
    final status = '${r['status']}';
    final at = DateTime.tryParse('${r['requested_at']}')?.toLocal();
    return SectionCard(
      title: '${_types[r['request_type']] ?? r['request_type']}',
      children: [
        InfoRow('Patient', _names[r['patient_id']] ?? 'Record ${r['patient_id']}'),
        InfoRow(
          'Asked by',
          '${r['requested_by_name']}${r['requested_by_relationship'] == null ? '' : ' (${r['requested_by_relationship']})'}',
        ),
        InfoRow('Received', at == null ? '' : '${Fmt.date(at)}, ${Fmt.time(at)}'),
        InfoRow('Status', _statuses[status] ?? status),
        if (r['notes'] != null) InfoRow('Note', '${r['notes']}'),
        if (status == 'received' || status == 'identity_verified') ...[
          const SizedBox(height: 8),
          Text(_effect(r['request_type']), style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (status == 'received')
                FilledButton(onPressed: () => _verify(r), child: const Text('Verify identity'))
              else ...[
                if (r['request_type'] == 'copy_of_data')
                  OutlinedButton(onPressed: () => _viewCopy(r), child: const Text('View copy')),
                FilledButton(onPressed: () => _complete(r), child: const Text('Complete request')),
              ],
              OutlinedButton(onPressed: () => _decline(r), child: const Text('Decline with a note')),
            ],
          ),
        ],
      ],
    );
  }
}
