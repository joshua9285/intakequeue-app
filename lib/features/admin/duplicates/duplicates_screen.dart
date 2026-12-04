import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_editor.dart';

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
    } on AdminException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The flagged records could not be loaded. Check your internet connection.');
    }
  }

  void _say(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _decide(DbRow flag, String status, String note, {DbRow? alsoUpdatePatient, Object? patientId}) async {
    try {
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
      if (!mounted) return;
      _say(status == 'linked' ? 'Linked under one patient ID.' : 'Marked as different people. The flag is cleared.');
      await _load();
    } on AdminException catch (e) {
      if (mounted) _say(e.message);
    }
  }

  Future<void> _different(DbRow flag) async {
    final note = await showRecordForm(
      context,
      title: 'Mark as different people',
      saveLabel: 'Clear the flag',
      fields: const [
        FieldSpec('note', 'Note (optional)', kind: FieldKind.multiline, helper: 'Both records stay as they are.'),
      ],
    );
    if (note != null) await _decide(flag, 'different_people', '${note['note'] ?? ''}');
  }

  Future<void> _link(DbRow flag) async {
    final a = _patients[flag['patient_id']], b = _patients[flag['possible_match_id']];
    if (a == null || b == null) return;
    // The record kept is the one with more history, unless the admin picks the other.
    final keep = await showDialog<DbRow>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Link under one patient ID'),
        content: Text(
          'Choose the record to keep. The other is linked to it, its history moves with it, and the change is written to the audit log. Nothing is deleted.\n\n'
          'Check an ID first: a patient login on either record will open both.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          OutlinedButton(onPressed: () => Navigator.pop(c, b), child: Text('Keep ${b['patient_no']}')),
          FilledButton(onPressed: () => Navigator.pop(c, a), child: Text('Keep ${a['patient_no']}')),
        ],
      ),
    );
    if (keep == null) return;
    final other = identical(keep, a) ? b : a;
    await _decide(
      flag,
      'linked',
      'Linked to ${keep['patient_no']}',
      alsoUpdatePatient: {'merged_into_patient_id': keep['id']},
      patientId: other['id'],
    );
  }

  @override
  Widget build(BuildContext context) {
    final flags = _flags;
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
        else
          for (final f in flags)
            if (_patients[f['patient_id']] != null && _patients[f['possible_match_id']] != null)
              SectionCard(
                title: 'Flagged ${_date(f['detected_at'])}',
                children: [
                  LayoutBuilder(
                    builder: (context, box) {
                      final left = _Record(_patients[f['patient_id']]!, _barangays, _visitCounts[f['patient_id']] ?? 0);
                      final right = _Record(
                        _patients[f['possible_match_id']]!,
                        _barangays,
                        _visitCounts[f['possible_match_id']] ?? 0,
                      );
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
                        onPressed: () => _different(f),
                        child: const Text('Different people: clear the flag'),
                      ),
                      FilledButton(
                        onPressed: () => _link(f),
                        child: const Text('Same person: link under one patient ID'),
                      ),
                    ],
                  ),
                ],
              ),
      ],
    );
  }
}

String _date(Object? iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  return d == null ? '' : Fmt.date(d);
}

/// One record of the pair, with the details that help decide.
class _Record extends StatelessWidget {
  const _Record(this.p, this.barangays, this.visits);

  final DbRow p;
  final Map<Object?, String> barangays;
  final int visits;

  @override
  Widget build(BuildContext context) {
    final name = [
      p['first_name'],
      p['middle_name'],
      p['last_name'],
      p['suffix'],
    ].where((x) => x != null && '$x'.isNotEmpty).join(' ');
    final born = DateTime.tryParse('${p['birthdate']}');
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
          InfoRow('Birthdate', born == null ? '' : Fmt.date(born)),
          InfoRow('Barangay', barangays[p['barangay_psgc10']] ?? '—'),
          InfoRow('Contact', '${p['contact_number'] ?? '—'}'),
          InfoRow('Visits', '$visits'),
        ],
      ),
    );
  }
}
