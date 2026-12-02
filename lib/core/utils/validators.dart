/// Form validators shared by the patient site and the front desk.
/// Each returns an error message, or null when the value is fine (Flutter's FormField style).
class Validators {
  const Validators._();

  static String? required(String? value, {String label = 'This field'}) =>
      (value == null || value.trim().isEmpty) ? '$label is required' : null;

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email is required';
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());
    return ok ? null : 'Enter a valid email address';
  }

  /// Philippine mobile number: 09XXXXXXXXX or +639XXXXXXXXX. Optional unless [isRequired].
  static String? mobileNumber(String? value, {bool isRequired = false}) {
    final v = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (v.isEmpty) return isRequired ? 'Mobile number is required' : null;
    final ok = RegExp(r'^(09\d{9}|\+639\d{9})$').hasMatch(v);
    return ok ? null : 'Use 09XXXXXXXXX or +639XXXXXXXXX';
  }

  static String? password(String? value) {
    if (value == null || value.length < 8) return 'Use at least 8 characters';
    return null;
  }

  static String? birthdate(DateTime? value, {DateTime? today}) {
    if (value == null) return 'Birthdate is required';
    final now = today ?? DateTime.now();
    if (value.isAfter(now)) return 'Birthdate cannot be in the future';
    if (value.isBefore(DateTime(now.year - 120))) return 'Check the birth year';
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
