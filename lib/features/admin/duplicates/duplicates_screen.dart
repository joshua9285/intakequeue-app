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
import '../../../core/widgets/paragraph.dart';

/// Possible duplicates (Fig. 16, step "Review flagged duplicates"). Owner: Jane Arianne A. Gaela.
///
/// The database flags two records with the same name and birthdate. Nothing merges automatically:
/// the admin compares them side by side and decides.
///   Different people: the flag is cleared and both records stay.
///   Same person: one record is linked under the other; history is kept and the change is audit-logged.
class DuplicatesScreen extends StatefulWidget {
  const DuplicatesScreen({super.key, required this.source});

  final AdminSource source;

  @override
  State<DuplicatesScreen> createState() => _DuplicatesScreenState();
}

class _DuplicatesScreenState extends State<DuplicatesScreen> {
  List<DbRow>? _flags;
  Map<Object?, DbRow> _patients = {};
  Map<Object?, String> _barangays = {};
  Map<Object?, int> _visitCounts = {};
  String? _error;

  /// The flag a Link is saving for; both buttons of every pair wait until it is done.
  Object? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final src = widget.source;
      final flags = await src.rows(
        'patient_duplicate_flags',
        equals: {'status': 'open'},
        orderBy: const ['detected_at'],
      );
      final ids = <Object>{
        for (final f in flags) ...[f['patient_id'] as Object, f['possible_match_id'] as Object],
      }.toList();
      final patients = ids.isEmpty ? <DbRow>[] : await src.rows('patients', oneOf: ('id', ids));
      final visits = ids.isEmpty ? <DbRow>[] : await src.rows('visits', oneOf: ('patient_id', ids));
      final barangays = await src.rows('ref_barangay');
      if (!mounted) return;
      setState(() {
        _flags = flags;
        _patients = {for (final p in patients) p['id']: p};
        _barangays = {for (final b in barangays) b['psgc10']: '${b['barangay_name']}'};
        _visitCounts = {for (final id in ids) id: visits.where((v) => v['patient_id'] == id).length};
        _error = null;
      });
      // The count beside Possible duplicates in the menu follows this list.
      WaitingCountsScope.refresh(context);
    } on AdminException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The flagged records could not be loaded. Check your internet connection.');
    }
  }

  void _say(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  /// Why the last Link did not work, and the flag it was for. It shows inside that pair, next to the buttons
  /// that were clicked, and stays until the next action, as on the patient site.
  String? _actionError;
  Object? _errorAt;

  /// Writes the decision on a flag; a link first points the other record at the one that is kept.
  Future<void> _write(DbRow flag, String status, String note, {DbRow? alsoUpdatePatient, Object? patientId}) async {
    if (alsoUpdatePatient != null) {
      await widget.source.update('patients', {'id': patientId}, alsoUpdatePatient);
    }
    await widget.source.update(
      'patient_duplicate_flags',
      {'id': flag['id']},
      {
        'status': status,
        'reviewed_by': widget.source.userId,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
        'review_note': note.isEmpty ? null : note,
      },
    );
  }

  /// The note form saves itself and stays open if that fails, so the note is not lost.
  Future<void> _different(DbRow flag) async {
    final note = await showRecordForm(
      context,
      title: 'Mark as different people',
      saveLabel: 'Clear the flag',
      fields: const [
        FieldSpec('note', 'Note (optional)', kind: FieldKind.multiline, helper: 'Both records stay as they are.'),
      ],
      onSave: (v) => _write(flag, 'different_people', '${v['note'] ?? ''}'),
    );
    if (note == null || !mounted) return;
    _say('Marked as different people. The flag is cleared.');
    await _load();
  }

  Future<void> _link(DbRow flag) async {
    final a = _patients[flag['patient_id']], b = _patients[flag['possible_match_id']];
    if (a == null || b == null) return;
    // The suggested record to keep is the one with more visits; on a tie, the older record.
    final visitsA = _visitCounts[a['id']] ?? 0, visitsB = _visitCounts[b['id']] ?? 0;
    // The record number grows with each new record, so the smaller one is the older.
    final bIsOlder = (b['id'] as num) < (a['id'] as num);
    final suggested = visitsB > visitsA || (visitsB == visitsA && bIsOlder) ? b : a;
    final other = identical(suggested, a) ? b : a;
    String visits(DbRow p) => '${_visitCounts[p['id']] ?? 0} visit${_visitCounts[p['id']] == 1 ? '' : 's'}';
    final keep = await showDialog<DbRow>(
      context: context,
      barrierDismissible: false,
      builder: (c) => EscapeCloses(
        child: AlertDialog(
          title: const Text('Link under one patient ID'),
          content: SizedBox(
            width: 480,
            child: Paragraph(
              'Choose the record to keep. ${suggested['patient_no']} has ${visits(suggested)} and '
              '${other['patient_no']} has ${visits(other)}, so keeping ${suggested['patient_no']} is suggested.\n\n'
              'The other record is linked to it, its history moves with it, and the change is written to the audit log. '
              'Nothing is deleted, but there is no undo on this page.\n\n'
              'Check an ID first: a patient login on either record will open both.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            OutlinedButton(onPressed: () => Navigator.pop(c, other), child: Text('Keep ${other['patient_no']}')),
            FilledButton(
              onPressed: () => Navigator.pop(c, suggested),
              child: Text('Keep ${suggested['patient_no']} (suggested)'),
            ),
          ],
        ),
      ),
    );
    if (keep == null) return;
    final linked = identical(keep, a) ? b : a;
    setState(() {
      _busy = flag['id'];
      _actionError = null;
      _errorAt = flag['id'];
    });
    try {
      await _write(
        flag,
        'linked',
        'Linked to ${keep['patient_no']}',
        alsoUpdatePatient: {'merged_into_patient_id': keep['id']},
        patientId: linked['id'],
      );
      if (mounted) _say('Linked under one patient ID.');
    } on AdminException catch (e) {
      if (mounted) setState(() => _actionError = 'Not linked. ${e.message}');
    } catch (_) {
      if (mounted) setState(() => _actionError = 'Not linked. $notSavedOffline');
    }
    await _load();
    if (mounted) setState(() => _busy = null);
  }

  @override
  Widget build(BuildContext context) {
    final flags = _flags;
    final missing = flags
        ?.where((f) => _patients[f['patient_id']] == null || _patients[f['possible_match_id']] == null)
        .length;
    return AdminPage(
      source: widget.source,
      title: 'Possible duplicates',
      subtitle: 'Records with the same name and birthdate. Nothing merges automatically; you decide.',
      children: [
        if (_error != null)
          PageError(_error!, onRetry: _load)
        else if (flags == null)
          const PageLoading()
        else if (flags.isEmpty)
          const PageBanner('No possible duplicates are waiting for review.', icon: Icons.check_circle_outline)
        else ...[
          if (missing! > 0)
            PageBanner(
              '$missing flagged ${missing == 1 ? 'pair cannot' : 'pairs cannot'} be shown because one of the records '
              'is no longer available (for example, deleted on request).',
              icon: Icons.info_outline,
            ),
          for (final f in flags)
            if (_patients[f['patient_id']] != null && _patients[f['possible_match_id']] != null)
              SectionCard(
                title: '${_fullName(_patients[f['patient_id']]!)} · flagged ${_date(f['detected_at'])}',
                children: [
                  LayoutBuilder(
                    builder: (context, box) {
                      final a = _patients[f['patient_id']]!, b = _patients[f['possible_match_id']]!;
                      final left = _Record(a, b, _barangays, _visitCounts[f['patient_id']] ?? 0);
                      final right = _Record(b, a, _barangays, _visitCounts[f['possible_match_id']] ?? 0);
                      return box.maxWidth < 640
                          ? Column(children: [left, const SizedBox(height: 12), right])
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: left),
                                const SizedBox(width: 16),
                                Expanded(child: right),
                              ],
                            );
                    },
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      OutlinedButton(
                        onPressed: _busy == null ? () => _different(f) : null,
                        child: const Text('Different people: clear the flag'),
                      ),
                      FilledButton(
                        onPressed: _busy == null ? () => _link(f) : null,
                        child: const Text('Same person: link under one patient ID'),
                      ),
                      if (_busy == f['id']) const SavingLine(),
                    ],
                  ),
                  if (_actionError != null && _errorAt == f['id']) ...[
                    const SizedBox(height: 12),
                    AppNotice(_actionError!),
                  ],
                ],
              ),
        ],
      ],
    );
  }
}

String _date(Object? iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  return d == null ? '' : Fmt.date(d);
}

String _fullName(DbRow p) => [
  p['first_name'],
  p['middle_name'],
  p['last_name'],
  p['suffix'],
].where((x) => x != null && '$x'.isNotEmpty).join(' ');

/// One record of the pair, with the details that help decide. Details that differ from [other] are marked.
class _Record extends StatelessWidget {
  const _Record(this.p, this.other, this.barangays, this.visits);

  final DbRow p, other;
  final Map<Object?, String> barangays;
  final int visits;

  @override
  Widget build(BuildContext context) {
    final name = _fullName(p);
    String born(DbRow r) {
      final d = DateTime.tryParse('${r['birthdate']}');
      return d == null ? '—' : Fmt.date(d);
    }

    String sex(DbRow r) => switch (r['sex']) {
      'F' => 'Female',
      'M' => 'Male',
      _ => '—',
    };
    String text(DbRow r, String key) => '${r[key] ?? ''}'.trim().isEmpty ? '—' : '${r[key]}'.trim();
    // Whose login opens the record: two children of one parent share a login, one person has one.
    String login(DbRow r) => r['account_user_id'] == null
        ? 'None'
        : r['relationship_to_holder'] == 'self'
        ? 'Their own'
        : "A family member's";
    // "Zone 1 (differs)": the words carry it, so it is not color alone.
    String mark(String Function(DbRow) show) => show(p) == show(other) ? show(p) : '${show(p)} (differs)';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(name, style: Theme.of(context).textTheme.titleMedium),
          InfoRow('Patient no.', '${p['patient_no']}'),
          InfoRow('Middle name', mark((r) => text(r, 'middle_name'))),
          InfoRow('Birthdate', mark(born)),
          InfoRow('Sex', mark(sex)),
          InfoRow('Barangay', mark((r) => barangays[r['barangay_psgc10']] ?? '—')),
          InfoRow('Contact', mark((r) => text(r, 'contact_number'))),
          // For children, the guardian is often what tells two records apart.
          InfoRow('Guardian', mark((r) => text(r, 'guardian_name'))),
          InfoRow('Login', mark(login)),
          InfoRow('Visits', '$visits'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              // Same tab, with Back to this page there, so no new-tab icon.
              onPressed: () => context.go(patientRecordLink(p['patient_no'], from: Routes.adminDuplicates)),
              icon: const Icon(Icons.arrow_forward, size: 20),
              label: Text('Open the full record of ${p['patient_no']}'),
            ),
          ),
        ],
      ),
    );
  }
}
