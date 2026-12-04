import '../i18n/language.dart';
import 'password_rules.dart';

/// Form validators shared by the patient site and the front desk.
/// Each returns an error message, or null when the value is fine (Flutter's FormField style).
class Validators {
  const Validators._();

  static String? required(String? value, {String label = 'This field'}) =>
      (value == null || value.trim().isEmpty)
      ? translate('{label} is required', values: {'label': translate(label)})
      : null;

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) return translate('Email is required');
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());
    return ok ? null : translate('Enter a valid email address');
  }

  /// Philippine mobile number: 09XXXXXXXXX or +639XXXXXXXXX. Optional unless [isRequired].
  static String? mobileNumber(String? value, {bool isRequired = false}) {
    final v = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (v.isEmpty) return isRequired ? translate('Mobile number is required') : null;
    final ok = RegExp(r'^(09\d{9}|\+639\d{9})$').hasMatch(v);
    return ok ? null : translate('Use 09XXXXXXXXX or +639XXXXXXXXX');
  }

  /// Same rule as `user_profiles.username`: starts with a letter, 3 to 30 characters.
  static String? username(String? value, {bool isRequired = false}) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return isRequired ? translate('Username is required') : null;
    return RegExp(r'^[A-Za-z][A-Za-z0-9._-]{2,29}$').hasMatch(v)
        ? null
        : translate('Start with a letter; 3 to 30 letters, numbers, dots, dashes or underscores');
  }

  /// Same rule as `patients.contact_number`: mobile or landline.
  static String? contactNumber(String? value) {
    final v = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (v.isEmpty) return translate('Contact number is required');
    return RegExp(r'^(09\d{9}|\+639\d{9}|0[2-8]\d{7,9})$').hasMatch(v)
        ? null
        : translate('Use 09XXXXXXXXX or a landline with area code');
  }

  /// A new password: the same rules as the reset page (see [PasswordRules]), so every way to set a password agrees.
  static String? password(String? value) {
    final v = value ?? '';
    if (v.length < PasswordRules.minLength) return translate('Use at least ${PasswordRules.minLength} characters');
    if (v.length > PasswordRules.maxLength) return translate('Use at most ${PasswordRules.maxLength} characters');
    if (!PasswordRules.hasLetterAndNumber(v)) return translate('Use at least one letter and one number');
    final unmet = PasswordRules.check(v).where((c) => !c.met);
    return unmet.isEmpty ? null : translate('Needs: ${unmet.first.label.toLowerCase()}');
  }

  /// A real calendar date written YYYY-MM-DD, or null.
  static DateTime? parseDate(String? text) {
    final t = (text ?? '').trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t)) return null;
    final d = DateTime.tryParse(t);
    return d != null && d.toIso8601String().startsWith(t) ? d : null;
  }

  /// A real calendar date from a 4-digit year, a month (1 to 12) and a day typed separately, or null.
  /// February 30 and the like are null, not moved into March.
  static DateTime? dateFromParts({required String year, required int? month, required String day}) {
    final y = int.tryParse(year.trim()), d = int.tryParse(day.trim());
    if (y == null || month == null || d == null || year.trim().length != 4 || month < 1 || month > 12) return null;
    final date = DateTime(y, month, d);
    return date.year == y && date.month == month && date.day == d ? date : null;
  }

  static String? birthdate(DateTime? value, {DateTime? today}) {
    if (value == null) return translate('Birthdate is required');
    final now = today ?? DateTime.now();
    if (value.isAfter(now)) return translate('Birthdate cannot be in the future');
    if (value.isBefore(DateTime(now.year - 120))) return translate('Check the birth year');
    return null;
  }

  /// Patients under 18 need a guardian (same rule as the database trigger).
  static bool needsGuardian(DateTime birthdate, {DateTime? today}) => ageInYears(birthdate, today: today) < 18;

  static int ageInYears(DateTime birthdate, {DateTime? today}) {
    final now = today ?? DateTime.now();
    var age = now.year - birthdate.year;
    if (now.month < birthdate.month || (now.month == birthdate.month && now.day < birthdate.day)) age--;
    return age;
  }
}
