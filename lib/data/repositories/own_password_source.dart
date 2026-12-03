import 'package:supabase_flutter/supabase_flutter.dart';

import 'password_reset_source.dart' show PasswordResetException;

/// "Set your password" (Fig. 7): staff whose account was made with a temporary password choose their own.
/// A database trigger (`handle_password_change`) clears `staff_profiles.must_change_password` when the
/// password changes; the screen then reloads the session.
///
/// Failures come back as [PasswordResetException], with a message that is safe to show.
abstract class OwnPasswordSource {
  /// The email of the logged-in account, so the new password can be checked against its name.
  String? get email;

  /// Sets the new password. This browser stays logged in; other devices are logged out.
  Future<void> setOwnPassword(String password);
}

class SupabaseOwnPasswordSource implements OwnPasswordSource {
  SupabaseOwnPasswordSource(this._client);

  final SupabaseClient _client;

  @override
  String? get email => _client.auth.currentUser?.email;

  @override
  Future<void> setOwnPassword(String password) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
    } on AuthSessionMissingException {
      throw const PasswordResetException('Your login has ended. Log in again with the temporary password.');
    } on AuthWeakPasswordException {
      throw const PasswordResetException('That password is too easy to guess. Choose a stronger one.');
    } on AuthApiException catch (e) {
      throw PasswordResetException(switch (e.code) {
        'same_password' => 'Choose a password different from the temporary one.',
        'weak_password' => 'That password is too easy to guess. Choose a stronger one.',
        'over_request_rate_limit' => 'Too many attempts. Wait a few minutes and try again.',
        'session_not_found' ||
        'session_expired' ||
        'bad_jwt' => 'Your login has ended. Log in again with the temporary password.',
        _ => 'Could not save the password. Try again.',
      });
    } on AuthRetryableFetchException {
      throw const PasswordResetException('Could not reach the server. Check your connection and try again.');
    } catch (_) {
      throw const PasswordResetException('Could not save the password. Try again.');
    }
    try {
      // Whoever else knew the temporary password is logged out; this browser stays in.
      await _client.auth.signOut(scope: SignOutScope.others);
    } catch (_) {
      // The password is already changed; other logins still end when their tokens expire.
    }
  }
}

/// For tests and previews: remembers the password, or fails with [failWith].
class SampleOwnPasswordSource implements OwnPasswordSource {
  SampleOwnPasswordSource({this.email = 'nurse@example.com', this.failWith});

  @override
  final String? email;

  /// When set, saving fails with this message.
  String? failWith;

  /// The last password saved.
  String? saved;

  @override
  Future<void> setOwnPassword(String password) async {
    final message = failWith;
    if (message != null) throw PasswordResetException(message);
    saved = password;
  }
}
