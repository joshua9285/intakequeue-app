import 'package:supabase_flutter/supabase_flutter.dart';

/// What happened when a reset link was asked for. It never says whether the email has an account.
enum ResetLinkResult {
  /// Asked. Whether an email goes out is not revealed; the screen always words it as "if an account exists".
  sent,

  /// Too many requests; try again later.
  rateLimited,

  /// Could not reach the server.
  offline,
}

/// A message that is safe to show people, for a failed password change.
class PasswordResetException implements Exception {
  const PasswordResetException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Forgot password: ask for the link, and set the new password once the link has been opened.
abstract class PasswordResetSource {
  Future<ResetLinkResult> sendLink(String email);

  /// Sets the new password for the person who opened the reset link, and ends every login of the account
  /// on every device. Throws [PasswordResetException] with a message to show.
  Future<void> setNewPassword(String password);
}

class SupabasePasswordResetSource implements PasswordResetSource {
  SupabasePasswordResetSource(this._client);

  final SupabaseClient _client;

  @override
  Future<ResetLinkResult> sendLink(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email.trim().toLowerCase(), redirectTo: _backToThisSite());
      return ResetLinkResult.sent;
    } on AuthRetryableFetchException {
      return ResetLinkResult.offline;
    } on AuthApiException catch (e) {
      if (e.statusCode == '429' || e.code == 'over_email_send_rate_limit' || e.code == 'over_request_rate_limit') {
        return ResetLinkResult.rateLimited;
      }
      // Any other answer (including "no such user") looks the same as success, so the form cannot be
      // used to find out who has an account.
      return ResetLinkResult.sent;
    } on AuthException {
      return ResetLinkResult.sent;
    } catch (_) {
      return ResetLinkResult.offline;
    }
  }

  /// The link in the email returns to the address the app is running on. Supabase only accepts addresses on
  /// its "Redirect URLs" list, so a link cannot be sent to another site.
  String? _backToThisSite() {
    try {
      final base = Uri.base;
      return base.hasScheme && base.scheme.startsWith('http') ? base.origin : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> setNewPassword(String password) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
    } on AuthSessionMissingException {
      throw const PasswordResetException('This reset link has expired or was already used. Ask for a new one.');
    } on AuthWeakPasswordException {
      throw const PasswordResetException('That password is too easy to guess. Choose a stronger one.');
    } on AuthApiException catch (e) {
      throw PasswordResetException(_messageFor(e));
    } on AuthRetryableFetchException {
      throw const PasswordResetException('Could not reach the server. Check your connection and try again.');
    } catch (_) {
      throw const PasswordResetException('Could not change the password. Try again.');
    }
    try {
      // A stolen login must not survive a password change: end every session, on every device.
      await _client.auth.signOut(scope: SignOutScope.global);
    } catch (_) {
      // The password is already changed; the screen signs this browser out anyway.
    }
  }

  String _messageFor(AuthApiException e) {
    switch (e.code) {
      case 'same_password':
        return 'Choose a password you have not used before.';
      case 'weak_password':
        return 'That password is too easy to guess. Choose a stronger one.';
      case 'session_not_found':
      case 'session_expired':
      case 'bad_jwt':
      case 'refresh_token_not_found':
        return 'This reset link has expired or was already used. Ask for a new one.';
      case 'over_request_rate_limit':
        return 'Too many attempts. Wait a few minutes and try again.';
      default:
        return 'Could not change the password. Try again.';
    }
  }
}
