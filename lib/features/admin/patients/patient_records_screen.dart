import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/shells/staff_shell.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_editor.dart';
import '../../../core/widgets/paragraph.dart';

/// Patient records (Fig. 16, "Search or correct intake records"). Owner: Jane Arianne A. Gaela.
/// The admin searches a patient, sees basic information and visit history, and corrects basic information.
/// No clinical data appears here: diagnosis and vitals are corrected by the health staff who entered them.
/// The database writes every change to the audit log.
class PatientRecordsScreen extends StatefulWidget {
  const PatientRecordsScreen({super.key, required this.source, this.patientNo, this.backTo});

  final AdminSource source;

  /// Opens this patient at once, when another page links here (a Correct my data request).
  final String? patientNo;

  /// The page that linked here, like Possible duplicates: a Back link then leads to it again.
  final String? backTo;

  @override
  State<PatientRecordsScreen> createState() => _PatientRecordsScreenState();
}

class _PatientRecordsScreenState extends State<PatientRecordsScreen> {
  final _query = TextEditingController();
  List<DbRow>? _results;
  List<DbRow> _barangays = [];

  /// The barangay list did not load. A record then shows "Not loaded" rather than a wrong "—", and the
  /// correction form tries again before it opens.
  bool _barangaysFailed = false;

  /// Why Correct information did not open; shown at the top of that record, next to the button.
  String? _editError;
  DbRow? _selected;

  /// Null while loading. A failed load is kept apart, so it never reads as "No visits yet".
  List<DbRow>? _visits;
  bool _visitsFailed = false;

  /// The patient number of the record this one is linked to, after a duplicate was merged.
  String? _linkedNo;
  List<DbRow> _services = [];
  String? _error;

  /// Why a temporary password could not be given; it stays under the button, as on the patient site.
  String? _passwordError;

  /// True while the temporary password is being made.
  bool _makingPassword = false;

  /// A search shows at most this many patients; a longer list asks for a closer search.
  static const _shown = 50;

  /// The visit history shows this many at first; Show all visits reads the rest.
  static const _firstVisits = 30;
  bool _allVisits = false;

  /// The record card, to scroll it into view when a patient is picked below a long list.
  final _detailKey = GlobalKey();
  bool _busy = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadBarangays();
    final no = widget.patientNo?.trim();
    if (no != null && no.isNotEmpty) {
      _query.text = no;
      _search(open: no);
    }
  }

  /// Searches by name or patient number. With [open], the record with that number is opened too.
  Future<void> _search({String? open}) async {
    final text = _query.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _selected = null;
    });
    try {
      // First and last name and the patient number are searched; children of one account share nothing else.
      final rows = await widget.source.rows(
        'patients',
        search: (const ['first_name', 'last_name', 'patient_no'], text),
        orderBy: const ['last_name', 'first_name'],
        limit: _shown,
      );
      if (mounted) {
        setState(() {
          _results = rows.where((r) => r['anonymized_at'] == null).toList();
          _busy = false;
        });
        final match = _results!.where((r) => r['patient_no'] == open).firstOrNull;
        if (match != null) await _select(match);
      }
    } on AdminException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'The search could not be done. Check your internet connection.';
          _busy = false;
        });
      }
    }
  }

  Future<void> _select(DbRow p, {bool allVisits = false}) async {
    final other = _selected?['id'] != p['id'];
    setState(() {
      _selected = p;
      _editError = null;
      _visits = null;
      _visitsFailed = false;
      _allVisits = allVisits;
      if (other) {
        _linkedNo = null;
        _passwordError = null;
      }
    });
    // The record opens under the list; it is brought into view, so the click visibly did something.
    if (other) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final card = _detailKey.currentContext;
        if (card != null && card.mounted) {
          Scrollable.ensureVisible(card, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
      });
    }
    try {
      // One more than is shown, to know whether there are older ones.
      final v = await widget.source.rows(
        'visits',
        equals: {'patient_id': p['id']},
        orderBy: const ['visit_date'],
        descending: true,
        limit: allVisits ? null : _firstVisits + 1,
      );
      final s = _services.isEmpty ? await widget.source.rows('services') : _services;
      final linkedId = p['merged_into_patient_id'];
      final linked = linkedId == null ? <DbRow>[] : await widget.source.rows('patients', equals: {'id': linkedId});
      // Another patient may have been picked while this one loaded.
      if (!mounted || _selected?['id'] != p['id']) return;
      setState(() {
        _visits = v;
        _services = s;
        _linkedNo = linked.isEmpty ? null : '${linked.first['patient_no']}';
      });
    } catch (_) {
      if (mounted && _selected?['id'] == p['id']) setState(() => _visitsFailed = true);
    }
  }

  Future<void> _loadBarangays() async {
    try {
      final b = await widget.source.rows('ref_barangay', orderBy: const ['sort_order', 'barangay_name']);
      if (mounted) {
        setState(() {
          _barangays = b;
          _barangaysFailed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _barangaysFailed = true);
    }
  }

  Future<void> _edit(DbRow p) async {
    // Without the list the Barangay field would have nothing to choose from, and saving would be blocked.
    if (_barangays.isEmpty) await _loadBarangays();
    if (!mounted) return;
    if (_barangays.isEmpty) {
      setState(
        () => _editError =
            'The list of barangays did not load, so the form cannot open yet. '
            'Check your internet connection and click Correct information again.',
      );
      return;
    }
    setState(() => _editError = null);
    final saved = await showRecordForm(
      context,
      title: 'Correct basic information',
      editing: true,
      initial: p,
      fields: [
        const FieldSpec('first_name', 'First name', required: true),
        const FieldSpec('middle_name', 'Middle name'),
        const FieldSpec('last_name', 'Last name', required: true),
        const FieldSpec('suffix', 'Suffix'),
        const FieldSpec('birthdate', 'Birthdate', kind: FieldKind.date, required: true),
        const FieldSpec(
          'sex',
          'Sex',
          kind: FieldKind.choice,
          required: true,
          choices: [('M', 'Male'), ('F', 'Female')],
        ),
        // A record that has a barangay keeps one (the map counts it); one registered without can still get one.
        FieldSpec(
          'barangay_psgc10',
          'Barangay',
          kind: FieldKind.choice,
          required: p['barangay_psgc10'] != null,
          emptyChoice: 'Not given yet',
          choices: [for (final b in _barangays) ('${b['psgc10']}', '${b['barangay_name']}')],
        ),
        const FieldSpec('street_purok', 'Street or purok'),
        // The same rule as the patient site and the database; a record that has a number keeps one.
        FieldSpec(
          'contact_number',
          'Contact number',
          kind: FieldKind.phone,
          required: p['contact_number'] != null,
          pattern: _contactPattern,
          patternMessage: _contactMessage,
          helper: 'Like 09171234567, or a landline with its area code',
        ),
        const FieldSpec('guardian_name', 'Guardian (for minors)', helper: 'Needed for a patient below 18'),
        FieldSpec(
          'guardian_contact_number',
          'Guardian contact number',
          kind: FieldKind.phone,
          pattern: _contactPattern,
          patternMessage: _contactMessage,
        ),
      ],
      check: (v, _) => checkPatientCorrection(v),
      onSave: (v) => widget.source.update('patients', {'id': p['id']}, v),
    );
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Changes saved and written to the audit log.')));
    final fresh = await widget.source.rows('patients', equals: {'id': p['id']});
    if (fresh.isNotEmpty && mounted) {
      setState(() {
        _selected = fresh.first;
        _results = _results?.map((r) => r['id'] == p['id'] ? fresh.first : r).toList();
      });
    }
  }

  /// Asks first, then shows the new password once. The Edge Function writes the audit log.
  Future<void> _temporaryPassword(DbRow p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Give a temporary password?'),
        content: Text(
          'Only with ${_name(p)} in front of you, after checking a valid ID. '
          'Their old password stops working. This is written to the audit log.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('I checked the ID')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // The button waits while the password is made: a second one would make the first stop working.
    setState(() {
      _passwordError = null;
      _makingPassword = true;
    });
    try {
      final password = await widget.source.temporaryPassword(p['id'] as int);
      if (!mounted) return;
      setState(() => _makingPassword = false);
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          title: const Text('Temporary password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(password, style: Theme.of(c).textTheme.headlineSmall?.copyWith(letterSpacing: 2)),
              const SizedBox(height: 12),
              const Text(
                'Tell it to the patient or write it down for them. It is shown only once. '
                'Ask them to log in and change it on the Account page.',
              ),
            ],
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Done'))],
        ),
      );
    } on AdminException catch (e) {
      if (mounted) setState(() => _passwordError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _passwordError = 'No password was made. Check your internet connection and try again.');
      }
    } finally {
      if (mounted && _makingPassword) setState(() => _makingPassword = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final results = _results;
    final back = staffNavItems.where((i) => i.route == widget.backTo).firstOrNull;
    return AdminPage(
      source: widget.source,
      title: 'Patient records',
      subtitle: 'Search a patient and correct basic information. Clinical entries are corrected by the health staff who made them.',
      children: [
        if (back != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextButton.icon(
                onPressed: () => context.go(back.route),
                icon: const Icon(Icons.arrow_back),
                label: Text('Back to ${back.label}'),
              ),
            ),
          ),
        SectionCard(
          title: 'Search',
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _query,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      labelText: 'Name or patient number',
                      helperText: 'A name, like Juan Cruz or just Cruz, or a patient number',
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _search,
                    icon: const Icon(Icons.search),
                    label: const Text('Search'),
                  ),
                ),
              ],
            ),
          ],
        ),
        if (_error != null) AppNotice(_error!),
        if (_busy) const PageLoading(),
        if (results != null && !_busy)
          SectionCard(
            title: results.isEmpty
                ? 'No patient found'
                : results.length >= _shown
                ? 'The first $_shown found'
                : '${results.length} found',
            children: [
              if (results.isEmpty) Paragraph('Try another spelling, or a shorter part of the name.', style: text.bodyLarge),
              if (results.length >= _shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Paragraph(
                    'There may be more. Type more of the name, or the patient number, to find the right one.',
                    style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              for (final p in results)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  selected: _selected?['id'] == p['id'],
                  title: Text(_name(p), style: text.titleMedium),
                  subtitle: Text('${p['patient_no']} · born ${_born(p)}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _select(p),
                ),
            ],
          ),
        if (_selected != null) _detail(_selected!, text, scheme),
      ],
    );
  }

  Widget _detail(DbRow p, TextTheme text, ColorScheme scheme) {
    final barangay = _barangays.where((b) => b['psgc10'] == p['barangay_psgc10']).firstOrNull;
    return SectionCard(
      key: _detailKey,
      title: _name(p),
      action: FilledButton.icon(
        onPressed: () => _edit(p),
        icon: const Icon(Icons.edit_outlined),
        label: const Text('Correct information'),
      ),
      children: [
        if (_editError != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: AppNotice(_editError!)),
        InfoRow('Patient no.', '${p['patient_no']}'),
        InfoRow('Birthdate', _born(p)),
        InfoRow('Sex', p['sex'] == 'F' ? 'Female' : (p['sex'] == 'M' ? 'Male' : '—')),
        InfoRow(
          'Barangay',
          barangay != null
              ? '${barangay['barangay_name']}'
              : p['barangay_psgc10'] != null && _barangaysFailed
              ? 'Not loaded. Reload the page to see it.'
              : '—',
        ),
        InfoRow('Contact', '${p['contact_number'] ?? '—'}'),
        if (p['guardian_name'] != null) InfoRow('Guardian', '${p['guardian_name']}'),
        if (p['merged_into_patient_id'] != null) InfoRow('Linked to', _linkedNo ?? 'Another patient record'),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go('${Routes.adminAuditLog}?no=${Uri.encodeQueryComponent('${p['patient_no']}')}'),
            icon: const Icon(Icons.history),
            label: const Text('See who changed this record (audit log)'),
          ),
        ),
        // Only the account holder's own record leads to a login.
        if (p['relationship_to_holder'] == 'self' && p['account_user_id'] != null) ...[
          const Divider(height: 28),
          Text('Login help', style: text.titleMedium),
          const SizedBox(height: 4),
          Paragraph(
            'For a patient who forgot their password and has no email to reset it. Check a valid ID first.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: _makingPassword
                ? const SavingLine(label: 'Making a temporary password…')
                : OutlinedButton.icon(
                    onPressed: () => _temporaryPassword(p),
                    icon: const Icon(Icons.key_outlined),
                    label: const Text('Give a temporary password'),
                  ),
          ),
          if (_passwordError != null) ...[const SizedBox(height: 8), AppNotice(_passwordError!)],
        ],
        const Divider(height: 28),
        Text('Visit history', style: text.titleMedium),
        const SizedBox(height: 8),
        if (_visitsFailed)
          PageError('The visit history could not be loaded.', onRetry: () => _select(p))
        else if (_visits == null)
          const PageLoading()
        else if (_visits!.isEmpty)
          Paragraph('No visits yet.', style: text.bodyLarge)
        else ...[
          for (final v in _allVisits ? _visits! : _visits!.take(_firstVisits))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Paragraph(
                '${Fmt.date(DateTime.parse('${v['visit_date']}'))} · ${nameIn(_services, 'service_id', v['initial_service_id'])} · ${_visitStatus(v['status'])}',
                style: text.bodyLarge,
              ),
            ),
          // The list stops at the latest ones; it says so, and the rest is one click away.
          if (!_allVisits && _visits!.length > _firstVisits) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Paragraph('The latest $_firstVisits visits are shown.', style: text.bodyMedium),
                TextButton(onPressed: () => _select(p, allVisits: true), child: const Text('Show all visits')),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

/// Same rule as `patients.contact_number` and the patient site: a mobile or a landline. Spaces and dashes typed
/// in it are taken out before the check and the save.
final _contactPattern = RegExp(r'^(09\d{9}|\+639\d{9}|0[2-8]\d{7,9})$');
const _contactMessage = 'Use 09XXXXXXXXX, +639XXXXXXXXX or a landline with its area code';

/// The checks of the patient site on a corrected record: a birthdate that is not in the future, and a guardian
/// (name and number) for a patient below 18. The database refuses both too, but only after Save, in its own words.
(String, String)? checkPatientCorrection(DbRow v, {DateTime? today}) {
  final born = Validators.parseDate('${v['birthdate'] ?? ''}');
  if (born == null) return null;
  final now = today ?? rhuToday();
  final problem = Validators.birthdate(born, today: now);
  if (problem != null) return ('birthdate', problem);
  if (Validators.needsGuardian(born, today: now)) {
    final missing = (v['missing_fields'] as Map?) ?? const {};
    if ('${v['guardian_name'] ?? ''}'.trim().isEmpty && !missing.containsKey('guardian_name')) {
      return ('guardian_name', 'A patient below 18 needs a parent or guardian');
    }
    if ('${v['guardian_contact_number'] ?? ''}'.trim().isEmpty && !missing.containsKey('guardian_contact_number')) {
      return ('guardian_contact_number', 'A patient below 18 needs the guardian\'s contact number');
    }
  }
  return null;
}

/// A link to one patient on Patient records, with Back to the page it was opened from.
String patientRecordLink(Object? patientNo, {required String from}) =>
    '${Routes.adminPatients}?no=${Uri.encodeQueryComponent('$patientNo')}&from=${Uri.encodeQueryComponent(from)}';

String _name(DbRow p) => [
  p['first_name'],
  p['middle_name'],
  p['last_name'],
  p['suffix'],
].where((x) => x != null && '$x'.isNotEmpty).join(' ');

String _born(DbRow p) {
  final d = DateTime.tryParse('${p['birthdate']}');
  return d == null ? '—' : Fmt.date(d);
}

String _visitStatus(Object? s) => switch (s) {
  'active' => 'In progress',
  'completed' => 'Completed',
  'cancelled' => 'Cancelled',
  'left' => 'Left',
  'incomplete' => 'Incomplete',
  _ => '$s',
};
