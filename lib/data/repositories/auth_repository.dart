import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/staff_profile.dart';

/// Sign-in, sign-out and the staff profile lookup (Fig. 2 and 7).
///
/// Owner: Daniel Alexander M. Virtusio (data layer). Screens never call Supabase directly.
class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Session? get currentSession => _client.auth.currentSession;

  Stream<AuthState> get authChanges => _client.auth.onAuthStateChange;

  Future<void> signInWithPassword({required String email, required String password}) =>
      _client.auth.signInWithPassword(email: email.trim(), password: password);

  Future<void> signOut() => _client.auth.signOut();

  /// The staff profile of the logged-in account, or null when it is a patient login.
  /// RLS lets every login read its own `user_profiles` and `staff_profiles` rows.
  Future<StaffProfile?> fetchOwnStaffProfile() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    final user = await _client.from('user_profiles').select().eq('user_id', userId).maybeSingle();
    if (user == null || user['account_type'] != 'staff') return null;
    final staff = await _client.from('staff_profiles').select().eq('user_id', userId).maybeSingle();
    if (staff == null) return null;
    // RLS shows station assignments to approved staff only; pending staff simply get none.
    final stations = await _client
        .from('staff_station_assignments')
        .select('station_id')
        .eq('staff_id', userId)
        .isFilter('ended_at', null);
    return StaffProfile.fromRows(
      user: user,
      staff: staff,
      stationIds: [for (final row in stations) row['station_id'] as String],
    );
  }
}
