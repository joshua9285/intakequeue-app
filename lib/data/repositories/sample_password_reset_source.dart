import 'password_reset_source.dart';

/// Made-up reset, for tests and previews. Nothing is sent anywhere.
class SamplePasswordResetSource implements PasswordResetSource {
  SamplePasswordResetSource({this.result = ResetLinkResult.sent, this.changeError});

  /// What the next request answers.
  ResetLinkResult result;

  /// When set, changing the password fails with this message.
  String? changeError;

  final List<String> requestedFor = [];
  final List<String> newPasswords = [];

  @override
  Future<ResetLinkResult> sendLink(String email) async {
    requestedFor.add(email);
    return result;
  }

  @override
  Future<void> setNewPassword(String password) async {
    final error = changeError;
    if (error != null) throw PasswordResetException(error);
    newPasswords.add(password);
  }
}
