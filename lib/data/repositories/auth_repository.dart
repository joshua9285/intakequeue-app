import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/new_account.dart';
import '../models/staff_profile.dart';

/// Sign-in, sign-out and the staff profile lookup (Fig. 2 and 7).
///
/// Owner: Daniel Alexander M. Virtusio (data layer). Screens never call Supabase directly.
class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Session? get currentSession => _client.auth.currentSession;

  /// The account made by the last [signUp] in this tab.
  String? newUserId;

  Stream<AuthState> get authChanges => _client.auth.onAuthStateChange;

  /// Email goes straight to Supabase Auth. A mobile number or username goes through the `login`
  /// Edge Function, which looks up the email on the server and checks the password.
  Future<void> signIn({required String identifier, required String password}) async {
    final name = identifier.trim();
    if (name.contains('@')) {
      await _client.auth.signInWithPassword(email: name, password: password);
      return;
    }
    final isNumber = RegExp(r'^[+0-9][0-9\s-]*$').hasMatch(name);
    try {
      final response = await _client.functions.invoke(
        'login',
        body: {'identifier': isNumber ? cleanNumber(name) : name, 'password': password},
      );
      await _client.auth.setSession((response.data as Map)['refresh_token'] as String);
    } on FunctionException catch (e) {
      final code = e.details is Map ? (e.details as Map)['error'] as String? : null;
      throw AuthException(code ?? 'unavailable', code: code ?? 'unavailable');
    }
  }

  /// The database trigger makes the profile: a patient, or PENDING staff that an admin must approve.
  /// A patient without an email goes through the `patient-signup` Edge Function, which makes the account already
  /// confirmed (there is no email to confirm) and logs it in. True when the account is logged in at once.
  Future<bool> signUp(NewAccount account) async {
    if (account.withoutEmail) {
      try {
        final response = await _client.functions.invoke(
          'patient-signup',
          body: {
            'username': account.username.trim(),
            'mobile_number': cleanNumber(account.mobileNumber),
            'password': account.password,
          },
        );
        await _client.auth.setSession((response.data as Map)['refresh_token'] as String);
        newUserId = _client.auth.currentUser?.id;
        return true;
      } on FunctionException catch (e) {
        final code = e.details is Map ? (e.details as Map)['error'] as String? : null;
        // Also when the function is not deployed yet (no error code): the screen offers the other ways to sign up.
        final reason = code == null || code == 'unavailable' ? 'signup_unavailable' : code;
        throw AuthException(reason, code: reason);
      }
    }
    final response = await _client.auth.signUp(
      email: account.email.trim(),
      password: account.password,
      data: account.metadata,
    );
    // With email confirmation on, an email that is already used comes back without identities.
    if (response.session == null && (response.user?.identities?.isEmpty ?? false)) {
      throw const AuthException('User already registered', code: 'user_already_exists');
    }
    newUserId = response.user?.id;
    return response.session != null;
  }

  /// Emails the confirmation link again. Supabase answers the same way for an address with no account.
  Future<void> resendConfirmation(String email) => _client.auth.resend(type: OtpType.signup, email: email.trim());

  /// True once the patient's own record and privacy consent are saved.
  Future<bool> hasOwnPatientRecord() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return false;
    final rows = await _client
        .from('patients')
        .select('id, patient_consents!inner(id)')
        .eq('account_user_id', userId)
        .eq('relationship_to_holder', 'self')
        .eq('patient_consents.consent_type', 'data_privacy')
        .limit(1);
    return rows.isNotEmpty;
  }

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
