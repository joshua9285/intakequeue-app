import 'package:material_ui/material_ui.dart';

import '../../../app/shells/waiting_counts.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/staff_role.dart';
import '../../../data/repositories/admin_repository.dart';
import '../../../data/repositories/staff_repository.dart';
import '../widgets/escape_closes.dart';
import '../widgets/record_editor.dart';
import '../../../core/widgets/paragraph.dart';

/// Staff accounts (Fig. 16). Owner: Jane Arianne A. Gaela.
/// List, approve with a role, decline; and, when [source] is given, change role, assign stations,
/// deactivate and reactivate. Deactivating keeps all past records (flowchart Fig. 16).
/// Creating an account and resetting a password need the Supabase service key, which never goes in the app:
/// staff sign up themselves, the admin approves, and a forgotten password is reset by the staff member
/// from the staff login page.
class StaffAccountsScreen extends StatefulWidget {
  const StaffAccountsScreen({super.key, this.repository, this.source})
    : assert(repository != null || source != null, 'Give a source, or a repository in tests');

  /// Replaced in tests.
  final StaffRepository? repository;

  /// For the extra actions. Without it only approve and decline are offered.
  final AdminSource? source;

  @override
  State<StaffAccountsScreen> createState() => _StaffAccountsScreenState();
}

class _StaffAccountsScreenState extends State<StaffAccountsScreen> {
  late final StaffRepository _repository = widget.repository ?? StaffRepository(widget.source!);
  List<StaffAccount>? _accounts;
  Map<Object?, bool> _canDiagnose = {};
  Map<Object?, Set<String>> _stationsOf = {};
  List<DbRow> _stations = [];
  String? _error;

  /// The account an action is saving for. Every button waits until it is done, so a second click
  /// cannot send the same change twice.
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _repository.accounts();
      final src = widget.source;
      final profiles = src == null ? <DbRow>[] : await src.rows('staff_profiles');
      final assigned = src == null ? <DbRow>[] : await src.rows('staff_station_assignments');
      final stations = src == null ? <DbRow>[] : await src.rows('stations', orderBy: const ['step_order']);
      if (!mounted) return;
      setState(() {
        _canDiagnose = {for (final p in profiles) p['user_id']: p['can_enter_diagnosis'] == true};
        _stationsOf = {};
        for (final a in assigned.where((a) => a['ended_at'] == null)) {
          (_stationsOf[a['staff_id']] ??= {}).add('${a['station_id']}');
        }
        _stations = stations;
        _accounts = list;
        _error = null;
      });
      // The count beside Staff accounts in the menu follows this list.
      WaitingCountsScope.refresh(context);
    } on AdminException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The staff accounts could not be loaded. Check your internet connection.');
    }
  }

  void _say(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  /// Why the last action on the page did not work. It stays at the top until the next action, as on the
  /// patient site; a snackbar would be gone in four seconds.
  String? _actionError;

  /// The account [_actionError] is about; the notice shows under that account's buttons.
  String? _errorAt;

  /// Runs a change that has no form of its own to stay open in, with the buttons of every account off.
  Future<void> _run(StaffAccount a, Future<void> Function() action, String done) async {
    setState(() {
      _busy = a.id;
      _actionError = null;
      _errorAt = a.id;
    });
    try {
      await action();
      if (mounted) _say(done);
    } on AdminException catch (e) {
      if (mounted) setState(() => _actionError = e.message);
    } catch (_) {
      if (mounted) setState(() => _actionError = notSavedOffline);
    }
    await _load();
    if (mounted) setState(() => _busy = null);
  }

  /// After a form saved the change itself: say so and show the new state.
  Future<void> _saved(String done) async {
    if (!mounted) return;
    _say(done);
    await _load();
  }

  /// Runs [action] from a dialog's main button. The dialog stays open with the error if it fails,
  /// so nothing that was picked is lost; it closes with true when saved.
  Future<void> _saveIn(
    BuildContext dialog,
    void Function(void Function()) set,
    void Function(bool saving, String? error) show,
    Future<void> Function() action,
  ) async {
    set(() => show(true, null));
    try {
      await action();
      if (dialog.mounted) Navigator.pop(dialog, true);
    } on AdminException catch (e) {
      if (dialog.mounted) set(() => show(false, e.message));
    } catch (_) {
      if (dialog.mounted) set(() => show(false, notSavedOffline));
    }
  }

  /// True for the admin's own account, which cannot lose its access by mistake.
  bool _isMe(StaffAccount a) => widget.source?.userId == a.id;

  /// Approves a waiting account, or a declined one after all. No role is chosen for the admin: the sign-up
  /// only says what the person asked for. Health staff get their stations in the same step, so a new nurse
  /// does not log in to an empty queue page.
  ///
  /// Approving and saving the stations are two saves. When the first worked and the second did not, the dialog
  /// says the account is already approved; a retry saves what is still missing, and Cancel still shows the account
  /// as approved (it can log in), with how to add the stations later.
  Future<void> _approve(StaffAccount a) async {
    final src = widget.source;
    StaffRole? approvedAs;
    final ok = await _roleDialog(
      a,
      title: a.status == 'rejected' ? 'Approve ${a.name} after all' : 'Approve ${a.name}',
      intro: 'Asked for: ${a.position}',
      saveLabel: 'Approve account',
      write: (role, diagnosis, stations) async {
        // Saving the approval again on a retry is harmless: it only sets the same values.
        await _repository.approve(a.id, role, canEnterDiagnosis: diagnosis);
        approvedAs = role;
        if (role != StaffRole.healthWorker || src == null) return;
        try {
          await _saveStations(src, a, stations);
        } catch (e) {
          throw AdminException(
            '${a.name} is approved and can log in, but the stations were not saved. '
            '${e is AdminException ? e.message : 'Check your internet connection.'} '
            'Try again, or Cancel and use Stations on their account later.',
          );
        }
      },
    );
    if (ok != null) {
      await _saved('${a.name} can now log in as ${ok.label}.');
    } else if (approvedAs != null && mounted) {
      // Cancelled after the approval saved: show the account where it now is, not as still waiting.
      setState(() {
        _actionError =
            '${a.name} is approved as ${approvedAs!.label} and can log in, but has no station yet. '
            'Use Stations below to add them.';
        _errorAt = a.id;
      });
      await _load();
    }
  }

  /// Changes the role of an approved account, in the same dialog as Approve.
  Future<void> _changeRole(StaffAccount a) async {
    final src = widget.source!;
    final ok = await _roleDialog(
      a,
      title: 'Change role of ${a.name}',
      saveLabel: 'Save role',
      role: a.role,
      diagnosis: _canDiagnose[a.id] ?? false,
      stations: {...?_stationsOf[a.id]},
      write: (role, diagnosis, stations) async {
        await src.update('staff_profiles', {'user_id': a.id}, {'role': role.dbValue, 'can_enter_diagnosis': diagnosis});
        // Stations belong to Health staff; another role keeps its history of them as it is.
        if (role != StaffRole.healthWorker) return;
        await _saveStations(src, a, stations);
      },
    );
    if (ok != null) await _saved('Role of ${a.name} saved.');
  }

  /// Adds the stations newly picked and ends the ones no longer picked. History is kept.
  /// What is assigned now is read first, so a retry after a failure part-way only does what is still missing,
  /// instead of adding a station twice and failing on it every time.
  Future<void> _saveStations(AdminSource src, StaffAccount a, Set<String> picked) async {
    final open = [
      for (final r in await src.rows('staff_station_assignments', equals: {'staff_id': a.id}))
        if (r['ended_at'] == null) r,
    ];
    final now = {for (final r in open) '${r['station_id']}'};
    for (final id in picked.difference(now)) {
      await src.insert('staff_station_assignments', {'staff_id': a.id, 'station_id': id, 'assigned_by': src.userId});
    }
    for (final r in open.where((r) => !picked.contains('${r['station_id']}'))) {
      await src.update(
        'staff_station_assignments',
        {'id': r['id']},
        {'ended_at': DateTime.now().toUtc().toIso8601String()},
      );
    }
  }

  /// True when two sets of stations differ, so Esc asks before throwing a swap away, not only a count change.
  bool _differ(Set<String> a, Set<String> b) => a.length != b.length || !a.containsAll(b);

  /// The station ticks of both station dialogs, with the same rule: Health staff need at least one.
  List<Widget> _stationPicker(BuildContext c, Set<String> picked, void Function(void Function()) set, bool saving) => [
    Text('Stations they work at', style: Theme.of(c).textTheme.titleSmall),
    for (final st in _stations)
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        value: picked.contains('${st['station_id']}'),
        title: Text('${st['name']}'),
        onChanged: saving
            ? null
            : (v) => set(() => v == true ? picked.add('${st['station_id']}') : picked.remove('${st['station_id']}')),
      ),
    if (_stations.isNotEmpty && picked.isEmpty)
      Paragraph('Pick at least one station, so their queue page is not empty.', style: Theme.of(c).textTheme.bodySmall),
  ];

  /// The one dialog that sets a role, for Approve and Change role. It shows what the chosen role may open;
  /// the diagnosis tick and the stations only for Health staff, who need at least one station. Taking away
  /// your own admin role asks first. Returns the role that was saved, or null when cancelled.
  Future<StaffRole?> _roleDialog(
    StaffAccount a, {
    required String title,
    required String saveLabel,
    required Future<void> Function(StaffRole role, bool diagnosis, Set<String> stations) write,
    String? intro,
    StaffRole? role,
    bool diagnosis = false,
    Set<String> stations = const {},
  }) async {
    var chosen = role;
    var diag = diagnosis;
    final picked = {...stations};
    var saving = false;
    String? error;
    // Without stations loaded (tests without a source) there is nothing to pick from, so none is required.
    final stationsNeeded = _stations.isNotEmpty;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => EscapeCloses(
        hasChanges: () => chosen != role || diag != diagnosis || _differ(picked, stations),
        busy: () => saving,
        child: StatefulBuilder(
          builder: (c, set) {
            final health = chosen == StaffRole.healthWorker;
            final missingStation = health && stationsNeeded && picked.isEmpty;
            return AlertDialog(
              title: Text(title),
              content: SizedBox(
                width: 400,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (intro != null) ...[Text(intro), const SizedBox(height: 16)],
                      AppDropdown<StaffRole>(
                        label: 'Role',
                        value: chosen,
                        items: [for (final r in StaffRole.values) (r, r.label)],
                        helper: chosen == null ? 'Choose the role that matches their work.' : _roleMeaning(chosen!),
                        onChanged: (v) => set(() => chosen = v),
                      ),

                      if (health) ...[
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: diag,
                          onChanged: (v) => set(() => diag = v ?? false),
                          title: const Text('May enter diagnosis categories'),
                        ),
                        const SizedBox(height: 8),
                        ..._stationPicker(c, picked, set, saving),
                      ],
                      if (error != null) ...[const SizedBox(height: 12), AppNotice(error!)],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: saving ? null : () => Navigator.pop(c, false), child: const Text('Cancel')),
                FilledButton(
                  onPressed: chosen == null || saving || missingStation
                      ? null
                      : () async {
                          final r = chosen!;
                          if (_isMe(a) && r != StaffRole.admin) {
                            final sure = await confirmAction(
                              c,
                              'Remove your own admin access?',
                              'You are changing your own account. You will lose the Admin pages as soon as it is '
                                  'saved, and only another admin can give them back.',
                              yes: 'Change my role',
                              danger: true,
                            );
                            if (!sure || !c.mounted) return;
                          }
                          await _saveIn(
                            c,
                            set,
                            (s, e) {
                              saving = s;
                              error = e;
                            },
                            () => write(
                              r,
                              r == StaffRole.healthWorker && diag,
                              r == StaffRole.healthWorker ? picked : {},
                            ),
                          );
                        },
                  child: Text(saving ? 'Saving…' : saveLabel),
                ),
              ],
            );
          },
        ),
      ),
    );
    return ok == true ? chosen : null;
  }

  /// "Decline", the same word as on Data privacy requests and on the patient site.
  Future<void> _decline(StaffAccount a) async {
    final v = await showRecordForm(
      context,
      title: 'Decline ${a.name}',
      saveLabel: 'Decline account',
      fields: const [
        FieldSpec('reason', 'Reason', required: true, helper: 'They cannot log in. Tell them the reason in person.'),
      ],
      onSave: (v) => _repository.reject(a.id, '${v['reason']}'),
    );
    if (v != null) await _saved('${a.name} was declined.');
  }

  Future<void> _assignStations(StaffAccount a) async {
    final now = {...?_stationsOf[a.id]};
    final picked = {...now};
    final src = widget.source!;
    var saving = false;
    String? error;
    Future<void> write() => _saveStations(src, a, picked);

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => EscapeCloses(
        hasChanges: () => _differ(picked, now),
        busy: () => saving,
        child: StatefulBuilder(
          builder: (c, set) => AlertDialog(
            title: Text('Stations of ${a.name}'),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('The queues this staff member may see.'),
                    const SizedBox(height: 12),
                    ..._stationPicker(c, picked, set, saving),
                    if (error != null) ...[const SizedBox(height: 12), AppNotice(error!)],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.pop(c, false), child: const Text('Cancel')),
              FilledButton(
                // The same rule as Approve and Change role: a health worker keeps at least one station.
                onPressed: saving || (_stations.isNotEmpty && picked.isEmpty)
                    ? null
                    : () => _saveIn(c, set, (s, e) {
                        saving = s;
                        error = e;
                      }, write),
                child: Text(saving ? 'Saving…' : 'Save stations'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true) await _saved('Stations of ${a.name} saved.');
  }

  Future<void> _setActive(StaffAccount a, bool active) async {
    if (active) {
      if (!await confirmAction(context, 'Reactivate ${a.name}?', 'They can log in again.', yes: 'Reactivate')) return;
      await _run(
        a,
        () => widget.source!.update(
          'user_profiles',
          {'user_id': a.id},
          {'is_active': true, 'deactivated_at': null, 'deactivation_reason': null},
        ),
        '${a.name} can log in again.',
      );
      return;
    }
    final v = await showRecordForm(
      context,
      title: 'Deactivate ${a.name}',
      saveLabel: 'Deactivate',
      fields: const [
        FieldSpec('reason', 'Reason', required: true, helper: 'They cannot log in. All past records are kept.'),
      ],
      onSave: (v) => widget.source!.update(
        'user_profiles',
        {'user_id': a.id},
        {
          'is_active': false,
          'deactivated_at': DateTime.now().toUtc().toIso8601String(),
          'deactivation_reason': v['reason'],
        },
      ),
    );
    if (v != null) await _saved('${a.name} is deactivated.');
  }

  String _stationNames(StaffAccount a) {
    final ids = _stationsOf[a.id] ?? {};
    if (ids.isEmpty) return 'None yet';
    return [
      for (final st in _stations)
        if (ids.contains('${st['station_id']}')) '${st['name']}',
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _accounts;
    final waiting = accounts?.where((a) => a.status == 'pending').toList();
    final active = accounts?.where((a) => a.status == 'approved' && a.active).toList();
    final off = accounts?.where((a) => a.status == 'approved' && !a.active).toList();
    final rejected = accounts?.where((a) => a.status == 'rejected').toList();
    return PatientPage(
      title: 'Staff accounts',
      subtitle: 'Staff ask for an account on the staff sign-up page. Approve it and choose the role here.',
      sample: widget.source?.isSample ?? false,
      children: [
        if (_error != null)
          PageError(_error!, onRetry: _load)
        else if (accounts == null)
          const PageLoading()
        else if (accounts.isEmpty)
          const PageBanner(
            'No staff accounts yet. When staff sign up on the staff sign-up page, their accounts appear here for approval.',
            icon: Icons.info_outline,
          )
        else ...[
          _group('Waiting for approval', waiting!, empty: 'No accounts are waiting for approval.'),
          _group('Active', active!),
          if (off!.isNotEmpty) _group('Deactivated', off),
          if (rejected!.isNotEmpty) _group('Declined', rejected),
        ],
      ],
    );
  }

  Widget _group(String title, List<StaffAccount> list, {String? empty}) {
    final text = Theme.of(context).textTheme;
    return SectionCard(
      title: '$title (${list.length})',
      children: [
        if (list.isEmpty && empty != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Paragraph(empty, style: text.bodyLarge),
          ),
        for (final (i, a) in list.indexed) ...[if (i > 0) const Divider(height: 24), _account(a)],
      ],
    );
  }

  /// One account: who, what they may do, then the actions in one row.
  Widget _account(StaffAccount a) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final canManage = widget.source != null && a.status == 'approved';
    // Off while any change is saving.
    VoidCallback? when(VoidCallback f) => _busy == null ? f : null;
    final actions = <Widget>[
      if (a.status == 'pending') ...[
        FilledButton(onPressed: when(() => _approve(a)), child: const Text('Approve')),
        OutlinedButton(onPressed: when(() => _decline(a)), child: const Text('Decline')),
      ],
      // A Decline by mistake can be put right here, without a new sign-up.
      if (a.status == 'rejected' && widget.source != null)
        OutlinedButton(onPressed: when(() => _approve(a)), child: const Text('Approve after all')),
      if (canManage) ...[
        OutlinedButton(onPressed: when(() => _changeRole(a)), child: const Text('Change role')),
        if (a.role == StaffRole.healthWorker && a.active)
          OutlinedButton(onPressed: when(() => _assignStations(a)), child: const Text('Stations')),
        // Your own account cannot lock itself out.
        if (!_isMe(a))
          a.active
              ? OutlinedButton(
                  style: AppTheme.danger(context),
                  onPressed: when(() => _setActive(a, false)),
                  child: const Text('Deactivate'),
                )
              : FilledButton(onPressed: when(() => _setActive(a, true)), child: const Text('Reactivate')),
      ],
      if (_busy == a.id) const SavingLine(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_isMe(a) ? '${a.name} (you)' : a.name, style: text.titleMedium),
        Text([if (a.username.isNotEmpty) a.username, if (a.position.isNotEmpty) a.position].join(' · '), style: muted),
        const SizedBox(height: 4),
        Paragraph(_statusOf(a), style: text.bodyLarge),
        if (canManage && a.role == StaffRole.healthWorker) Paragraph('Stations: ${_stationNames(a)}', style: text.bodyLarge),
        if (actions.isNotEmpty) ...[const SizedBox(height: 12), Wrap(spacing: 12, runSpacing: 12, children: actions)],
        // Under the buttons that were clicked, not at the top of a long page.
        if (_actionError != null && _errorAt == a.id) ...[const SizedBox(height: 12), AppNotice(_actionError!)],
      ],
    );
  }

  String _statusOf(StaffAccount a) => switch (a.status) {
    // The group title already says the status, so say what happens next instead.
    'pending' => 'No access yet. You choose the role when you approve.',
    'rejected' => 'No access. The request was declined; Approve after all if that was a mistake.',
    _ when !a.active => 'Deactivated${a.role == null ? '' : ' · was ${a.role!.label}'}',
    // Labelled like the Stations line under it.
    _ => a.role == null ? 'Approved, no role yet' : 'Role: ${a.role!.label}',
  };
}

/// What each role may open, in words the admin can check before choosing.
String _roleMeaning(StaffRole r) => switch (r) {
  StaffRole.desk => 'Front desk, check-in and walk-ins, plus the dashboard and barangay map.',
  StaffRole.healthWorker => 'The queues of their assigned stations, plus reports and possible trends.',
  StaffRole.admin => 'Every page, including Admin and Records.',
};
