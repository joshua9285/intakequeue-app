import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../data/models/staff_role.dart';
import '../../../data/repositories/admin_repository.dart';
import '../../../data/repositories/staff_repository.dart';
import '../../../data/supabase_client.dart';
import '../widgets/record_editor.dart';

/// Staff accounts (Fig. 16). Owner: Jane Arianne A. Gaela.
/// List, approve with a role, reject; and, when [source] is given, change role, assign stations,
/// deactivate and reactivate. Deactivating keeps all past records (flowchart Fig. 16).
/// Creating an account and resetting a password need the Supabase service key, which never goes in the app:
/// staff sign up themselves, the admin approves, and a forgotten password is reset by the staff member
/// from the staff login page.
class StaffAccountsScreen extends StatefulWidget {
  const StaffAccountsScreen({super.key, this.repository, this.source});

  /// Replaced in tests.
  final StaffRepository? repository;

  /// For the extra actions. Without it only approve and reject are offered.
  final AdminSource? source;

  @override
  State<StaffAccountsScreen> createState() => _StaffAccountsScreenState();
}

class _StaffAccountsScreenState extends State<StaffAccountsScreen> {
  late final StaffRepository _repository = widget.repository ?? StaffRepository(supabase);
  List<StaffAccount>? _accounts;
  Map<Object?, bool> _canDiagnose = {};
  Map<Object?, Set<String>> _stationsOf = {};
  List<DbRow> _stations = [];
  String? _error;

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
    } catch (_) {
      if (mounted) setState(() => _error = 'The accounts could not be loaded.');
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Not saved. Please try again.')));
      }
    }
    await _load();
  }

  Future<void> _approve(StaffAccount a) async {
    var role = StaffRole.desk;
    var diagnosis = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          icon: const Icon(Icons.how_to_reg_outlined),
          title: Text('Approve ${a.name}'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppDropdown<StaffRole>(
                  label: 'Role',
                  value: role,
                  items: [for (final r in StaffRole.values) (r, r.label)],
                  onChanged: (v) => set(() => role = v!),
                ),
                if (role == StaffRole.healthWorker)
                  CheckboxListTile(
                    value: diagnosis,
                    onChanged: (v) => set(() => diagnosis = v ?? false),
                    title: const Text('May enter diagnosis categories'),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Approve account')),
          ],
        ),
      ),
    );
    if (ok ?? false) await _run(() => _repository.approve(a.id, role, canEnterDiagnosis: diagnosis));
  }

  Future<void> _reject(StaffAccount a) async {
    var reason = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          icon: const Icon(Icons.person_off_outlined),
          title: Text('Reject ${a.name}'),
          content: TextField(
            decoration: const InputDecoration(labelText: 'Reason'),
            onChanged: (v) => set(() => reason = v.trim()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
            FilledButton(
              onPressed: reason.isEmpty ? null : () => Navigator.pop(c, true),
              child: const Text('Reject account'),
            ),
          ],
        ),
      ),
    );
    if (ok ?? false) await _run(() => _repository.reject(a.id, reason));
  }

  Future<void> _changeRole(StaffAccount a) async {
    final saved = await showRecordForm(
      context,
      title: 'Change role of ${a.name}',
      editing: true,
      initial: {'role': a.role?.dbValue, 'can_enter_diagnosis': _canDiagnose[a.id] ?? false},
      fields: [
        FieldSpec(
          'role',
          'Role',
          kind: FieldKind.choice,
          required: true,
          choices: [for (final r in StaffRole.values) (r.dbValue, r.label)],
        ),
        const FieldSpec(
          'can_enter_diagnosis',
          'May enter diagnosis categories',
          kind: FieldKind.flag,
          helper: 'Health staff only.',
        ),
      ],
      onSave: (v) => widget.source!.update(
        'staff_profiles',
        {'user_id': a.id},
        {
          'role': v['role'],
          'can_enter_diagnosis': v['role'] == StaffRole.healthWorker.dbValue && v['can_enter_diagnosis'] == true,
        },
      ),
    );
    if (saved != null) await _load();
  }

  Future<void> _assignStations(StaffAccount a) async {
    final now = {...?_stationsOf[a.id]};
    final picked = {...now};
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('Stations of ${a.name}'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('The queues this staff member may see.'),
                for (final st in _stations)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: picked.contains('${st['station_id']}'),
                    title: Text('${st['name']}'),
                    onChanged: (v) =>
                        set(() => v == true ? picked.add('${st['station_id']}') : picked.remove('${st['station_id']}')),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save stations')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final src = widget.source!;
    await _run(() async {
      for (final id in picked.difference(now)) {
        await src.insert('staff_station_assignments', {'staff_id': a.id, 'station_id': id, 'assigned_by': src.userId});
      }
      for (final id in now.difference(picked)) {
        await _endAssignment(src, a.id, id);
      }
    });
  }

  /// History is kept: an assignment is ended, not deleted.
  Future<void> _endAssignment(AdminSource src, String staffId, String stationId) async {
    final rows = await src.rows('staff_station_assignments', equals: {'staff_id': staffId, 'station_id': stationId});
    for (final r in rows.where((r) => r['ended_at'] == null)) {
      await src.update(
        'staff_station_assignments',
        {'id': r['id']},
        {'ended_at': DateTime.now().toUtc().toIso8601String()},
      );
    }
  }

  Future<void> _setActive(StaffAccount a, bool active) async {
    if (active) {
      if (!await confirmAction(context, 'Reactivate ${a.name}?', 'They can log in again.', yes: 'Reactivate')) return;
      await _run(
        () => widget.source!.update(
          'user_profiles',
          {'user_id': a.id},
          {'is_active': true, 'deactivated_at': null, 'deactivation_reason': null},
        ),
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
    );
    if (v == null) return;
    await _run(
      () => widget.source!.update(
        'user_profiles',
        {'user_id': a.id},
        {
          'is_active': false,
          'deactivated_at': DateTime.now().toUtc().toIso8601String(),
          'deactivation_reason': v['reason'],
        },
      ),
    );
  }

  String _stationNames(StaffAccount a) {
    final ids = _stationsOf[a.id] ?? {};
    if (ids.isEmpty) return 'none yet';
    return [
      for (final st in _stations)
        if (ids.contains('${st['station_id']}')) '${st['name']}',
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _accounts;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Staff accounts', style: text.headlineMedium),
        const SizedBox(height: 16),
        if (_error != null) AppNotice(_error!),
        if (accounts == null && _error == null) const Center(child: CircularProgressIndicator()),
        for (final a in accounts ?? const <StaffAccount>[])
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 16,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${a.name} (${a.username})', style: text.titleMedium),
                  Text(a.position),
                  Text(a.active ? '${a.status}${a.role == null ? '' : ' · ${a.role!.label}'}' : 'deactivated'),
                  if (a.status == 'pending') ...[
                    FilledButton(onPressed: () => _approve(a), child: const Text('Approve')),
                    OutlinedButton(onPressed: () => _reject(a), child: const Text('Reject')),
                  ],
                  if (widget.source != null && a.status == 'approved') ...[
                    if (a.role == StaffRole.healthWorker) Text('Stations: ${_stationNames(a)}'),
                    OutlinedButton(onPressed: () => _changeRole(a), child: const Text('Change role')),
                    if (a.role == StaffRole.healthWorker)
                      OutlinedButton(onPressed: () => _assignStations(a), child: const Text('Stations')),
                    a.active
                        ? OutlinedButton(
                            style: AppTheme.danger(context),
                            onPressed: () => _setActive(a, false),
                            child: const Text('Deactivate'),
                          )
                        : FilledButton(onPressed: () => _setActive(a, true), child: const Text('Reactivate')),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}
