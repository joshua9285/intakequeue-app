/// One requirement of a new password and whether the typed password meets it.
class PasswordCheck {
  const PasswordCheck(this.label, this.met);
  final String label;
  final bool met;
}

/// The rules for a new password, shown live while typing. Simple on purpose, so they can be explained:
/// long enough, a letter and a number, not a very common password, and not built from the email name.
/// The server still decides in the end; these only help people get it right the first time.
class PasswordRules {
  const PasswordRules._();

  static const minLength = 8;
  static const maxLength = 72; // Supabase (bcrypt) ignores anything after 72 characters.

  /// A short list of passwords people choose most often. Not complete; it stops the obvious ones.
  static const _common = {
    'password',
    'password1',
    'password12',
    'password123',
    'passw0rd',
    '12345678',
    '123456789',
    '1234567890',
    'qwertyui',
    'qwerty123',
    'qwerty1234',
    'iloveyou',
    'iloveyou1',
    'admin123',
    'admin1234',
    'welcome1',
    'welcome123',
    'abc12345',
    'abcd1234',
    'letmein1',
    'luisiana',
    'luisiana1',
    'luisiana123',
    'intakequeue',
    'intakequeue1',
    'rhuluisiana',
    'barangay1',
    'philippines',
    'pilipinas1',
    'monkey123',
    'dragon123',
  };

  /// Supabase asks for the same ("Letters and digits").
  static bool hasLetterAndNumber(String password) =>
      RegExp(r'[A-Za-z]').hasMatch(password) && RegExp(r'\d').hasMatch(password);

  static List<PasswordCheck> check(String password, {String? email}) => [
    PasswordCheck('At least $minLength characters', password.length >= minLength),
    PasswordCheck('A letter and a number', hasLetterAndNumber(password)),
    PasswordCheck('Not a common password', password.isNotEmpty && !_isCommon(password)),
    if (email != null)
      PasswordCheck('Does not contain your email name', password.isNotEmpty && !_hasEmailName(password, email)),
  ];

  static bool isStrong(String password, {String? email}) =>
      password.length <= maxLength && check(password, email: email).every((c) => c.met);

  static bool _isCommon(String password) {
    final p = password.toLowerCase();
    if (_common.contains(p)) return true;
    // The same character repeated ("aaaaaaaa1") is as weak as a common word.
    return p.split('').toSet().length <= 2;
  }

  static bool _hasEmailName(String password, String? email) {
    final at = email?.indexOf('@') ?? -1;
    if (email == null || at < 3) return false; // very short names would match by accident
    return password.toLowerCase().contains(email.substring(0, at).toLowerCase());
  }
}
