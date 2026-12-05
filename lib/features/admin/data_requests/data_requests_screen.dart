import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/shells/waiting_counts.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../patients/patient_records_screen.dart';
import '../widgets/admin_page.dart';
import '../widgets/escape_closes.dart';
import '../widgets/record_editor.dart';
import 'copy_of_record.dart';
import 'copy_of_record_form.dart';
import '../../../core/widgets/paragraph.dart';

/// Data privacy requests (Fig. 17, RA 10173). Owner: Jane Arianne A. Gaela.
///
/// A patient or guardian may ask to withdraw consent, have their data deleted, correct it or get a copy.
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
  Map<Object?, String> _numbers = {};
  String? _error;
  bool _showClosed = false;

  /// The request a save or a read is running for; every button waits until it is done.
  Object? _busy;

  /// What the line beside the buttons says while [_busy]: "Saving…" or "Reading the record…".
  String _busyLabel = 'Saving…';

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
      // Oldest first, so the request that has waited longest is at the top. Closed ones show newest first.
      final rows = await widget.source.rows('data_privacy_requests', orderBy: const ['requested_at']);
      final ids = <Object>{for (final r in rows) r['patient_id'] as Object}.toList();
      final patients = ids.isEmpty ? <DbRow>[] : await widget.source.rows('patients', oneOf: ('id', ids));
      if (!mounted) return;
      setState(() {
        _requests = rows;
        _names = {
          for (final p in patients)
            p['id']: p['anonymized_at'] != null
                ? 'Deleted record ${p['patient_no']}'
                : [p['first_name'], p['last_name']].where((x) => x != null).join(' '),
        };
        _numbers = {for (final p in patients) p['id']: '${p['patient_no']}'};
        _error = null;
      });
      // The count beside Data privacy requests in the menu follows this list.
      WaitingCountsScope.refresh(context);
    } on AdminException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The requests could not be loaded. Check your internet connection.');
    }
  }

  void _say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  /// " · waiting 4 days" after the date an open request came in, so the one waiting longest stands out.
  static String _waited(DateTime at) {
    final days = DateTime.now().difference(at).inDays;
    return switch (days) {
      0 => ' · came in today',
      1 => ' · waiting 1 day',
      _ => ' · waiting $days days',
    };
  }

  /// Why the last action did not work. It stays until the next action, as on the patient site.
  String? _actionError;

  void _failed(String m) => setState(() => _actionError = m);

  /// The request [_actionError] is about. The notice shows in that request's card, by the buttons that were
  /// clicked, not at the top of the page out of view.
  Object? _errorAt;

  /// The kinds of ID an admin may check. Only the kind is kept, never the ID number.
  static const _idKinds = [
    ('PhilHealth ID', 'PhilHealth ID'),
    ('National ID (PhilSys)', 'National ID (PhilSys)'),
    ('Senior citizen ID', 'Senior citizen ID'),
    ('PWD ID', 'PWD ID'),
    ('Other government ID', 'Other government ID'),
    ('Barangay certificate', 'Barangay certificate'),
    ('Birth certificate of the child', 'Birth certificate of the child (parent or guardian)'),
  ];

  Future<void> _verify(DbRow r) async {
    final v = await showRecordForm(
      context,
      title: 'Verify identity of ${r['requested_by_name']}',
      saveLabel: 'Identity verified',
      fields: [
        FieldSpec(
          'id_kind',
          'ID that was checked',
          kind: FieldKind.choice,
          required: true,
          choices: _idKinds,
          helper: 'Check the ID of the patient, or of the parent or guardian, in person. Only the kind of ID is saved, not its number. Nothing else changes until identity is verified.',
        ),
      ],
      onSave: (v) => widget.source.update(
        'data_privacy_requests',
        {'id': r['id']},
        {
          'status': 'identity_verified',
          'identity_verified_by': widget.source.userId,
          'identity_verified_at': DateTime.now().toUtc().toIso8601String(),
          'notes': 'Identity checked: ${v['id_kind']}.',
        },
      ),
    );
    if (v != null) await _saved('Identity verified.');
  }

  /// After a form saved the change itself: say so and show the new state.
  Future<void> _saved(String done) async {
    if (!mounted) return;
    _say(done);
    await _load();
  }

  /// Completing or declining a request replaces its note, so the identity check is kept in front of the new note.
  String? _withEarlierNote(DbRow r, Object? note) {
    final parts = [r['notes'], note].where((x) => x != null && '$x'.trim().isNotEmpty).map((x) => '$x'.trim());
    return parts.isEmpty ? null : parts.join(' ');
  }

  String _effect(Object? type) => switch (type) {
    'withdraw_consent' =>
      'The patient account will be deactivated and no new data will be collected. Past counts stay.',
    'erase_data' => 'The patient\'s personal details will be removed and blanked in the audit log. Anonymous counts by barangay and service stay. This cannot be undone.',
    'correct_data' => 'Open the patient record to correct the details, then come back and complete this request.',
    _ => 'Use View copy to read or copy their record, give it to the patient or guardian in person, then complete this request.',
  };

  Future<void> _complete(DbRow r) async {
    if (r['request_type'] == 'erase_data') return _erase(r);
    final note = await showRecordForm(
      context,
      title: 'Complete: ${_types[r['request_type']]}',
      saveLabel: 'Complete request',
      fields: [FieldSpec('note', 'Note (optional)', kind: FieldKind.multiline, helper: _effect(r['request_type']))],
      onSave: (v) => widget.source.rpc('complete_privacy_request', {
        'p_request_id': r['id'],
        'p_notes': _withEarlierNote(r, v['note']),
      }),
    );
    if (note != null) await _saved('Request completed.');
  }

  /// Erasing cannot be undone, so it has its own dialog: it names the patient, says what goes and what stays,
  /// and stays locked until the admin types the patient number.
  Future<void> _erase(DbRow r) async {
    final name = _names[r['patient_id']] ?? 'this patient';
    final number = _numbers[r['patient_id']] ?? '';
    // Without the number there is nothing to type, and the dialog must never open unlocked.
    if (number.isEmpty) {
      _say('The patient record could not be read, so nothing was deleted. Reload the page and try again.');
      return;
    }
    final note = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EraseDialog(name: name, number: number),
    );
    if (note == null) return;
    await _save(
      r,
      () => widget.source.rpc('complete_privacy_request', {
        'p_request_id': r['id'],
        'p_notes': _withEarlierNote(r, note),
      }),
      'Personal details of $number deleted.',
    );
  }

  /// Gathers what an admin may read about the patient and shows it as a form that can be copied as text (RA 10173 access).
  Future<void> _viewCopy(DbRow r) async {
    final id = r['patient_id'] as Object;
    // Six reads: the buttons wait and a line says it is reading, so a second click does not start it again.
    setState(() {
      _busy = r['id'];
      _busyLabel = 'Reading the record…';
      _actionError = null;
      _errorAt = r['id'];
    });
    try {
      // A person registered twice and linked: the copy covers every record of that person.
      final asked = await widget.source.rows('patients', equals: {'id': id}, limit: 1);
      if (asked.isEmpty) {
        _failed('This record could not be found.');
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
        _failed('This record could not be found.');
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
      setState(() => _busy = null);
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
      if (mounted) _failed(e.message);
    } catch (_) {
      if (mounted) _failed('The record could not be read. Check your internet connection.');
    } finally {
      // Also after "could not be found", which returns early.
      if (mounted && _busy == r['id']) setState(() => _busy = null);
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
      // The reason goes after the identity check, which stays on the card as with Complete.
      onSave: (v) => widget.source.update(
        'data_privacy_requests',
        {'id': r['id']},
        {'status': 'rejected', 'notes': _withEarlierNote(r, v['note'])},
      ),
    );
    if (v != null) await _saved('Request declined.');
  }

  /// Runs a change that has no form of its own to stay open in, with every button off until it is done.
  Future<void> _save(DbRow r, Future<void> Function() action, String done) async {
    setState(() {
      _busy = r['id'];
      _busyLabel = 'Saving…';
      _actionError = null;
      _errorAt = r['id'];
    });
    try {
      await action();
      if (mounted) _say(done);
    } on AdminException catch (e) {
      if (mounted) _failed(e.message);
    } catch (_) {
      if (mounted) _failed(notSavedOffline);
    }
    await _load();
    if (mounted) setState(() => _busy = null);
  }

  @override
  Widget build(BuildContext context) {
    final all = _requests;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final open = all?.where(isOpenPrivacyRequest).toList();
    final closed = all?.where((r) => !isOpenPrivacyRequest(r)).toList().reversed.toList();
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
    final open = r['status'] == 'received' || r['status'] == 'identity_verified';
    final status = '${r['status']}';
    VoidCallback? when(VoidCallback f) => _busy == null ? f : null;
    final correcting = r['request_type'] == 'correct_data' && _numbers[r['patient_id']] != null;
    final at = DateTime.tryParse('${r['requested_at']}')?.toLocal();
    return SectionCard(
      title: '${_types[r['request_type']] ?? r['request_type']}',
      children: [
        InfoRow(
          'Patient',
          '${_names[r['patient_id']] ?? 'Record ${r['patient_id']}'}'
              '${_numbers[r['patient_id']] == null ? '' : ' (${_numbers[r['patient_id']]})'}',
        ),
        InfoRow(
          'Asked by',
          '${r['requested_by_name']}${r['requested_by_relationship'] == null ? '' : ' (${r['requested_by_relationship']})'}',
        ),
        InfoRow('Received', at == null ? '' : '${Fmt.date(at)}, ${Fmt.time(at)}${open ? _waited(at) : ''}'),
        // The same pill the patient sees for this request on their Privacy page: grey once declined.
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: StatusPill(_statuses[status] ?? status, switch (status) {
              'completed' => scheme.primary,
              'rejected' => scheme.onSurfaceVariant,
              _ => scheme.secondary,
            }),
          ),
        ),
        if (r['notes'] != null) InfoRow('Note', '${r['notes']}'),
        if (open) ...[
          const SizedBox(height: 8),
          Paragraph(_effect(r['request_type']), style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (status == 'received')
                FilledButton(onPressed: when(() => _verify(r)), child: const Text('Verify identity'))
              else ...[
                if (r['request_type'] == 'copy_of_data')
                  OutlinedButton(onPressed: when(() => _viewCopy(r)), child: const Text('View copy')),
                // Correcting happens on Patient records, so opening the right patient there is the main step;
                // Complete comes after, in the order the card's own words give.
                if (correcting)
                  FilledButton.icon(
                    onPressed: when(
                      () => context.go(patientRecordLink(_numbers[r['patient_id']], from: Routes.adminDataRequests)),
                    ),
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('Open patient record'),
                  ),
                if (r['request_type'] == 'erase_data')
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
                    onPressed: when(() => _complete(r)),
                    icon: const Icon(Icons.delete_forever_outlined),
                    label: const Text('Delete personal details…'),
                  )
                else if (correcting)
                  OutlinedButton(onPressed: when(() => _complete(r)), child: const Text('Complete request'))
                else
                  FilledButton(onPressed: when(() => _complete(r)), child: const Text('Complete request')),
              ],
              OutlinedButton(onPressed: when(() => _decline(r)), child: const Text('Decline with a note')),
              if (_busy == r['id']) SavingLine(label: _busyLabel),
            ],
          ),
          if (_actionError != null && _errorAt == r['id']) ...[const SizedBox(height: 12), AppNotice(_actionError!)],
        ],
      ],
    );
  }
}

/// The last step of a "Delete my data" request. Returns the admin's note ('' when none),
/// or null when cancelled. Delete stays locked until the patient number is typed.
class _EraseDialog extends StatefulWidget {
  const _EraseDialog({required this.name, required this.number});

  final String name, number;

  @override
  State<_EraseDialog> createState() => _EraseDialogState();
}

class _EraseDialogState extends State<_EraseDialog> {
  final _typed = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _matches => widget.number.isNotEmpty && _typed.text.trim().toUpperCase() == widget.number.toUpperCase();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget list(String heading, List<String> items) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading, style: text.titleSmall),
          for (final i in items) Paragraph('•  $i', style: text.bodyMedium),
        ],
      ),
    );
    // Esc closes it, asking first once something is typed; Enter never erases: only the red button does.
    return EscapeCloses(
      hasChanges: () => _typed.text.isNotEmpty || _note.text.trim().isNotEmpty,
      child: AlertDialog(
        icon: Icon(Icons.delete_forever_outlined, color: scheme.error),
        title: Text('Delete the personal details of ${widget.name} (${widget.number})?'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('This cannot be undone.', style: text.titleMedium?.copyWith(color: scheme.error)),
                const SizedBox(height: 12),
                list('Removed, for every linked record of this person', const [
                  'Name, birthdate, address, contact numbers and email',
                  'Guardian and other contact persons',
                  'Reasons typed for bookings and visits',
                  'The patient login, when no family member still uses it',
                  'Old and new values in the audit log',
                ]),
                list('Kept', const [
                  'Anonymous counts by barangay and service',
                  'Clinical notes, until the RHU data protection officer sets the rule',
                ]),
                TextField(
                  controller: _typed,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Type the patient number to confirm',
                    helperText: 'Type ${widget.number}',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _note,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Note (optional)'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
            onPressed: _matches ? () => Navigator.pop(context, _note.text.trim()) : null,
            child: const Text('Delete personal details'),
          ),
        ],
      ),
    );
  }
}
