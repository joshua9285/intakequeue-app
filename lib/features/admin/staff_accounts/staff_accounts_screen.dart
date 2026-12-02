import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../data/models/staff_role.dart';
import '../../../data/repositories/staff_repository.dart';
import '../../../data/supabase_client.dart';

/// Staff accounts (Fig. 16). Owner: Jane Arianne A. Gaela.
/// Working: list, approve with a role, reject. Still to build: station assignment, deactivate, reset password.
class StaffAccountsScreen extends StatefulWidget {
  const StaffAccountsScreen({super.key, this.repository});

  /// Replaced in tests.
  final StaffRepository? repository;

  @override
  State<StaffAccountsScreen> createState() => _StaffAccountsScreenState();
}

class _StaffAccountsScreenState extends State<StaffAccountsScreen> {
  late final StaffRepository _repository = widget.repository ?? StaffRepository(supabase);
  List<StaffAccount>? _accounts;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _repository.accounts();
      if (!mounted) return;
      setState(() {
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
                ],
              ),
            ),
          ),
      ],
    );
  }
}
