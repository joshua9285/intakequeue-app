import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/staff_role.dart';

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
class StaffRepository {
  StaffRepository(this._client);

  final SupabaseClient _client;

  Future<List<StaffAccount>> accounts() async {
    final rows = await _client
        .from('staff_profiles')
        .select('user_id, full_name, requested_position, role, approval_status, user_profiles(username, is_active)')
        .order('created_at', ascending: true);
    return [
      for (final r in rows)
        (
          id: r['user_id'] as String,
          name: r['full_name'] as String,
          position: r['requested_position'] as String,
          username: r['user_profiles']?['username'] as String? ?? '',
          role: r['role'] == null ? null : StaffRole.fromDb(r['role'] as String),
          status: r['approval_status'] as String,
          active: r['user_profiles']?['is_active'] as bool? ?? false,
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

  Future<void> _review(String userId, Map<String, dynamic> values) => _client
      .from('staff_profiles')
      .update({
        ...values,
        'reviewed_by': _client.auth.currentUser!.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      })
      .eq('user_id', userId)
      .select('user_id')
      .single();
}
