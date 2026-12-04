import '../models/staff_role.dart';
import 'admin_repository.dart';

/// One staff account as the admin sees it.
typedef StaffAccount = ({
  String id,
  String name,
  String position,
  String username,
  StaffRole? role,
  String status,
  bool active,
});

/// Admin approval of staff accounts (Fig. 16). RLS allows the updates for admins only.
/// It goes through [AdminSource] like every other admin page, so it also runs on sample data.
class StaffRepository {
  StaffRepository(this._source);

  final AdminSource _source;

  Future<List<StaffAccount>> accounts() async {
    final staff = await _source.rows('staff_profiles', orderBy: const ['created_at']);
    final ids = <Object>[for (final r in staff) r['user_id'] as Object];
    final users = ids.isEmpty ? <DbRow>[] : await _source.rows('user_profiles', oneOf: ('user_id', ids));
    final login = {for (final u in users) u['user_id']: u};
    return [
      for (final r in staff)
        (
          id: r['user_id'] as String,
          name: r['full_name'] as String,
          position: r['requested_position'] as String? ?? '',
          username: login[r['user_id']]?['username'] as String? ?? '',
          role: r['role'] == null ? null : StaffRole.fromDb(r['role'] as String),
          status: r['approval_status'] as String? ?? 'pending',
          active: login[r['user_id']]?['is_active'] as bool? ?? false,
        ),
    ];
  }

  Future<void> approve(String userId, StaffRole role, {required bool canEnterDiagnosis}) => _review(userId, {
    'approval_status': 'approved',
    'role': role.dbValue,
    'can_enter_diagnosis': role == StaffRole.healthWorker && canEnterDiagnosis,
  });

  Future<void> reject(String userId, String reason) =>
      _review(userId, {'approval_status': 'rejected', 'review_note': reason});

  Future<void> _review(String userId, Map<String, dynamic> values) => _source.update(
    'staff_profiles',
    {'user_id': userId},
    {...values, 'reviewed_by': _source.userId, 'reviewed_at': DateTime.now().toUtc().toIso8601String()},
  );
}
